import AVFoundation
import CoreImage
import ImageIO
import Metal
import MetalKit
import simd
import UIKit

enum FrameOrientation: String, Codable {
    case portrait, landscape
}

/// 传递给 Metal Shader 的均匀参数结构体（内存布局需与 FilmShaders.metal 完全一致）
/// Eight 32-bit scalars followed by three 8-byte-aligned SIMD2/scalars: 56-byte size/stride, alignment 8.
struct FilmParams {
    var lutIntensity: Float = 1.0             // offset 0
    var grainIntensity: Float = 0.06          // offset 4
    var halationIntensity: Float = 0.0        // offset 8
    var lightLeakIntensity: Float = 0.0       // offset 12
    var chromaticAberration: Float = 0.0      // offset 16
    var vignetteStrength: Float = 0.35        // offset 20
    var exposureOffset: Float = 0.0          // offset 24
    var timeSeed: Float = 0.0                // offset 28
    var aspectScale: SIMD2<Float> = SIMD2<Float>(1.0, 1.0) // offset 32
    var panOffset: SIMD2<Float> = .zero      // offset 40
    var zoomScale: Float = 1.0               // offset 48
    var temperature: Float = 0.0             // offset 52

    static var hasExpectedLayout: Bool {
        MemoryLayout<Self>.size == 56
            && MemoryLayout<Self>.stride == 56
            && MemoryLayout<Self>.alignment == 8
            && MemoryLayout<Self>.offset(of: \.lutIntensity) == 0
            && MemoryLayout<Self>.offset(of: \.grainIntensity) == 4
            && MemoryLayout<Self>.offset(of: \.halationIntensity) == 8
            && MemoryLayout<Self>.offset(of: \.lightLeakIntensity) == 12
            && MemoryLayout<Self>.offset(of: \.chromaticAberration) == 16
            && MemoryLayout<Self>.offset(of: \.vignetteStrength) == 20
            && MemoryLayout<Self>.offset(of: \.exposureOffset) == 24
            && MemoryLayout<Self>.offset(of: \.timeSeed) == 28
            && MemoryLayout<Self>.offset(of: \.aspectScale) == 32
            && MemoryLayout<Self>.offset(of: \.panOffset) == 40
            && MemoryLayout<Self>.offset(of: \.zoomScale) == 48
            && MemoryLayout<Self>.offset(of: \.temperature) == 52
    }
}

/// Absolute shader values. The UI maps Grain's 0...100% to 0...0.15 amplitude.
struct FilmAdjustments: Codable, Equatable {
    var exposureOffset: Float
    var lutIntensity: Float
    var grainIntensity: Float
    var vignetteStrength: Float
    var temperature: Float = 0.0

    init(preset: CameraPreset) {
        exposureOffset = preset.exposureOffset
        lutIntensity = preset.lutIntensity
        grainIntensity = preset.grainIntensity
        vignetteStrength = preset.vignetteStrength
        temperature = 0.0
    }

    var clamped: FilmAdjustments {
        var result = self
        result.exposureOffset = exposureOffset.isFinite ? min(max(exposureOffset, -1), 1) : 0
        result.lutIntensity = lutIntensity.isFinite ? min(max(lutIntensity, 0), 1) : 0
        result.grainIntensity = grainIntensity.isFinite ? min(max(grainIntensity, 0), 0.15) : 0
        result.vignetteStrength = vignetteStrength.isFinite ? min(max(vignetteStrength, 0), 1) : 0
        result.temperature = temperature.isFinite ? min(max(temperature, -1), 1) : 0
        return result
    }

    func apply(to params: inout FilmParams) {
        let safe = clamped
        params.exposureOffset = safe.exposureOffset
        params.lutIntensity = safe.lutIntensity
        params.grainIntensity = safe.grainIntensity
        params.vignetteStrength = safe.vignetteStrength
        params.temperature = safe.temperature
    }
}

/// 核心胶片相机引擎：负责摄像头采集、CVMetalTextureCache 零拷贝映射与 MTKView 实时渲染
final class FilmCameraEngine: NSObject {

    // MARK: - Metal 核心对象
    let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let pipelineState: MTLRenderPipelineState
    private lazy var ciContext = CIContext(mtlDevice: device, options: [.workingColorSpace: NSNull()])
    private var textureCache: CVMetalTextureCache?

    private var currentCameraTexture: MTLTexture?
    private let identityLUTTexture: MTLTexture
    private var currentLUTTexture: MTLTexture
    private var lutTextureCache: [String: MTLTexture] = [:]
    private let textureLock = NSLock()
    private static let savedAdjustmentsKey = "savedAdjustmentsByCamera_v1"

    // MARK: - AVFoundation 对象
    private let captureSession = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.filmcamera.sessionQueue")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let photoOutput = AVCapturePhotoOutput()

    // MARK: - 滤镜参数与回调
    private var storedParams = FilmParams()
    private var adjustmentsByCamera: [String: FilmAdjustments] = [:]
    private var currentPresetID: String?
    private var currentAspectRatio: CameraPreset.AspectRatio = .fourByThree
    private var aspectRatioOverride: CameraPreset.AspectRatio?
    private var frameOrientation: FrameOrientation = .portrait
    private var captureOrientation: AVCaptureVideoOrientation = .portrait
    private var framingZoomScale: Float = 1.0
    private var framingPanOffset: SIMD2<Float> = .zero
    private var frontMirrorEnabled: Bool = true

    /// Called on the main thread so the host can fit its preview to the effective crop.
    var onAspectRatioChange: ((CameraPreset.AspectRatio) -> Void)?

    /// Preserve direct parameter access while protecting render snapshots during preset changes.
    var params: FilmParams {
        get {
            textureLock.lock()
            defer { textureLock.unlock() }
            return storedParams
        }
        set {
            textureLock.lock()
            storedParams = newValue
            textureLock.unlock()
        }
    }

    /// Capture the look at shutter time even if the user switches presets during processing.
    private struct PhotoCaptureState {
        let uniqueID: Int64
        let params: FilmParams
        let lutTexture: MTLTexture
        let outputAspect: Double
        let zoomScale: Float
        let panOffset: SIMD2<Float>
        let completion: (UIImage?) -> Void
    }
    private var photoCaptureState: PhotoCaptureState?

    init?(mtkView: MTKView) {
        precondition(FilmParams.hasExpectedLayout, "FilmParams must match the Metal uniform layout.")
        guard let device = MTLCreateSystemDefaultDevice(),
              let commandQueue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else {
            return nil
        }

        self.device = device
        self.commandQueue = commandQueue

        // 编译 Render Pipeline
        let pipelineDesc = MTLRenderPipelineDescriptor()
        pipelineDesc.vertexFunction = library.makeFunction(name: "filmVertexShader")
        pipelineDesc.fragmentFunction = library.makeFunction(name: "filmFragmentShader")
        // 统一使用 .bgra8Unorm（非 _srgb），保证 sRGB 编码直接透传给 3D LUT
        pipelineDesc.colorAttachments[0].pixelFormat = .bgra8Unorm

        do {
            self.pipelineState = try device.makeRenderPipelineState(descriptor: pipelineDesc)
            let identity = try CubeLUTParser.makeIdentityTexture(size: 32, device: device)
            self.identityLUTTexture = identity
            self.currentLUTTexture = identity
        } catch {
            print("Metal 初始化失败: \(error)")
            return nil
        }

        super.init()
        loadSavedAdjustments()

        // 创建零拷贝纹理缓存
        CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &textureCache)

        mtkView.device = device
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.framebufferOnly = false
        mtkView.delegate = self
    }

    // MARK: - 公共控制接口

    func startSession() {
        sessionQueue.async { [weak self] in
            self?.configureAndStartSession()
        }
    }

    func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self, self.captureSession.isRunning else { return }
            self.captureSession.stopRunning()
        }
    }

    /// Mirror only the front camera when enabled. AVFoundation connections are
    /// updated on the session queue so toggles cannot race camera changes.
    func setFrontMirrorEnabled(_ enabled: Bool) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.frontMirrorEnabled = enabled
            self.updateCaptureConnections()
        }
    }

    /// Current zoom, clamped to the supported optical framing range.
    var currentZoomScale: Float {
        textureLock.lock()
        defer { textureLock.unlock() }
        return framingZoomScale
    }

    var currentPanOffset: SIMD2<Float> {
        textureLock.lock()
        defer { textureLock.unlock() }
        return framingPanOffset
    }

    /// Atomically apply a zoom and a normalized view-space pan delta. A right/down
    /// Brightline drag direction matches source-window direction: right/down is positive.
    @discardableResult
    func updateFraming(zoomScale: Float, panDeltaInView: SIMD2<Float>) -> (zoomScale: Float, panOffset: SIMD2<Float>) {
        textureLock.lock()
        let zoom = Self.clampedZoom(zoomScale)
        let baseScale = currentBaseAspectScaleLocked()
        framingZoomScale = zoom
        framingPanOffset += panDeltaInView * baseScale
        framingPanOffset = Self.clampPan(framingPanOffset, baseScale: baseScale, zoomScale: zoom)
        storedParams.zoomScale = zoom
        storedParams.panOffset = framingPanOffset
        let result = (zoom, framingPanOffset)
        textureLock.unlock()
        return result
    }

    @discardableResult
    func resetFraming() -> (zoomScale: Float, panOffset: SIMD2<Float>) {
        textureLock.lock()
        framingZoomScale = 1.0
        framingPanOffset = .zero
        storedParams.zoomScale = 1.0
        storedParams.panOffset = .zero
        let result = (framingZoomScale, framingPanOffset)
        textureLock.unlock()
        return result
    }

    /// Atomically set a normalized source-window offset, clamped to avoid black edges.
    @discardableResult
    func setFraming(zoomScale: Float, panOffset: SIMD2<Float>) -> (zoomScale: Float, panOffset: SIMD2<Float>) {
        textureLock.lock()
        let zoom = Self.clampedZoom(zoomScale)
        let baseScale = currentBaseAspectScaleLocked()
        framingZoomScale = zoom
        framingPanOffset = Self.clampPan(panOffset, baseScale: baseScale, zoomScale: zoom)
        storedParams.zoomScale = zoom
        storedParams.panOffset = framingPanOffset
        let result = (zoom, framingPanOffset)
        textureLock.unlock()
        return result
    }

    private static func clampedZoom(_ value: Float) -> Float {
        value.isFinite ? min(max(value, 1.0), 5.0) : 1.0
    }

    private static func clampPan(_ panOffset: SIMD2<Float>, baseScale: SIMD2<Float>, zoomScale: Float) -> SIMD2<Float> {
        let zoom = clampedZoom(zoomScale)
        let maxPan = simd_max(SIMD2<Float>(repeating: 0), baseScale * (1.0 - 1.0 / zoom) * 0.5)
        return simd_clamp(panOffset, -maxPan, maxPan)
    }

    private func currentBaseAspectScaleLocked() -> SIMD2<Float> {
        if let texture = currentCameraTexture {
            return Self.aspectScale(sourceWidth: texture.width, sourceHeight: texture.height,
                                    outputAspect: Self.outputAspect(currentAspectRatio, landscape: frameOrientation == .landscape))
        }
        return storedParams.aspectScale
    }

    private func applyFramingClampLocked(baseScale: SIMD2<Float>) {
        framingZoomScale = Self.clampedZoom(framingZoomScale)
        framingPanOffset = Self.clampPan(framingPanOffset, baseScale: baseScale, zoomScale: framingZoomScale)
        storedParams.zoomScale = framingZoomScale
        storedParams.panOffset = framingPanOffset
    }

    /// Reconfigure the input on the session queue and restore it if the switch fails.
    func flipCamera(completion: @escaping (Bool) -> Void) {
        sessionQueue.async { [weak self] in
            guard let self,
                  let previous = self.captureSession.inputs.compactMap({ $0 as? AVCaptureDeviceInput }).first,
                  let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video,
                      position: previous.device.position == .back ? .front : .back),
                  let next = try? AVCaptureDeviceInput(device: camera) else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            self.captureSession.beginConfiguration()
            self.captureSession.removeInput(previous)
            let success = self.captureSession.canAddInput(next)
            if success {
                self.captureSession.addInput(next)
            } else if self.captureSession.canAddInput(previous) {
                self.captureSession.addInput(previous)
            }
            self.updateCaptureConnections()
            self.captureSession.commitConfiguration()
            // Do not display the previous camera's last frame during the switch.
            self.textureLock.lock()
            self.currentCameraTexture = nil
            self.framingZoomScale = 1.0
            self.framingPanOffset = .zero
            self.storedParams.zoomScale = 1.0
            self.storedParams.panOffset = .zero
            self.textureLock.unlock()
            DispatchQueue.main.async { completion(success) }
        }
    }

    /// 切换 3D LUT 预设
    func loadLUT(named name: String) {
        do {
            let newLUT = try CubeLUTParser.loadTexture(named: Self.lutResourceName(name), device: device)
            textureLock.lock()
            currentLUTTexture = newLUT
            textureLock.unlock()
        } catch {
            print("加载 LUT [\(name)] 失败: \(error)")
        }
    }

    /// Change framing independently of the active LUT and effect parameters.
    /// The override persists across preset changes and is snapshotted at shutter time.
    func setAspectRatio(_ ratio: CameraPreset.AspectRatio) {
        textureLock.lock()
        aspectRatioOverride = ratio
        currentAspectRatio = ratio
        if let texture = currentCameraTexture {
            storedParams.aspectScale = Self.aspectScale(
                sourceWidth: texture.width, sourceHeight: texture.height,
                outputAspect: Self.outputAspect(ratio, landscape: frameOrientation == .landscape)
            )
            applyFramingClampLocked(baseScale: storedParams.aspectScale)
        }
        textureLock.unlock()
        notifyAspectRatioChange(ratio)
    }

    /// Select the crop independently of the physical interface orientation.
    func setFrameOrientation(_ orientation: FrameOrientation) {
        textureLock.lock()
        frameOrientation = orientation
        let ratio = currentAspectRatio
        if let texture = currentCameraTexture {
            storedParams.aspectScale = Self.aspectScale(
                sourceWidth: texture.width, sourceHeight: texture.height,
                outputAspect: Self.outputAspect(ratio, landscape: orientation == .landscape)
            )
            applyFramingClampLocked(baseScale: storedParams.aspectScale)
        }
        textureLock.unlock()
    }

    /// Keep camera pixels upright as the interface rotates, without changing the crop.
    func setInterfaceOrientation(_ orientation: UIInterfaceOrientation) {
        let videoOrientation: AVCaptureVideoOrientation
        switch orientation {
        case .landscapeLeft: videoOrientation = .landscapeLeft
        case .landscapeRight: videoOrientation = .landscapeRight
        default: videoOrientation = .portrait
        }

        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.captureOrientation = videoOrientation
            self.updateCaptureConnections()
        }
    }

    private func updateCaptureConnections() {
        for output in [videoOutput, photoOutput] {
            guard let connection = output.connection(with: .video) else { continue }
            if connection.isVideoOrientationSupported { connection.videoOrientation = captureOrientation }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                let isFront = captureSession.inputs.compactMap { $0 as? AVCaptureDeviceInput }.first?.device.position == .front
                connection.isVideoMirrored = isFront && frontMirrorEnabled
            }
        }
    }

    private static func outputAspect(_ ratio: CameraPreset.AspectRatio, landscape: Bool) -> Float {
        Float(landscape ? ratio.widthToHeight : ratio.portraitWidthToHeight)
    }

    private func notifyAspectRatioChange(_ ratio: CameraPreset.AspectRatio) {
        if Thread.isMainThread {
            onAspectRatioChange?(ratio)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.onAspectRatioChange?(ratio)
            }
        }
    }

    /// Atomically switch the LUT and effects while preserving independently selected framing.
    func apply(preset: CameraPreset, respectPresetAspectRatio: Bool = false) {
        let lutTexture = cachedLUTTexture(for: preset)

        textureLock.lock()
        currentLUTTexture = lutTexture
        if respectPresetAspectRatio {
            let mapped = Self.supportedCaptureRatio(for: preset.aspectRatio)
            aspectRatioOverride = mapped
        }
        let effectiveRatio = aspectRatioOverride ?? Self.supportedCaptureRatio(for: preset.aspectRatio)
        currentAspectRatio = effectiveRatio
        currentPresetID = preset.id
        let adjustments = adjustmentsByCamera[preset.id] ?? FilmAdjustments(preset: preset)
        adjustments.apply(to: &storedParams)
        storedParams.halationIntensity = min(max(preset.halationIntensity, 0), 1)
        storedParams.lightLeakIntensity = min(max(preset.lightLeakIntensity, 0), 1)
        storedParams.chromaticAberration = min(max(preset.chromaticAberration, 0), 1)
        if let texture = currentCameraTexture {
            storedParams.aspectScale = Self.aspectScale(
                sourceWidth: texture.width, sourceHeight: texture.height,
                outputAspect: Self.outputAspect(effectiveRatio, landscape: frameOrientation == .landscape)
            )
            applyFramingClampLocked(baseScale: storedParams.aspectScale)
        }
        textureLock.unlock()
        notifyAspectRatioChange(effectiveRatio)
    }

    static func supportedCaptureRatio(for ratio: CameraPreset.AspectRatio) -> CameraPreset.AspectRatio {
        ratio == .threeByTwo ? .fourByThree : ratio
    }

    private func cachedLUTTexture(for preset: CameraPreset) -> MTLTexture {
        guard !preset.lutFileName.isEmpty else { return identityLUTTexture }
        let key = Self.lutResourceName(preset.lutFileName)
        textureLock.lock()
        if let cached = lutTextureCache[key] {
            textureLock.unlock()
            return cached
        }
        textureLock.unlock()
        do {
            let loaded = try CubeLUTParser.loadTexture(named: key, device: device)
            textureLock.lock()
            lutTextureCache[key] = loaded
            textureLock.unlock()
            return loaded
        } catch {
            print("加载 LUT [\(preset.lutFileName)] 失败，使用恒等 LUT: \(error)")
            return identityLUTTexture
        }
    }

    private func loadSavedAdjustments() {
        guard let data = UserDefaults.standard.data(forKey: Self.savedAdjustmentsKey),
              let decoded = try? JSONDecoder().decode([String: FilmAdjustments].self, from: data) else {
            return
        }
        textureLock.lock()
        adjustmentsByCamera = decoded.mapValues { $0.clamped }
        textureLock.unlock()
    }

    private func persistAdjustmentsLocked() {
        let snapshot = adjustmentsByCamera
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: Self.savedAdjustmentsKey)
        }
    }

    private static func lutResourceName(_ fileName: String) -> String {
        (fileName as NSString).pathExtension.lowercased() == "cube"
            ? (fileName as NSString).deletingPathExtension : fileName
    }

    func adjustments(for preset: CameraPreset) -> FilmAdjustments {
        textureLock.lock()
        defer { textureLock.unlock() }
        return adjustmentsByCamera[preset.id] ?? FilmAdjustments(preset: preset)
    }

    /// Update one camera without changing another camera or an in-flight photo snapshot.
    func updateAdjustments(_ adjustments: FilmAdjustments, for preset: CameraPreset) {
        textureLock.lock()
        let safe = adjustments.clamped
        adjustmentsByCamera[preset.id] = safe
        if currentPresetID == preset.id { safe.apply(to: &storedParams) }
        persistAdjustmentsLocked()
        textureLock.unlock()
    }

    func resetAdjustments(for preset: CameraPreset) {
        textureLock.lock()
        adjustmentsByCamera.removeValue(forKey: preset.id)
        if currentPresetID == preset.id {
            FilmAdjustments(preset: preset).apply(to: &storedParams)
        }
        persistAdjustmentsLocked()
        textureLock.unlock()
    }

    /// Focus and expose at a normalized viewfinder point (0...1 in visible preview space).
    /// When `lock` is true, locks focus & exposure after settling on the requested point.
    func focusAndExpose(atNormalizedPoint point: CGPoint, lock: Bool, completion: ((Bool) -> Void)? = nil) {
        let clampedX = min(max(point.x, 0.02), 0.98)
        let clampedY = min(max(point.y, 0.02), 0.98)
        sessionQueue.async { [weak self] in
            guard let self,
                  let input = self.captureSession.inputs.compactMap({ $0 as? AVCaptureDeviceInput }).first else {
                DispatchQueue.main.async { completion?(false) }
                return
            }
            let device = input.device
            let isFront = device.position == .front
            let sensorPoint: CGPoint
            switch self.captureOrientation {
            case .landscapeRight:
                sensorPoint = CGPoint(x: isFront ? 1.0 - clampedX : clampedX, y: clampedY)
            case .landscapeLeft:
                sensorPoint = CGPoint(x: isFront ? clampedX : 1.0 - clampedX, y: 1.0 - clampedY)
            default:
                sensorPoint = CGPoint(x: clampedY, y: isFront ? clampedX : 1.0 - clampedX)
            }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = sensorPoint
                    if device.isFocusModeSupported(.autoFocus) {
                        device.focusMode = .autoFocus
                    }
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = sensorPoint
                    if device.isExposureModeSupported(.autoExpose) {
                        device.exposureMode = .autoExpose
                    }
                }
                device.isSubjectAreaChangeMonitoringEnabled = !lock
                device.unlockForConfiguration()
                if lock {
                    self.sessionQueue.asyncAfter(deadline: .now() + 0.35) { [weak device] in
                        guard let device else { return }
                        do {
                            try device.lockForConfiguration()
                            if device.isFocusModeSupported(.locked) { device.focusMode = .locked }
                            if device.isExposureModeSupported(.locked) { device.exposureMode = .locked }
                            device.unlockForConfiguration()
                        } catch {}
                    }
                }
                DispatchQueue.main.async { completion?(true) }
            } catch {
                DispatchQueue.main.async { completion?(false) }
            }
        }
    }

    /// Render any imported UIImage through the real Metal 33^3 3D LUT pipeline (for Darkroom editing).
    /// Pass `maxEdge: nil` to preserve full original pixel resolution (clamped only by safe GPU texture limit).
    func renderImportedImage(
        _ image: UIImage,
        preset: CameraPreset,
        adjustments: FilmAdjustments,
        maxEdge: CGFloat? = nil,
        completion: @escaping (UIImage?) -> Void
    ) {
        let lutTexture = cachedLUTTexture(for: preset)
        var params = FilmParams()
        adjustments.apply(to: &params)
        params.halationIntensity = min(max(preset.halationIntensity, 0), 1)
        params.lightLeakIntensity = min(max(preset.lightLeakIntensity, 0), 1)
        params.chromaticAberration = min(max(preset.chromaticAberration, 0), 1)
        params.aspectScale = SIMD2<Float>(1, 1)
        params.zoomScale = 1.0
        params.panOffset = .zero
        params.timeSeed = Float.random(in: 0...1000)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self, let sourceTexture = self.texture(from: image, maxEdge: maxEdge) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            let width = sourceTexture.width
            let height = sourceTexture.height
            let outDesc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm,
                width: width,
                height: height,
                mipmapped: false
            )
            outDesc.usage = [.renderTarget, .shaderRead]
            outDesc.storageMode = .shared
            guard let outputTexture = self.device.makeTexture(descriptor: outDesc),
                  let commandBuffer = self.commandQueue.makeCommandBuffer(),
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: {
                      let pass = MTLRenderPassDescriptor()
                      pass.colorAttachments[0].texture = outputTexture
                      pass.colorAttachments[0].loadAction = .clear
                      pass.colorAttachments[0].storeAction = .store
                      return pass
                  }()) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            var renderParams = params
            encoder.setRenderPipelineState(self.pipelineState)
            encoder.setVertexBytes(&renderParams, length: MemoryLayout<FilmParams>.stride, index: 0)
            encoder.setFragmentBytes(&renderParams, length: MemoryLayout<FilmParams>.stride, index: 0)
            encoder.setFragmentTexture(sourceTexture, index: 0)
            encoder.setFragmentTexture(lutTexture, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()
            commandBuffer.commit()
            commandBuffer.waitUntilCompleted()
            let rendered = commandBuffer.status == .completed ? self.uiImage(from: outputTexture) : nil
            DispatchQueue.main.async { completion(rendered) }
        }
    }

    private func texture(from image: UIImage, maxEdge: CGFloat?) -> MTLTexture? {
        guard let cgImage = image.cgImage else { return nil }
        let orientation = Self.cgOrientation(from: image.imageOrientation)
        var ciImage = CIImage(cgImage: cgImage).oriented(orientation)
        let extent = ciImage.extent
        let longest = max(extent.width, extent.height)
        let safeLimit: CGFloat = 8192
        let limit = maxEdge.map { min($0, safeLimit) } ?? safeLimit
        if longest > limit, longest > 0 {
            let scale = limit / longest
            ciImage = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }
        let integral = ciImage.extent.integral
        let width = Int(integral.width)
        let height = Int(integral.height)
        guard width > 0, height > 0 else { return nil }
        let shifted = integral.origin == .zero
            ? ciImage
            : ciImage.transformed(by: CGAffineTransform(translationX: -integral.origin.x, y: -integral.origin.y))

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.usage = [.shaderWrite, .shaderRead]
        descriptor.storageMode = .private
        guard let texture = device.makeTexture(descriptor: descriptor),
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return nil
        }
        let destination = CIRenderDestination(mtlTexture: texture, commandBuffer: commandBuffer)
        destination.isFlipped = true
        destination.colorSpace = nil
        do {
            _ = try ciContext.startTask(toRender: shifted, to: destination)
        } catch {
            return nil
        }
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        return commandBuffer.status == .completed ? texture : nil
    }

    private static func cgOrientation(from orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }

    /// 拍照：复用同一套 Metal Shader 渲染高分辨率成片
    func capturePhoto(flashMode: AVCaptureDevice.FlashMode = .auto, completion: @escaping (UIImage?) -> Void) {
        let settings = AVCapturePhotoSettings(format: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        textureLock.lock()
        guard photoCaptureState == nil else {
            textureLock.unlock()
            DispatchQueue.main.async { completion(nil) }
            return
        }
        let captureBaseScale = currentCameraTexture.map { texture in
            Self.aspectScale(sourceWidth: texture.width, sourceHeight: texture.height,
                             outputAspect: Self.outputAspect(currentAspectRatio, landscape: frameOrientation == .landscape))
        } ?? storedParams.aspectScale
        applyFramingClampLocked(baseScale: captureBaseScale)
        var captureParams = storedParams
        captureParams.aspectScale = captureBaseScale
        photoCaptureState = PhotoCaptureState(
            uniqueID: settings.uniqueID, params: captureParams, lutTexture: currentLUTTexture,
            outputAspect: Double(Self.outputAspect(currentAspectRatio, landscape: frameOrientation == .landscape)),
            zoomScale: framingZoomScale,
            panOffset: framingPanOffset,
            completion: completion
        )
        textureLock.unlock()

        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.captureSession.isRunning,
                  let connection = self.photoOutput.connection(with: .video),
                  connection.isActive, connection.isEnabled else {
                self.finishPhotoCapture(with: nil, uniqueID: settings.uniqueID)
                return
            }
            let hasFlash = self.captureSession.inputs.compactMap { $0 as? AVCaptureDeviceInput }.first?.device.hasFlash == true
            settings.flashMode = hasFlash ? flashMode : .off
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func finishPhotoCapture(with image: UIImage?, uniqueID: Int64) {
        textureLock.lock()
        guard photoCaptureState?.uniqueID == uniqueID else {
            textureLock.unlock()
            return
        }
        let completion = photoCaptureState?.completion
        photoCaptureState = nil
        textureLock.unlock()
        DispatchQueue.main.async { completion?(image) }
    }

    // MARK: - 摄像头配置

    private func configureAndStartSession() {
        guard !captureSession.isRunning else { return }

        // Returning from another screen should restart the existing session, not add a second input.
        if !captureSession.inputs.isEmpty {
            captureSession.startRunning()
            return
        }

        captureSession.beginConfiguration()
        captureSession.sessionPreset = .photo

        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera),
              captureSession.canAddInput(input) else {
            captureSession.commitConfiguration()
            return
        }
        captureSession.addInput(input)

        // 配置实时预览视频流为 32BGRA
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "com.filmcamera.videoQueue"))

        if captureSession.canAddOutput(videoOutput) {
            captureSession.addOutput(videoOutput)
            updateCaptureConnections()
        }

        if captureSession.canAddOutput(photoOutput) {
            captureSession.addOutput(photoOutput)
            updateCaptureConnections()
        }

        captureSession.commitConfiguration()
        captureSession.startRunning()
    }

    // MARK: - 离屏渲染高分辨率照片

    private func renderOffscreen(sourceTexture: MTLTexture, state: PhotoCaptureState) -> UIImage? {
        let outputAspect = state.outputAspect
        let sourceAspect = Double(sourceTexture.width) / Double(sourceTexture.height)
        let width: Int
        let height: Int
        if sourceAspect > outputAspect {
            height = sourceTexture.height
            width = max(1, min(sourceTexture.width, Int((Double(height) * outputAspect).rounded())))
        } else {
            width = sourceTexture.width
            height = max(1, min(sourceTexture.height, Int((Double(width) / outputAspect).rounded())))
        }

        let outDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        outDesc.usage = [.renderTarget, .shaderRead]
        outDesc.storageMode = .shared

        guard let outputTexture = device.makeTexture(descriptor: outDesc),
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return nil
        }

        let passDesc = MTLRenderPassDescriptor()
        passDesc.colorAttachments[0].texture = outputTexture
        passDesc.colorAttachments[0].loadAction = .clear
        passDesc.colorAttachments[0].storeAction = .store

        var photoParams = state.params
        let baseScale = Self.aspectScale(
            sourceWidth: sourceTexture.width, sourceHeight: sourceTexture.height,
            outputAspect: Float(width) / Float(height)
        )
        let zoom = Self.clampedZoom(state.zoomScale)
        photoParams.aspectScale = baseScale
        photoParams.zoomScale = zoom
        photoParams.panOffset = Self.clampPan(state.panOffset, baseScale: baseScale, zoomScale: zoom)
        photoParams.timeSeed = Float.random(in: 0...1000)

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDesc) else { return nil }
        encoder.setRenderPipelineState(pipelineState)
        encoder.setVertexBytes(&photoParams, length: MemoryLayout<FilmParams>.stride, index: 0)
        encoder.setFragmentBytes(&photoParams, length: MemoryLayout<FilmParams>.stride, index: 0)
        encoder.setFragmentTexture(sourceTexture, index: 0)
        encoder.setFragmentTexture(state.lutTexture, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        guard commandBuffer.status == .completed else { return nil }

        return uiImage(from: outputTexture)
    }

    /// Center-crop UVs without stretching, shared by preview and high-resolution capture.
    private static func aspectScale(sourceWidth: Int, sourceHeight: Int, outputAspect: Float) -> SIMD2<Float> {
        let sourceAspect = Float(sourceWidth) / Float(max(sourceHeight, 1))
        if outputAspect > sourceAspect {
            return SIMD2<Float>(1, sourceAspect / outputAspect)
        }
        return SIMD2<Float>(outputAspect / sourceAspect, 1)
    }

    /// Apply EXIF orientation & mirroring metadata from AVCapturePhoto.pixelBuffer on GPU.
    /// AVCapturePhoto delivers raw sensor pixels and stores rotation/mirroring in kCGImagePropertyOrientation.
    private func orientedTexture(from pixelBuffer: CVPixelBuffer,
                                 orientation: CGImagePropertyOrientation) -> MTLTexture? {
        if orientation == .up {
            guard let cache = textureCache else { return nil }
            let width = CVPixelBufferGetWidth(pixelBuffer)
            let height = CVPixelBufferGetHeight(pixelBuffer)
            var cvTextureOut: CVMetalTexture?
            let status = CVMetalTextureCacheCreateTextureFromImage(
                kCFAllocatorDefault,
                cache,
                pixelBuffer,
                nil,
                .bgra8Unorm,
                width,
                height,
                0,
                &cvTextureOut
            )
            guard status == kCVReturnSuccess, let cvTexture = cvTextureOut else { return nil }
            return CVMetalTextureGetTexture(cvTexture)
        }

        let oriented = CIImage(cvPixelBuffer: pixelBuffer).oriented(orientation)
        let extent = oriented.extent.integral
        let width = Int(extent.width)
        let height = Int(extent.height)
        guard width > 0, height > 0 else { return nil }

        let shifted = extent.origin == .zero
            ? oriented
            : oriented.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.usage = [.shaderWrite, .shaderRead]
        descriptor.storageMode = .private

        guard let texture = device.makeTexture(descriptor: descriptor),
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return nil
        }

        let destination = CIRenderDestination(mtlTexture: texture, commandBuffer: commandBuffer)
        destination.isFlipped = true
        destination.colorSpace = nil

        do {
            _ = try ciContext.startTask(toRender: shifted, to: destination)
        } catch {
            return nil
        }

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        guard commandBuffer.status == .completed else { return nil }
        return texture
    }

    private func uiImage(from texture: MTLTexture) -> UIImage? {
        let width = texture.width
        let height = texture.height
        let bytesPerRow = width * 4
        var rawBytes = [UInt8](repeating: 0, count: bytesPerRow * height)

        texture.getBytes(
            &rawBytes,
            bytesPerRow: bytesPerRow,
            from: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0
        )

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue

        guard let context = CGContext(
            data: &rawBytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ), let cgImage = context.makeImage() else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}

// MARK: - 实时视频帧回调 (零拷贝转 MTLTexture)
extension FilmCameraEngine: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let cache = textureCache else { return }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        var cvTextureOut: CVMetalTexture?

        let status = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault,
            cache,
            pixelBuffer,
            nil,
            .bgra8Unorm,
            width,
            height,
            0,
            &cvTextureOut
        )

        guard status == kCVReturnSuccess,
              let cvTexture = cvTextureOut,
              let mtlTexture = CVMetalTextureGetTexture(cvTexture) else { return }

        textureLock.lock()
        currentCameraTexture = mtlTexture
        let baseScale = Self.aspectScale(
            sourceWidth: mtlTexture.width, sourceHeight: mtlTexture.height,
            outputAspect: Self.outputAspect(currentAspectRatio, landscape: frameOrientation == .landscape)
        )
        storedParams.aspectScale = baseScale
        applyFramingClampLocked(baseScale: baseScale)
        textureLock.unlock()
    }
}

// MARK: - MTKView 实时渲染代理
extension FilmCameraEngine: MTKViewDelegate {
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        textureLock.lock()
        let cameraTex = currentCameraTexture
        let lutTex = currentLUTTexture
        // Use the same selected crop as the photo, independent of drawable resolution.
        guard let cameraTex else {
            textureLock.unlock()
            return
        }
        let baseScale = Self.aspectScale(
            sourceWidth: cameraTex.width, sourceHeight: cameraTex.height,
            outputAspect: Float(max(view.bounds.width, 1) / max(view.bounds.height, 1))
        )
        var frameParams = storedParams
        frameParams.aspectScale = baseScale
        // Rangefinder preview always shows the unzoomed wide-angle field of view.
        frameParams.zoomScale = 1.0
        frameParams.panOffset = .zero
        textureLock.unlock()
        frameParams.timeSeed = Float(CACurrentMediaTime().truncatingRemainder(dividingBy: 100.0))

        guard let drawable = view.currentDrawable,
              let passDesc = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDesc) else {
            return
        }

        encoder.setRenderPipelineState(pipelineState)
        encoder.setVertexBytes(&frameParams, length: MemoryLayout<FilmParams>.stride, index: 0)
        encoder.setFragmentBytes(&frameParams, length: MemoryLayout<FilmParams>.stride, index: 0)
        encoder.setFragmentTexture(cameraTex, index: 0)
        encoder.setFragmentTexture(lutTex, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}

// MARK: - 拍照成片回调
extension FilmCameraEngine: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        let captureID = photo.resolvedSettings.uniqueID
        guard error == nil,
              let pixelBuffer = photo.pixelBuffer else {
            finishPhotoCapture(with: nil, uniqueID: captureID)
            return
        }

        let orientationValue = (photo.metadata[kCGImagePropertyOrientation as String] as? NSNumber)?.uint32Value
        let exifOrientation = orientationValue.flatMap(CGImagePropertyOrientation.init(rawValue:)) ?? .up

        guard let mtlTexture = orientedTexture(from: pixelBuffer, orientation: exifOrientation) else {
            finishPhotoCapture(with: nil, uniqueID: captureID)
            return
        }

        textureLock.lock()
        let state = photoCaptureState
        textureLock.unlock()
        guard let state, state.uniqueID == captureID else { return }
        let image = renderOffscreen(sourceTexture: mtlTexture, state: state)
        finishPhotoCapture(with: image, uniqueID: captureID)
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        if error != nil {
            finishPhotoCapture(with: nil, uniqueID: resolvedSettings.uniqueID)
        }
    }
}
