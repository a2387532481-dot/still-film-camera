import AVFoundation
import CoreLocation
import CoreMotion
import MediaPlayer
import MetalKit
import Photos
import UIKit

/// Minimal camera: three top actions, framing tools, and a three-slot shutter row.
final class CameraViewController: UIViewController, UIGestureRecognizerDelegate, CLLocationManagerDelegate {
    private let viewfinderClipContainer = UIView()
    private let mtkView = MTKView()
    private let instantFrameCard = UIView()
    private let instantDateLabel = UILabel()
    private let focusReticleView = UIView()
    private var focusFadeWorkItem: DispatchWorkItem?
    private var standardViewfinderConstraints: [NSLayoutConstraint] = []
    private var instantViewfinderConstraints: [NSLayoutConstraint] = []
    private var engine: FilmCameraEngine?
    private let presets = CameraPreset.load()
    private let topBar = UIView()
    private let viewfinderArea = UIView()
    private let dockContent = UIView()
    private let toolStrip = UIStackView()
    private let shutterRow = UIStackView()
    private let ratioButton = UIButton(type: .system)
    private let rotateButton = UIButton(type: .system)
    private let flashButton = UIButton(type: .system)
    private let dateButton = UIButton(type: .system)
    private let flipButton = UIButton(type: .system)
    private let adjustButton = UIButton(type: .custom)
    private let cameraButton = UIButton(type: .system)
    private let thumbnailButton = UIButton(type: .custom)
    private let shutterButton = UIButton(type: .system)
    private let countLabel = UILabel()
    private let dateLabel = UILabel()
    private let reticles = CAShapeLayer()
    private let flashOverlay = UIView()
    private let toastLabel = UILabel()
    private let zoomBadge = UIButton(type: .system)
    private let brightlineMask = CAShapeLayer()
    private let brightlineFrame = CAShapeLayer()
    private let brightlineGrid = CAShapeLayer()
    private let levelOverlay = UIView()
    private let levelLeftTickView = UIView()
    private let levelRightTickView = UIView()
    private let levelBarView = UIView()
    private var mtkBoundsObservation: NSKeyValueObservation?
    private let gridButton = UIButton(type: .system)
    private let temperaturePill = UIButton(type: .system)
    private let focalPill = UIButton(type: .system)
    private let exposurePill = UIButton(type: .system)
    private let quickSlider = UISlider()
    private var quickAdjustmentKey: WritableKeyPath<FilmAdjustments, Float>?
    private let focalLabel = UILabel()
    private var focalCenterConstraint: NSLayoutConstraint?
    private var focalTopConstraint: NSLayoutConstraint?
    private let shutterFeedback = UIImpactFeedbackGenerator(style: .medium)
    private let selectionFeedback = UISelectionFeedbackGenerator()
    private var recentImage: UIImage?
    private var photoCount = 0
    private var selectedPresetIndex = 0
    private var wantsDate = true
    private var flashMode: AVCaptureDevice.FlashMode = .auto
    private var isCapturing = false
    private var isLandscapeLayout = false
    private var toastWorkItem: DispatchWorkItem?
    private var zoomBadgeWorkItem: DispatchWorkItem?
    private var pinchStartZoom: Float = 1.0
    private var viewfinderAspectConstraint: NSLayoutConstraint?
    private var viewfinderAspectIsLandscape = false
    private var portraitLayoutConstraints: [NSLayoutConstraint] = []
    private var landscapeLayoutConstraints: [NSLayoutConstraint] = []
    private var railWidthConstraint: NSLayoutConstraint?
    private var shutterSizeConstraint: NSLayoutConstraint?
    private var dockHeightConstraint: NSLayoutConstraint?
    private let adjustmentPanel = UIStackView()
    private let adjustmentHeading = UILabel()
    private let resetButton = UIButton(type: .system)
    private var adjustmentPanelHeightConstraint: NSLayoutConstraint?
    private var adjustmentHeaderHeightConstraint: NSLayoutConstraint?
    private var adjustmentRowHeightConstraints: [NSLayoutConstraint] = []
    private var adjustmentPanelLeadingConstraint: NSLayoutConstraint?
    private var adjustmentPanelTrailingConstraint: NSLayoutConstraint?
    private var adjustmentSliders: [UISlider] = []
    private var adjustmentValues: [UILabel] = []
    private let panelSegment = UISegmentedControl(items: ["画面调节", "相机设置"])
    private let cameraSettingsScroll = UIScrollView()
    private let cameraSettingsStack = UIStackView()
    private var cameraSettingSwitches: [UISwitch] = []
    private var cameraSettingsVisible = false
    private let adjustmentNames = ["曝光", "强度", "颗粒", "暗角", "色温"]
    private let adjustmentKeys: [WritableKeyPath<FilmAdjustments, Float>] = [
        \.exposureOffset, \.lutIntensity, \.grainIntensity, \.vignetteStrength, \.temperature
    ]
    private let adjustmentMinimums: [Float] = [-1, 0, 0, 0, -1]
    private let adjustmentMaximums: [Float] = [1, 1, 0.15, 1, 1]
    private let captureRatios: [CameraPreset.AspectRatio] = [.fourByThree, .sixteenByNine, .oneByOne]
    private var selectedAspectRatio: CameraPreset.AspectRatio = .fourByThree
    private var frameOrientation: FrameOrientation = .portrait
    private var frontMirrorEnabled = UserDefaults.standard.object(forKey: "frontMirrorEnabled") as? Bool ?? true
    private var levelEnabled = UserDefaults.standard.object(forKey: "levelEnabled") as? Bool ?? false
    private var locationEnabled = UserDefaults.standard.object(forKey: "locationEnabled") as? Bool ?? false
    private var volumeShutterEnabled = UserDefaults.standard.object(forKey: "volumeShutterEnabled") as? Bool ?? true
    private var autoPresetRatioEnabled = UserDefaults.standard.object(forKey: "autoPresetRatioEnabled") as? Bool ?? true
    private let hiddenVolumeView = MPVolumeView(frame: CGRect(x: -1000, y: -1000, width: 1, height: 1))
    private var volumeObservation: NSKeyValueObservation?
    private var baselineVolume: Float = 0.5
    private var isRestoringVolume = false
    private let motionManager = CMMotionManager()
    private let locationManager = CLLocationManager()
    private var latestLocation: CLLocation?
    private var smoothedRoll: Double = 0
    private var levelBaseAngle: Double = 0
    private var levelIsActive = false
    private var dateEnabled: Bool { wantsDate && presets[selectedPresetIndex].supportsDateStamp }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        for area in [topBar, viewfinderArea, dockContent, shutterRow] {
            area.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(area)
        }
        configureTopBar()
        configureToolStrip()
        configureAdjustmentPanel()
        configureShutterRow()
        configureViewfinder()
        configureLevelOverlay()
        configureToast()
        configureLayout()
        restorePersistedCameraState()
        topBar.isHidden = true
        hiddenVolumeView.alpha = 0.001
        view.addSubview(hiddenVolumeView)
        engine = FilmCameraEngine(mtkView: mtkView)
        engine?.setFrontMirrorEnabled(frontMirrorEnabled)
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        engine?.onAspectRatioChange = { [weak self] ratio in
            guard let self else { return }
            self.updateViewfinderRatio(ratio, animated: self.view.window != nil)
        }
        isLandscapeLayout = view.bounds.width > view.bounds.height
        applyOrientationLayout(animated: false)
        engine?.setInterfaceOrientation(currentInterfaceOrientation)
        engine?.setFrameOrientation(frameOrientation)
        engine?.setAspectRatio(selectedAspectRatio)
        selectPreset(at: selectedPresetIndex, userInitiated: false)
        updateViewfinderRatio(selectedAspectRatio, animated: false)
        refreshFlash()
        shutterButton.isEnabled = engine != nil
        selectionFeedback.prepare()
        shutterFeedback.prepare()
    }

    private func restorePersistedCameraState() {
        let defaults = UserDefaults.standard
        if let savedID = defaults.string(forKey: "lastPresetID"),
           let idx = presets.firstIndex(where: { $0.id == savedID }) {
            selectedPresetIndex = idx
        }
        if let savedRatioRaw = defaults.string(forKey: "lastAspectRatio"),
           let savedRatio = CameraPreset.AspectRatio(rawValue: savedRatioRaw),
           captureRatios.contains(savedRatio) {
            selectedAspectRatio = savedRatio
        }
        if let savedOrientRaw = defaults.string(forKey: "lastFrameOrientation"),
           let savedOrient = FrameOrientation(rawValue: savedOrientRaw) {
            frameOrientation = savedOrient
        }
        if defaults.object(forKey: "wantsDate") != nil {
            wantsDate = defaults.bool(forKey: "wantsDate")
        }
        if defaults.object(forKey: "flashMode") != nil,
           let mode = AVCaptureDevice.FlashMode(rawValue: defaults.integer(forKey: "flashMode")) {
            flashMode = mode
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshDate()
        if levelEnabled { startLevelUpdates() }
        if locationEnabled { updateLocationAuthorization() }
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            guard granted else { return }
            DispatchQueue.main.async {
                guard let self, self.viewIfLoaded?.window != nil else { return }
                self.engine?.startSession()
            }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if volumeShutterEnabled { startVolumeShutterMonitoring() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        engine?.stopSession()
        stopLevelUpdates()
        stopVolumeShutterMonitoring()
        locationManager.stopUpdatingLocation()
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        [.portrait, .landscapeLeft, .landscapeRight]
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            guard let self else { return }
            self.isLandscapeLayout = size.width > size.height
            self.applyOrientationLayout(animated: false)
            self.view.layoutIfNeeded()
        }, completion: { [weak self] _ in
            guard let self else { return }
            self.engine?.setInterfaceOrientation(self.currentInterfaceOrientation)
        })
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutViewfinderOverlays()
    }

    private func layoutViewfinderOverlays() {
        let clipBounds = viewfinderClipContainer.bounds
        guard clipBounds.width > 0, clipBounds.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let rect = clipBounds.insetBy(dx: 10, dy: 10)
        let path = UIBezierPath()
        for (x, y, dx, dy) in [(rect.minX, rect.minY, CGFloat(1), CGFloat(1)),
                              (rect.maxX, rect.minY, -1, 1),
                              (rect.minX, rect.maxY, 1, -1),
                              (rect.maxX, rect.maxY, -1, -1)] {
            path.move(to: CGPoint(x: x + 13 * dx, y: y))
            path.addLine(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x, y: y + 13 * dy))
        }
        reticles.frame = clipBounds
        reticles.path = path.cgPath
        updateInstantFrameOverlay()
        updateBrightlineOverlay()
        CATransaction.commit()
    }

    private func updateInstantFrameOverlay() {
        let isInstant = presets.indices.contains(selectedPresetIndex) && presets[selectedPresetIndex].hasInstantFrame
        instantFrameCard.isHidden = !isInstant
        let clipFrame = viewfinderClipContainer.frame
        guard isInstant, clipFrame.width > 0, clipFrame.height > 0 else { return }
        let side = (clipFrame.width * 0.08).rounded()
        let bottom = (clipFrame.height * 0.20).rounded()
        instantFrameCard.frame = CGRect(
            x: clipFrame.minX - side,
            y: clipFrame.minY - side,
            width: clipFrame.width + side * 2,
            height: clipFrame.height + side + bottom
        )
        instantDateLabel.frame = CGRect(
            x: side,
            y: clipFrame.height + side + max(2, (bottom - 18) * 0.5),
            width: max(0, clipFrame.width),
            height: 18
        )
        instantDateLabel.isHidden = !dateEnabled
    }

    private func updateBrightlineOverlay() {
        let clipBounds = viewfinderClipContainer.bounds
        guard let engine, clipBounds.width > 0, clipBounds.height > 0 else { return }
        let zoom = engine.currentZoomScale
        focalPill.setTitle("\(Int((26 * zoom).rounded()))", for: .normal)
        let bounds = clipBounds.insetBy(dx: 1, dy: 1)
        let rectWidth = bounds.width / CGFloat(zoom)
        let rectHeight = bounds.height / CGFloat(zoom)
        let rect = CGRect(x: bounds.midX - rectWidth / 2,
                          y: bounds.midY - rectHeight / 2,
                          width: rectWidth,
                          height: rectHeight)
        let activeZoom = zoom > 1.01
        let maskPath = UIBezierPath(rect: bounds)
        maskPath.append(UIBezierPath(roundedRect: rect, cornerRadius: 12))
        brightlineMask.frame = clipBounds
        brightlineMask.path = maskPath.cgPath
        brightlineMask.isHidden = !activeZoom
        brightlineFrame.frame = clipBounds
        brightlineFrame.path = UIBezierPath(roundedRect: rect, cornerRadius: 12).cgPath
        brightlineFrame.isHidden = !activeZoom
        let gridRect = activeZoom ? rect : bounds
        let gridPath = UIBezierPath()
        for fraction in [CGFloat(1.0 / 3.0), CGFloat(2.0 / 3.0)] {
            gridPath.move(to: CGPoint(x: gridRect.minX + gridRect.width * fraction, y: gridRect.minY))
            gridPath.addLine(to: CGPoint(x: gridRect.minX + gridRect.width * fraction, y: gridRect.maxY))
            gridPath.move(to: CGPoint(x: gridRect.minX, y: gridRect.minY + gridRect.height * fraction))
            gridPath.addLine(to: CGPoint(x: gridRect.maxX, y: gridRect.minY + gridRect.height * fraction))
        }
        brightlineGrid.frame = clipBounds
        brightlineGrid.path = gridPath.cgPath
        brightlineGrid.isHidden = !gridButton.isSelected
        focalLabel.text = "\(Int((26 * zoom).rounded()))mm"
        focalLabel.isHidden = !activeZoom
        focalCenterConstraint?.constant = 0
        focalTopConstraint?.constant = max(8, rect.minY - 24)
    }

    private var currentInterfaceOrientation: UIInterfaceOrientation {
        view.window?.windowScene?.interfaceOrientation ?? (isLandscapeLayout ? .landscapeRight : .portrait)
    }

    private func configureLayout() {
        let safe = view.safeAreaLayoutGuide
        dockHeightConstraint = dockContent.heightAnchor.constraint(equalToConstant: 48)
        dockHeightConstraint?.isActive = true
        railWidthConstraint = topBar.widthAnchor.constraint(equalToConstant: 236)
        portraitLayoutConstraints = [
            topBar.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            viewfinderArea.topAnchor.constraint(equalTo: safe.topAnchor, constant: 2),
            viewfinderArea.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 24),
            viewfinderArea.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -24),
            viewfinderArea.bottomAnchor.constraint(equalTo: dockContent.topAnchor, constant: -16),
            dockContent.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            dockContent.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12),
            shutterRow.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            shutterRow.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12)
        ]
        landscapeLayoutConstraints = [
            railWidthConstraint!,
            topBar.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            viewfinderArea.topAnchor.constraint(equalTo: safe.topAnchor, constant: 12),
            viewfinderArea.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            viewfinderArea.trailingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: -12),
            viewfinderArea.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -12),
            dockContent.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 8),
            dockContent.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            dockContent.topAnchor.constraint(greaterThanOrEqualTo: topBar.bottomAnchor, constant: 8),
            shutterRow.leadingAnchor.constraint(equalTo: topBar.leadingAnchor),
            shutterRow.trailingAnchor.constraint(equalTo: safe.trailingAnchor)
        ]
        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: safe.topAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 0),
            dockContent.bottomAnchor.constraint(equalTo: shutterRow.topAnchor, constant: -12),
            shutterRow.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8),
            shutterRow.heightAnchor.constraint(equalToConstant: 80)
        ])
    }

    private func applyOrientationLayout(animated: Bool) {
        NSLayoutConstraint.deactivate(portraitLayoutConstraints + landscapeLayoutConstraints)
        railWidthConstraint?.constant = max(view.bounds.width, view.bounds.height) < 620 ? 204 : 236
        NSLayoutConstraint.activate(isLandscapeLayout ? landscapeLayoutConstraints : portraitLayoutConstraints)
        shutterSizeConstraint?.constant = isLandscapeLayout ? 58 : 76
        shutterButton.layer.cornerRadius = isLandscapeLayout ? 29 : 38
        let panelHeight: CGFloat = cameraSettingsVisible ? (isLandscapeLayout ? 194 : 194) : (isLandscapeLayout ? 194 : 222)
        adjustmentPanelHeightConstraint?.constant = panelHeight
        adjustmentRowHeightConstraints.forEach { $0.constant = isLandscapeLayout ? 27 : 30 }
        dockHeightConstraint?.constant = adjustButton.isSelected ? panelHeight : 48
        toolStrip.isHidden = adjustButton.isSelected
        adjustmentPanel.isHidden = !adjustButton.isSelected
        updateViewfinderRatio(selectedAspectRatio, animated: animated)
    }

    private func configureTopBar() {
        let title = UILabel()
        title.text = "FILM"
        title.font = .systemFont(ofSize: 10, weight: .medium)
        title.textColor = .gray
        let controls = UIStackView(arrangedSubviews: [dateButton, flipButton, adjustButton])
        controls.spacing = 2
        for (button, symbol, label, action) in [
            (dateButton, "calendar", "日期水印", #selector(didTapDate)),
            (flipButton, "arrow.triangle.2.circlepath.camera", "翻转前后摄像头", #selector(didTapFlip)),
            (adjustButton, "slider.horizontal.3", "调节相机参数", #selector(didTapAdjust))
        ] {
            button.setImage(UIImage(systemName: symbol), for: .normal)
            button.tintColor = .lightGray
            button.accessibilityLabel = label
            button.addTarget(self, action: action, for: .touchUpInside)
            button.widthAnchor.constraint(equalToConstant: 44).isActive = true
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
        for item in [title, controls] {
            item.translatesAutoresizingMaskIntoConstraints = false
            topBar.addSubview(item)
        }
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 12),
            title.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            controls.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -8),
            controls.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            title.trailingAnchor.constraint(lessThanOrEqualTo: controls.leadingAnchor, constant: -8)
        ])
    }

    private func configureToolStrip() {
        toolStrip.translatesAutoresizingMaskIntoConstraints = false
        toolStrip.axis = .horizontal
        toolStrip.distribution = .fillEqually
        toolStrip.backgroundColor = .clear
        dockContent.addSubview(toolStrip)
        for (button, action) in [(ratioButton, #selector(didTapRatio)), (rotateButton, #selector(didTapRotate)), (dateButton, #selector(didTapDate)), (flashButton, #selector(didTapFlash)), (flipButton, #selector(didTapFlip))] {
            button.titleLabel?.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
            button.setTitleColor(.white, for: .normal)
            button.setTitleColor(.darkGray, for: .disabled)
            button.addTarget(self, action: action, for: .touchUpInside)
            button.tintColor = .white
            toolStrip.addArrangedSubview(button)
        }
        ratioButton.setImage(UIImage(systemName: "aspectratio"), for: .normal)
        rotateButton.setTitle("90°", for: .normal)
        dateButton.setImage(UIImage(systemName: "calendar"), for: .normal)
        flashButton.setImage(UIImage(systemName: "bolt"), for: .normal)
        flipButton.setImage(UIImage(systemName: "camera.rotate"), for: .normal)
        rotateButton.accessibilityLabel = "90度旋转画幅方向"
        ratioButton.accessibilityHint = "切换 3:4、9:16 和 1:1 画幅，旋转可切换横向画幅"
        refreshFlash()
        NSLayoutConstraint.activate([
            toolStrip.leadingAnchor.constraint(equalTo: dockContent.leadingAnchor),
            toolStrip.trailingAnchor.constraint(equalTo: dockContent.trailingAnchor),
            toolStrip.topAnchor.constraint(equalTo: dockContent.topAnchor),
            toolStrip.heightAnchor.constraint(equalToConstant: 48)
        ])
    }

    private func configureShutterRow() {
        shutterRow.axis = .horizontal
        shutterRow.distribution = .fillEqually
        for button in [thumbnailButton, shutterButton, cameraButton] {
            let slot = UIView()
            shutterRow.addArrangedSubview(slot)
            button.translatesAutoresizingMaskIntoConstraints = false
            slot.addSubview(button)
            NSLayoutConstraint.activate([
                button.centerXAnchor.constraint(equalTo: slot.centerXAnchor),
                button.centerYAnchor.constraint(equalTo: slot.centerYAnchor)
            ])
        }
        shutterButton.backgroundColor = .white
        shutterButton.layer.borderWidth = 5
        shutterButton.layer.borderColor = UIColor(white: 0.4, alpha: 1).cgColor
        shutterButton.accessibilityLabel = "拍摄照片"
        shutterButton.addTarget(self, action: #selector(didTapShutter), for: .touchUpInside)
        shutterSizeConstraint = shutterButton.widthAnchor.constraint(equalToConstant: 76)
        shutterSizeConstraint?.isActive = true
        shutterButton.heightAnchor.constraint(equalTo: shutterButton.widthAnchor).isActive = true
        thumbnailButton.setImage(UIImage(systemName: "photo"), for: .normal)
        thumbnailButton.tintColor = .lightGray
        thumbnailButton.imageView?.contentMode = .scaleAspectFill
        thumbnailButton.clipsToBounds = true
        thumbnailButton.layer.cornerRadius = 10
        thumbnailButton.accessibilityLabel = "打开最近照片"
        thumbnailButton.addTarget(self, action: #selector(didTapGallery), for: .touchUpInside)
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        countLabel.backgroundColor = UIColor.black.withAlphaComponent(0.65)
        countLabel.textColor = .white
        countLabel.font = .monospacedSystemFont(ofSize: 9, weight: .medium)
        countLabel.isHidden = true
        thumbnailButton.addSubview(countLabel)
        cameraButton.addTarget(self, action: #selector(didTapCamera), for: .touchUpInside)
        NSLayoutConstraint.activate([
            thumbnailButton.widthAnchor.constraint(equalToConstant: 42),
            thumbnailButton.heightAnchor.constraint(equalToConstant: 42),
            countLabel.trailingAnchor.constraint(equalTo: thumbnailButton.trailingAnchor, constant: -3),
            countLabel.bottomAnchor.constraint(equalTo: thumbnailButton.bottomAnchor, constant: -2),
            cameraButton.widthAnchor.constraint(equalTo: shutterRow.widthAnchor, multiplier: 1.0 / 3.0, constant: -4),
            cameraButton.heightAnchor.constraint(equalToConstant: 64)
        ])
    }

    private func configureViewfinder() {
        instantFrameCard.backgroundColor = UIColor(red: 245.0 / 255.0, green: 244.0 / 255.0, blue: 239.0 / 255.0, alpha: 1)
        instantFrameCard.layer.cornerRadius = 6
        instantFrameCard.isUserInteractionEnabled = false
        instantFrameCard.isHidden = true
        viewfinderArea.addSubview(instantFrameCard)

        instantDateLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        instantDateLabel.textColor = UIColor(red: 138.0 / 255.0, green: 135.0 / 255.0, blue: 126.0 / 255.0, alpha: 1)
        instantDateLabel.isHidden = true
        instantFrameCard.addSubview(instantDateLabel)

        viewfinderClipContainer.translatesAutoresizingMaskIntoConstraints = false
        viewfinderClipContainer.clipsToBounds = true
        viewfinderClipContainer.backgroundColor = .black
        viewfinderClipContainer.layer.cornerRadius = 16
        viewfinderClipContainer.layer.borderWidth = 1
        viewfinderClipContainer.layer.borderColor = UIColor.white.withAlphaComponent(0.28).cgColor
        viewfinderArea.addSubview(viewfinderClipContainer)

        // Pin MTKView to stable full-stage dimensions inside the clipping container so aspect/rotation changes crop cleanly like a mechanical curtain with zero flash or blank gaps.
        mtkView.translatesAutoresizingMaskIntoConstraints = false
        mtkView.isUserInteractionEnabled = false
        viewfinderClipContainer.addSubview(mtkView)

        reticles.strokeColor = UIColor.white.withAlphaComponent(0.65).cgColor
        reticles.fillColor = UIColor.clear.cgColor
        reticles.lineWidth = 1
        viewfinderClipContainer.layer.addSublayer(reticles)
        brightlineMask.fillRule = .evenOdd
        brightlineMask.fillColor = UIColor.black.withAlphaComponent(0.58).cgColor
        brightlineMask.isHidden = true
        viewfinderClipContainer.layer.addSublayer(brightlineMask)
        brightlineFrame.fillColor = UIColor.clear.cgColor
        brightlineFrame.strokeColor = UIColor.white.cgColor
        brightlineFrame.lineWidth = 1.2
        brightlineFrame.isHidden = true
        viewfinderClipContainer.layer.addSublayer(brightlineFrame)
        brightlineGrid.strokeColor = UIColor.white.withAlphaComponent(0.58).cgColor
        brightlineGrid.fillColor = UIColor.clear.cgColor
        brightlineGrid.lineWidth = 0.7
        brightlineGrid.isHidden = true
        viewfinderClipContainer.layer.addSublayer(brightlineGrid)

        focusReticleView.bounds = CGRect(x: 0, y: 0, width: 66, height: 66)
        focusReticleView.layer.borderWidth = 1.4
        focusReticleView.layer.borderColor = UIColor.white.cgColor
        focusReticleView.layer.cornerRadius = 4
        focusReticleView.backgroundColor = .clear
        focusReticleView.alpha = 0
        focusReticleView.isUserInteractionEnabled = false
        viewfinderClipContainer.addSubview(focusReticleView)

        focalLabel.translatesAutoresizingMaskIntoConstraints = false
        focalLabel.textColor = .white
        focalLabel.font = .monospacedSystemFont(ofSize: 12, weight: .semibold)
        focalLabel.textAlignment = .center
        focalLabel.isHidden = true
        viewfinderClipContainer.addSubview(focalLabel)
        adjustButton.translatesAutoresizingMaskIntoConstraints = false
        adjustButton.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        adjustButton.tintColor = UIColor.white.withAlphaComponent(0.75)
        adjustButton.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        adjustButton.layer.cornerRadius = 17
        adjustButton.accessibilityLabel = "更多设置"
        adjustButton.addTarget(self, action: #selector(didTapAdjust), for: .touchUpInside)
        viewfinderClipContainer.addSubview(adjustButton)
        gridButton.translatesAutoresizingMaskIntoConstraints = false
        gridButton.setImage(UIImage(systemName: "grid"), for: .normal)
        gridButton.tintColor = .white
        gridButton.backgroundColor = UIColor.black.withAlphaComponent(0.38)
        gridButton.layer.cornerRadius = 15
        gridButton.accessibilityLabel = "网格"
        gridButton.addTarget(self, action: #selector(didTapGrid), for: .touchUpInside)
        viewfinderClipContainer.addSubview(gridButton)
        let brightlineControls = UIStackView(arrangedSubviews: [temperaturePill, focalPill, exposurePill])
        brightlineControls.translatesAutoresizingMaskIntoConstraints = false
        brightlineControls.axis = .horizontal
        brightlineControls.spacing = 6
        for (button, symbol, title, action) in [
            (temperaturePill, "thermometer.medium", "", #selector(didTapTemperature)),
            (focalPill, nil as String?, "26", #selector(didTapFocal)),
            (exposurePill, "sun.max", " 0", #selector(didTapExposure))
        ] {
            if let symbol {
                button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)), for: .normal)
            }
            button.setTitle(title, for: .normal)
            button.titleLabel?.font = .monospacedSystemFont(ofSize: 11, weight: .semibold)
            button.setTitleColor(.white, for: .normal)
            button.tintColor = .white
            button.backgroundColor = UIColor.black.withAlphaComponent(0.58)
            button.layer.cornerRadius = 15
            button.contentEdgeInsets = UIEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
            button.addTarget(self, action: action, for: .touchUpInside)
        }
        temperaturePill.accessibilityLabel = "色温"
        focalPill.accessibilityLabel = "焦段"
        exposurePill.accessibilityLabel = "曝光"
        viewfinderClipContainer.addSubview(brightlineControls)
        quickSlider.translatesAutoresizingMaskIntoConstraints = false
        quickSlider.minimumValue = -1
        quickSlider.maximumValue = 1
        quickSlider.minimumTrackTintColor = .systemYellow
        quickSlider.isHidden = true
        quickSlider.addTarget(self, action: #selector(didChangeQuickAdjustment(_:)), for: .valueChanged)
        viewfinderClipContainer.addSubview(quickSlider)
        dateLabel.translatesAutoresizingMaskIntoConstraints = false
        dateLabel.textColor = .systemOrange
        dateLabel.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        viewfinderClipContainer.addSubview(dateLabel)
        flashOverlay.translatesAutoresizingMaskIntoConstraints = false
        flashOverlay.backgroundColor = .white
        flashOverlay.alpha = 0
        flashOverlay.isUserInteractionEnabled = false
        viewfinderClipContainer.addSubview(flashOverlay)
        configureFramingGestures()
        zoomBadge.translatesAutoresizingMaskIntoConstraints = false
        zoomBadge.isHidden = true
        zoomBadge.alpha = 0
        zoomBadge.setTitleColor(.white, for: .normal)
        zoomBadge.titleLabel?.font = .monospacedSystemFont(ofSize: 12, weight: .semibold)
        zoomBadge.backgroundColor = UIColor.black.withAlphaComponent(0.52)
        zoomBadge.layer.cornerRadius = 15
        zoomBadge.clipsToBounds = true
        zoomBadge.contentEdgeInsets = UIEdgeInsets(top: 6, left: 11, bottom: 6, right: 11)
        zoomBadge.accessibilityLabel = "构图倍率，轻点重置"
        zoomBadge.addTarget(self, action: #selector(didTapZoomBadge), for: .touchUpInside)
        viewfinderClipContainer.addSubview(zoomBadge)
        let preferredWidth = viewfinderClipContainer.widthAnchor.constraint(equalTo: viewfinderArea.widthAnchor)
        preferredWidth.priority = .defaultHigh
        let preferredHeight = viewfinderClipContainer.heightAnchor.constraint(equalTo: viewfinderArea.heightAnchor)
        preferredHeight.priority = .defaultHigh
        standardViewfinderConstraints = [
            viewfinderClipContainer.centerYAnchor.constraint(equalTo: viewfinderArea.centerYAnchor),
            viewfinderClipContainer.widthAnchor.constraint(lessThanOrEqualTo: viewfinderArea.widthAnchor),
            viewfinderClipContainer.heightAnchor.constraint(lessThanOrEqualTo: viewfinderArea.heightAnchor),
            preferredWidth,
            preferredHeight
        ]
        let instantPreferredWidth = viewfinderClipContainer.widthAnchor.constraint(equalTo: viewfinderArea.widthAnchor, multiplier: 0.84)
        instantPreferredWidth.priority = .defaultHigh
        let instantPreferredHeight = viewfinderClipContainer.heightAnchor.constraint(equalTo: viewfinderArea.heightAnchor, multiplier: 0.76)
        instantPreferredHeight.priority = .defaultHigh
        instantViewfinderConstraints = [
            viewfinderClipContainer.centerYAnchor.constraint(equalTo: viewfinderArea.centerYAnchor, constant: -16),
            viewfinderClipContainer.widthAnchor.constraint(lessThanOrEqualTo: viewfinderArea.widthAnchor, multiplier: 0.84),
            viewfinderClipContainer.heightAnchor.constraint(lessThanOrEqualTo: viewfinderArea.heightAnchor, multiplier: 0.76),
            instantPreferredWidth,
            instantPreferredHeight
        ]
        NSLayoutConstraint.activate(standardViewfinderConstraints + [
            viewfinderClipContainer.centerXAnchor.constraint(equalTo: viewfinderArea.centerXAnchor),
            mtkView.centerXAnchor.constraint(equalTo: viewfinderClipContainer.centerXAnchor),
            mtkView.centerYAnchor.constraint(equalTo: viewfinderClipContainer.centerYAnchor),
            mtkView.widthAnchor.constraint(equalTo: viewfinderArea.widthAnchor),
            mtkView.heightAnchor.constraint(equalTo: viewfinderArea.heightAnchor),
            dateLabel.trailingAnchor.constraint(equalTo: viewfinderClipContainer.trailingAnchor, constant: -14),
            dateLabel.bottomAnchor.constraint(equalTo: viewfinderClipContainer.bottomAnchor, constant: -48),
            adjustButton.topAnchor.constraint(equalTo: viewfinderClipContainer.topAnchor, constant: 8),
            adjustButton.trailingAnchor.constraint(equalTo: viewfinderClipContainer.trailingAnchor, constant: -8),
            adjustButton.widthAnchor.constraint(equalToConstant: 34),
            adjustButton.heightAnchor.constraint(equalToConstant: 34),
            gridButton.leadingAnchor.constraint(equalTo: viewfinderClipContainer.leadingAnchor, constant: 8),
            gridButton.bottomAnchor.constraint(equalTo: viewfinderClipContainer.bottomAnchor, constant: -8),
            gridButton.widthAnchor.constraint(equalToConstant: 30),
            gridButton.heightAnchor.constraint(equalToConstant: 30),
            brightlineControls.centerXAnchor.constraint(equalTo: viewfinderClipContainer.centerXAnchor),
            brightlineControls.bottomAnchor.constraint(equalTo: viewfinderClipContainer.bottomAnchor, constant: -8),
            quickSlider.leadingAnchor.constraint(equalTo: viewfinderClipContainer.leadingAnchor, constant: 48),
            quickSlider.trailingAnchor.constraint(equalTo: viewfinderClipContainer.trailingAnchor, constant: -48),
            quickSlider.bottomAnchor.constraint(equalTo: brightlineControls.topAnchor, constant: -6),
            flashOverlay.leadingAnchor.constraint(equalTo: viewfinderClipContainer.leadingAnchor),
            flashOverlay.trailingAnchor.constraint(equalTo: viewfinderClipContainer.trailingAnchor),
            flashOverlay.topAnchor.constraint(equalTo: viewfinderClipContainer.topAnchor),
            flashOverlay.bottomAnchor.constraint(equalTo: viewfinderClipContainer.bottomAnchor),
            zoomBadge.leadingAnchor.constraint(equalTo: viewfinderClipContainer.leadingAnchor, constant: 10),
            zoomBadge.topAnchor.constraint(equalTo: viewfinderClipContainer.topAnchor, constant: 10)
        ])
        focalCenterConstraint = focalLabel.centerXAnchor.constraint(equalTo: viewfinderClipContainer.centerXAnchor)
        focalTopConstraint = focalLabel.topAnchor.constraint(equalTo: viewfinderClipContainer.topAnchor, constant: 10)
        focalCenterConstraint?.isActive = true
        focalTopConstraint?.isActive = true
        mtkBoundsObservation = viewfinderClipContainer.layer.observe(\.bounds, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.layoutViewfinderOverlays() }
        }
    }

    private func configureFramingGestures() {
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(didDoubleTapViewfinder))
        doubleTap.numberOfTapsRequired = 2
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(didSingleTapViewfinder(_:)))
        singleTap.numberOfTapsRequired = 1
        singleTap.require(toFail: doubleTap)
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(didLongPressViewfinder(_:)))
        longPress.minimumPressDuration = 0.45
        [pinch, doubleTap, singleTap, longPress].forEach {
            $0.delegate = self
            viewfinderClipContainer.addGestureRecognizer($0)
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        !(touch.view is UIControl)
    }

    @objc private func didSingleTapViewfinder(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        triggerFocus(at: recognizer.location(in: viewfinderClipContainer), lock: false)
    }

    @objc private func didLongPressViewfinder(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        triggerFocus(at: recognizer.location(in: viewfinderClipContainer), lock: true)
    }

    private func triggerFocus(at location: CGPoint, lock: Bool) {
        let bounds = viewfinderClipContainer.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        let normalized = CGPoint(x: location.x / bounds.width, y: location.y / bounds.height)
        engine?.focusAndExpose(atNormalizedPoint: normalized, lock: lock)
        selectionFeedback.selectionChanged()
        showFocusReticle(at: location, locked: lock)
        if lock { showToast("AE/AF 锁定，轻点屏幕解锁") }
    }

    private func showFocusReticle(at point: CGPoint, locked: Bool) {
        focusFadeWorkItem?.cancel()
        let accent = locked ? UIColor(red: 0.91, green: 0.73, blue: 0.39, alpha: 1) : UIColor.white
        focusReticleView.center = point
        focusReticleView.layer.borderColor = accent.cgColor
        focusReticleView.transform = CGAffineTransform(scaleX: 1.35, y: 1.35)
        focusReticleView.alpha = 1
        UIView.animate(withDuration: 0.22, delay: 0, usingSpringWithDamping: 0.78, initialSpringVelocity: 0.4, options: .beginFromCurrentState) {
            self.focusReticleView.transform = .identity
        }
        let work = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.28) {
                self?.focusReticleView.alpha = locked ? 0.45 : 0
            }
        }
        focusFadeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (locked ? 1.6 : 1.1), execute: work)
    }

    private func startVolumeShutterMonitoring() {
        stopVolumeShutterMonitoring()
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            return
        }
        var initial = session.outputVolume
        if initial <= 0.02 {
            initial = 0.08
            restoreSystemVolume(to: initial)
        } else if initial >= 0.98 {
            initial = 0.92
            restoreSystemVolume(to: initial)
        }
        baselineVolume = initial
        volumeObservation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let self, let newVal = change.newValue else { return }
            DispatchQueue.main.async {
                guard self.volumeShutterEnabled, !self.isRestoringVolume, self.presentedViewController == nil else { return }
                if abs(newVal - self.baselineVolume) > 0.005 {
                    self.didTapShutter()
                    self.restoreSystemVolume(to: self.baselineVolume)
                }
            }
        }
    }

    private func stopVolumeShutterMonitoring() {
        volumeObservation?.invalidate()
        volumeObservation = nil
    }

    private func restoreSystemVolume(to target: Float) {
        guard let slider = hiddenVolumeView.subviews.compactMap({ $0 as? UISlider }).first else { return }
        isRestoringVolume = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            slider.value = target
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                self?.isRestoringVolume = false
            }
        }
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        guard let engine else { return }
        if recognizer.state == .began { pinchStartZoom = engine.currentZoomScale }
        if recognizer.state == .began || recognizer.state == .changed {
            let result = engine.setFraming(zoomScale: pinchStartZoom * Float(recognizer.scale), panOffset: .zero)
            updateBrightlineOverlay()
            showFramingBadge(result.zoomScale)
        } else if recognizer.state == .ended || recognizer.state == .cancelled || recognizer.state == .failed {
            scheduleFramingBadgeFade()
        }
    }

    @objc private func didDoubleTapViewfinder() {
        resetFramingWithFeedback()
    }

    @objc private func didTapGrid() {
        gridButton.isSelected.toggle()
        gridButton.tintColor = gridButton.isSelected ? .systemYellow : .white
        updateBrightlineOverlay()
    }

    @objc private func didTapFocal() {
        guard let engine else { return }
        let focalSteps: [Float] = [1, 35 / 26, 50 / 26, 75 / 26]
        let current = engine.currentZoomScale
        let next = focalSteps.first(where: { $0 > current + 0.04 }) ?? focalSteps[0]
        let result = engine.setFraming(zoomScale: next, panOffset: .zero)
        focalPill.setTitle("\(Int((26 * result.zoomScale).rounded()))", for: .normal)
        updateBrightlineOverlay()
    }

    @objc private func didTapTemperature() {
        showQuickAdjustment(\.temperature)
    }

    @objc private func didTapExposure() {
        showQuickAdjustment(\.exposureOffset)
    }

    private func showQuickAdjustment(_ key: WritableKeyPath<FilmAdjustments, Float>) {
        guard let engine else { return }
        if quickAdjustmentKey == key, !quickSlider.isHidden {
            quickSlider.isHidden = true
            quickAdjustmentKey = nil
            return
        }
        quickAdjustmentKey = key
        quickSlider.value = engine.adjustments(for: presets[selectedPresetIndex])[keyPath: key]
        quickSlider.isHidden = false
    }

    @objc private func didChangeQuickAdjustment(_ sender: UISlider) {
        guard let engine, let key = quickAdjustmentKey else { return }
        var values = engine.adjustments(for: presets[selectedPresetIndex])
        values[keyPath: key] = sender.value
        engine.updateAdjustments(values, for: presets[selectedPresetIndex])
        refreshAdjustmentPanel()
    }

    @objc private func didTapZoomBadge() {
        resetFramingWithFeedback()
    }

    private func resetFramingWithFeedback() {
        guard let engine else { return }
        selectionFeedback.selectionChanged()
        _ = engine.resetFraming()
        updateBrightlineOverlay()
        zoomBadgeWorkItem?.cancel()
        UIView.animate(withDuration: 0.18, animations: { self.zoomBadge.alpha = 0 }) { _ in self.zoomBadge.isHidden = true }
    }

    private func showFramingBadge(_ zoom: Float) {
        guard zoom > 1.001 else { return }
        zoomBadgeWorkItem?.cancel()
        zoomBadge.setTitle(String(format: "%.1f×", zoom), for: .normal)
        zoomBadge.isHidden = false
        UIView.animate(withDuration: 0.12) { self.zoomBadge.alpha = 1 }
    }

    private func scheduleFramingBadgeFade() {
        zoomBadgeWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.engine?.currentZoomScale ?? 1 > 1.001 else { return }
            UIView.animate(withDuration: 0.25, animations: { self.zoomBadge.alpha = 0 }) { _ in self.zoomBadge.isHidden = true }
        }
        zoomBadgeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private func configureLevelOverlay() {
        levelOverlay.translatesAutoresizingMaskIntoConstraints = false
        levelOverlay.isUserInteractionEnabled = false
        levelOverlay.isHidden = !levelEnabled
        levelOverlay.backgroundColor = .clear
        viewfinderClipContainer.addSubview(levelOverlay)
        for lineView in [levelLeftTickView, levelRightTickView, levelBarView] {
            lineView.translatesAutoresizingMaskIntoConstraints = false
            lineView.isUserInteractionEnabled = false
            lineView.layer.cornerRadius = 0.75
            lineView.backgroundColor = lineView === levelBarView
                ? UIColor.white.withAlphaComponent(0.78)
                : UIColor.white.withAlphaComponent(0.45)
            levelOverlay.addSubview(lineView)
        }
        NSLayoutConstraint.activate([
            levelOverlay.centerXAnchor.constraint(equalTo: viewfinderClipContainer.centerXAnchor),
            levelOverlay.centerYAnchor.constraint(equalTo: viewfinderClipContainer.centerYAnchor),
            levelOverlay.widthAnchor.constraint(equalToConstant: 104),
            levelOverlay.heightAnchor.constraint(equalToConstant: 104),
            levelBarView.centerXAnchor.constraint(equalTo: levelOverlay.centerXAnchor),
            levelBarView.centerYAnchor.constraint(equalTo: levelOverlay.centerYAnchor),
            levelBarView.widthAnchor.constraint(equalToConstant: 48),
            levelBarView.heightAnchor.constraint(equalToConstant: 1.5),
            levelLeftTickView.centerYAnchor.constraint(equalTo: levelOverlay.centerYAnchor),
            levelLeftTickView.trailingAnchor.constraint(equalTo: levelOverlay.centerXAnchor, constant: -28),
            levelLeftTickView.widthAnchor.constraint(equalToConstant: 16),
            levelLeftTickView.heightAnchor.constraint(equalToConstant: 1.5),
            levelRightTickView.centerYAnchor.constraint(equalTo: levelOverlay.centerYAnchor),
            levelRightTickView.leadingAnchor.constraint(equalTo: levelOverlay.centerXAnchor, constant: 28),
            levelRightTickView.widthAnchor.constraint(equalToConstant: 16),
            levelRightTickView.heightAnchor.constraint(equalToConstant: 1.5)
        ])
    }

    private func startLevelUpdates() {
        guard levelEnabled, viewIfLoaded?.window != nil, motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
        motionManager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let gravity = motion.gravity
            guard hypot(gravity.x, gravity.y) > 0.12 else { return }
            let raw = atan2(gravity.x, -gravity.y)
            let uiLandscape = self.currentInterfaceOrientation.isLandscape
            var targetBase = self.levelBaseAngle
            if uiLandscape {
                targetBase = 0
            } else {
                let ax = abs(gravity.x)
                let ay = abs(gravity.y)
                if abs(targetBase) < 0.1 {
                    if ax > ay * 1.18 { targetBase = gravity.x < 0 ? .pi / 2 : -.pi / 2 }
                } else {
                    if ay > ax * 1.18 {
                        targetBase = 0
                    } else if ax > ay * 1.18 {
                        targetBase = gravity.x < 0 ? .pi / 2 : -.pi / 2
                    }
                }
            }
            if abs(targetBase - self.levelBaseAngle) > 0.01 {
                self.levelBaseAngle = targetBase
                self.smoothedRoll = 0
                UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
                    self.levelOverlay.transform = CGAffineTransform(rotationAngle: CGFloat(targetBase))
                }
            }
            let reference = uiLandscape ? (raw / (.pi / 2)).rounded() * (.pi / 2) : -self.levelBaseAngle
            var angle = raw - reference
            while angle > .pi { angle -= 2 * .pi }
            while angle < -.pi { angle += 2 * .pi }
            if angle > .pi / 2 { angle -= .pi }
            if angle < -.pi / 2 { angle += .pi }
            self.smoothedRoll = self.smoothedRoll * 0.55 + angle * 0.45
            let degrees = self.smoothedRoll * 180 / .pi
            let level = abs(degrees) <= 1.5
            let displayAngle = level ? 0 : -self.smoothedRoll
            self.levelBarView.transform = CGAffineTransform(rotationAngle: CGFloat(displayAngle))
            let gold = UIColor(red: 0.91, green: 0.73, blue: 0.39, alpha: 1)
            self.levelBarView.backgroundColor = level ? gold : UIColor.white.withAlphaComponent(0.78)
            self.levelLeftTickView.backgroundColor = level ? gold : UIColor.white.withAlphaComponent(0.45)
            self.levelRightTickView.backgroundColor = level ? gold : UIColor.white.withAlphaComponent(0.45)
            if level && !self.levelIsActive { self.selectionFeedback.selectionChanged() }
            self.levelIsActive = level
        }
    }

    private func stopLevelUpdates() {
        motionManager.stopDeviceMotionUpdates()
        levelIsActive = false
    }

    private func configureToast() {
        toastLabel.translatesAutoresizingMaskIntoConstraints = false
        toastLabel.alpha = 0
        toastLabel.textAlignment = .center
        toastLabel.numberOfLines = 2
        toastLabel.font = .systemFont(ofSize: 12)
        toastLabel.textColor = .white
        toastLabel.backgroundColor = UIColor(white: 0.16, alpha: 0.94)
        toastLabel.layer.cornerRadius = 14
        toastLabel.clipsToBounds = true
        view.addSubview(toastLabel)
        NSLayoutConstraint.activate([
            toastLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toastLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 58),
            toastLabel.widthAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.widthAnchor, constant: -32),
            toastLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
    }

    private func showToast(_ message: String) {
        toastWorkItem?.cancel()
        toastLabel.text = "  \(message)  "
        view.bringSubviewToFront(toastLabel)
        UIView.animate(withDuration: 0.18) { self.toastLabel.alpha = 1 }
        let work = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.22) { self?.toastLabel.alpha = 0 }
        }
        toastWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6, execute: work)
    }

    @objc private func didTapCamera() {
        guard !isCapturing else { return }
        let picker = CameraPickerViewController(presets: presets, selectedIndex: selectedPresetIndex) { [weak self] index in
            self?.selectPreset(at: index, userInitiated: true)
        }
        present(picker, animated: false)
    }

    private func selectPreset(at index: Int, userInitiated: Bool = true) {
        guard presets.indices.contains(index) else { return }
        selectedPresetIndex = index
        let preset = presets[index]
        UserDefaults.standard.set(preset.id, forKey: "lastPresetID")
        var configuration = UIButton.Configuration.plain()
        configuration.image = CameraGlyphRenderer.image(for: preset.id, size: CGSize(width: 56, height: 38))
        configuration.imagePlacement = .top
        configuration.imagePadding = 6
        configuration.contentInsets = .zero
        configuration.baseForegroundColor = .white
        configuration.title = "\(preset.name) ⌄"
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 10)
            return outgoing
        }
        cameraButton.configuration = configuration
        cameraButton.accessibilityLabel = "选择相机，当前\(preset.name)"
        let shouldMatchRatio = userInitiated && autoPresetRatioEnabled
        engine?.apply(preset: preset, respectPresetAspectRatio: shouldMatchRatio)
        applyInstantFrameStyle(enabled: preset.hasInstantFrame, animated: view.window != nil)
        refreshAdjustmentPanel()
        refreshDate()
    }

    private func applyInstantFrameStyle(enabled: Bool, animated: Bool) {
        NSLayoutConstraint.deactivate(enabled ? standardViewfinderConstraints : instantViewfinderConstraints)
        NSLayoutConstraint.activate(enabled ? instantViewfinderConstraints : standardViewfinderConstraints)
        viewfinderClipContainer.layer.cornerRadius = enabled ? 2 : 16
        viewfinderClipContainer.layer.borderColor = enabled
            ? UIColor.black.withAlphaComponent(0.12).cgColor
            : UIColor.white.withAlphaComponent(0.28).cgColor
        if animated {
            UIView.animate(
                withDuration: 0.26,
                delay: 0,
                usingSpringWithDamping: 0.90,
                initialSpringVelocity: 0.25,
                options: [.beginFromCurrentState, .curveEaseOut]
            ) {
                self.view.layoutIfNeeded()
                self.layoutViewfinderOverlays()
            }
        } else {
            view.layoutIfNeeded()
            layoutViewfinderOverlays()
        }
    }

    @objc private func didTapDate() {
        selectionFeedback.selectionChanged()
        wantsDate.toggle()
        UserDefaults.standard.set(wantsDate, forKey: "wantsDate")
        refreshDate()
    }

    private func dateStamp(_ date: Date) -> String {
        PhotoFinishComposer.dateStampText(date)
    }

    private func refreshDate() {
        let formatted = dateStamp(Date())
        let isInstant = presets[selectedPresetIndex].hasInstantFrame
        dateLabel.text = formatted
        dateLabel.isHidden = !dateEnabled || isInstant
        instantDateLabel.text = formatted
        instantDateLabel.isHidden = !dateEnabled || !isInstant
        dateButton.isEnabled = presets[selectedPresetIndex].supportsDateStamp
        dateButton.tintColor = dateEnabled ? .systemYellow : .lightGray
        dateButton.accessibilityValue = dateEnabled ? "开启" : "关闭"
    }

    @objc private func didTapFlip() {
        guard !isCapturing else { return }
        flipButton.isEnabled = false
        engine?.flipCamera { [weak self] success in
            self?.flipButton.isEnabled = true
            self?.selectionFeedback.selectionChanged()
            if !success { self?.showToast("前后镜头切换暂不可用") }
        }
        if engine == nil { flipButton.isEnabled = true }
    }

    @objc private func didTapFlash() {
        selectionFeedback.selectionChanged()
        flashMode = flashMode == .auto ? .on : flashMode == .on ? .off : .auto
        UserDefaults.standard.set(flashMode.rawValue, forKey: "flashMode")
        refreshFlash()
    }

    private func refreshFlash() {
        let label = flashMode == .auto ? "自动" : flashMode == .on ? "开启" : "关闭"
        flashButton.setTitle(" \(label)", for: .normal)
        flashButton.accessibilityLabel = "闪光灯\(label)，切换闪光灯模式"
    }

    private func openDarkroom(initialImage: UIImage? = nil) {
        guard let engine else { return }
        let darkroom = DarkroomViewController(
            engine: engine,
            presets: presets,
            selectedIndex: selectedPresetIndex,
            dateEnabled: wantsDate,
            initialImage: initialImage
        )
        present(darkroom, animated: true)
    }

    @objc private func didTapGallery() {
        guard !isCapturing else { return }
        guard let image = recentImage else {
            openDarkroom()
            return
        }
        let preview = UIViewController()
        preview.view.backgroundColor = .black
        preview.modalPresentationStyle = .fullScreen
        let photo = UIImageView(image: image)
        photo.contentMode = .scaleAspectFit
        photo.translatesAutoresizingMaskIntoConstraints = false
        preview.view.addSubview(photo)

        let importBtn = UIButton(type: .system)
        importBtn.setTitle("导入修图", for: .normal)
        importBtn.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        importBtn.setTitleColor(.white, for: .normal)
        importBtn.backgroundColor = UIColor(white: 0.16, alpha: 1)
        importBtn.layer.cornerRadius = 15
        importBtn.contentEdgeInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        importBtn.translatesAutoresizingMaskIntoConstraints = false
        importBtn.addAction(UIAction { [weak self, weak preview] _ in
            preview?.dismiss(animated: true) {
                self?.openDarkroom()
            }
        }, for: .touchUpInside)
        preview.view.addSubview(importBtn)

        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.tintColor = .white
        close.accessibilityLabel = "关闭照片预览"
        close.translatesAutoresizingMaskIntoConstraints = false
        close.addAction(UIAction { [weak preview] _ in preview?.dismiss(animated: true) }, for: .touchUpInside)
        preview.view.addSubview(close)
        NSLayoutConstraint.activate([
            photo.leadingAnchor.constraint(equalTo: preview.view.safeAreaLayoutGuide.leadingAnchor),
            photo.trailingAnchor.constraint(equalTo: preview.view.safeAreaLayoutGuide.trailingAnchor),
            photo.topAnchor.constraint(equalTo: preview.view.safeAreaLayoutGuide.topAnchor, constant: 48),
            photo.bottomAnchor.constraint(equalTo: preview.view.safeAreaLayoutGuide.bottomAnchor),
            importBtn.leadingAnchor.constraint(equalTo: preview.view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            importBtn.centerYAnchor.constraint(equalTo: close.centerYAnchor),
            close.topAnchor.constraint(equalTo: preview.view.safeAreaLayoutGuide.topAnchor),
            close.trailingAnchor.constraint(equalTo: preview.view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            close.widthAnchor.constraint(equalToConstant: 44), close.heightAnchor.constraint(equalToConstant: 44)
        ])
        present(preview, animated: true)
    }

    @objc private func didTapRatio() {
        guard let index = captureRatios.firstIndex(of: selectedAspectRatio) else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        engine?.setAspectRatio(captureRatios[(index + 1) % captureRatios.count])
    }

    @objc private func didTapRotate() {
        guard selectedAspectRatio != .oneByOne else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        frameOrientation = frameOrientation == .portrait ? .landscape : .portrait
        UserDefaults.standard.set(frameOrientation.rawValue, forKey: "lastFrameOrientation")
        engine?.setFrameOrientation(frameOrientation)
        updateViewfinderRatio(selectedAspectRatio, animated: true)
    }

    private func updateViewfinderRatio(_ ratio: CameraPreset.AspectRatio, animated: Bool) {
        let landscapeFrame = frameOrientation == .landscape
        guard selectedAspectRatio != ratio || viewfinderAspectConstraint == nil || viewfinderAspectIsLandscape != landscapeFrame else { return }
        if animated { view.layoutIfNeeded() }
        selectedAspectRatio = ratio
        UserDefaults.standard.set(ratio.rawValue, forKey: "lastAspectRatio")
        let label = landscapeFrame ? ratio.rawValue : ratio.rawValue.split(separator: ":").reversed().joined(separator: ":")
        ratioButton.setTitle(label, for: .normal)
        ratioButton.accessibilityLabel = "画幅比例 \(label)"
        rotateButton.isEnabled = engine != nil && ratio != .oneByOne
        rotateButton.alpha = rotateButton.isEnabled ? 1 : 0.3
        viewfinderAspectConstraint?.isActive = false
        viewfinderAspectIsLandscape = landscapeFrame
        let constraint = viewfinderClipContainer.widthAnchor.constraint(
            equalTo: viewfinderClipContainer.heightAnchor,
            multiplier: CGFloat(landscapeFrame ? ratio.widthToHeight : ratio.portraitWidthToHeight)
        )
        viewfinderAspectConstraint = constraint
        constraint.isActive = true
        if animated {
            UIView.animate(
                withDuration: 0.28,
                delay: 0,
                usingSpringWithDamping: 0.90,
                initialSpringVelocity: 0.2,
                options: [.beginFromCurrentState, .curveEaseOut]
            ) {
                self.view.layoutIfNeeded()
                self.layoutViewfinderOverlays()
            }
        } else {
            view.layoutIfNeeded()
            layoutViewfinderOverlays()
        }
    }

    private func configureAdjustmentPanel() {
        adjustmentPanel.translatesAutoresizingMaskIntoConstraints = false
        adjustmentPanel.axis = .vertical
        adjustmentPanel.isHidden = true
        dockContent.addSubview(adjustmentPanel)
        adjustmentPanelLeadingConstraint = adjustmentPanel.leadingAnchor.constraint(equalTo: dockContent.leadingAnchor, constant: 12)
        adjustmentPanelTrailingConstraint = adjustmentPanel.trailingAnchor.constraint(equalTo: dockContent.trailingAnchor, constant: -12)
        adjustmentPanelHeightConstraint = adjustmentPanel.heightAnchor.constraint(equalToConstant: 222)
        NSLayoutConstraint.activate([
            adjustmentPanelLeadingConstraint!,
            adjustmentPanelTrailingConstraint!,
            adjustmentPanel.topAnchor.constraint(equalTo: dockContent.topAnchor),
            adjustmentPanelHeightConstraint!
        ])
        panelSegment.selectedSegmentIndex = 0
        panelSegment.selectedSegmentTintColor = UIColor(white: 0.22, alpha: 1)
        panelSegment.setTitleTextAttributes([.foregroundColor: UIColor.lightGray, .font: UIFont.systemFont(ofSize: 10)], for: .normal)
        panelSegment.setTitleTextAttributes([.foregroundColor: UIColor.systemYellow, .font: UIFont.systemFont(ofSize: 10, weight: .semibold)], for: .selected)
        panelSegment.addTarget(self, action: #selector(didChangePanelTab(_:)), for: .valueChanged)
        panelSegment.heightAnchor.constraint(equalToConstant: 28).isActive = true
        adjustmentPanel.addArrangedSubview(panelSegment)

        let header = UIStackView(arrangedSubviews: [adjustmentHeading, resetButton])
        header.axis = .horizontal
        header.alignment = .center
        adjustmentHeading.font = .systemFont(ofSize: 11, weight: .medium)
        adjustmentHeading.textColor = .lightGray
        resetButton.setTitle("重置", for: .normal)
        resetButton.accessibilityLabel = "重置调节参数"
        resetButton.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
        resetButton.tintColor = .systemYellow
        resetButton.addTarget(self, action: #selector(didTapResetAdjustments), for: .touchUpInside)
        resetButton.widthAnchor.constraint(equalToConstant: 48).isActive = true
        adjustmentHeaderHeightConstraint = header.heightAnchor.constraint(equalToConstant: 28)
        adjustmentHeaderHeightConstraint?.isActive = true
        adjustmentPanel.addArrangedSubview(header)

        for index in adjustmentNames.indices {
            let label = UILabel()
            label.text = adjustmentNames[index]
            label.font = .systemFont(ofSize: 11)
            label.textColor = .white
            label.widthAnchor.constraint(equalToConstant: 34).isActive = true
            let slider = UISlider()
            slider.tag = index
            slider.minimumValue = adjustmentMinimums[index]
            slider.maximumValue = adjustmentMaximums[index]
            slider.isContinuous = true
            slider.minimumTrackTintColor = .systemYellow
            slider.accessibilityLabel = adjustmentNames[index]
            slider.addTarget(self, action: #selector(didChangeAdjustment(_:)), for: .valueChanged)
            let value = UILabel()
            value.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
            value.textColor = .white
            value.textAlignment = .right
            value.widthAnchor.constraint(equalToConstant: 38).isActive = true
            let row = UIStackView(arrangedSubviews: [label, slider, value])
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 6
            let rowHeightConstraint = row.heightAnchor.constraint(equalToConstant: 30)
            rowHeightConstraint.isActive = true
            adjustmentRowHeightConstraints.append(rowHeightConstraint)
            adjustmentPanel.addArrangedSubview(row)
            adjustmentSliders.append(slider)
            adjustmentValues.append(value)
        }

        cameraSettingsScroll.translatesAutoresizingMaskIntoConstraints = false
        cameraSettingsScroll.showsVerticalScrollIndicator = false
        cameraSettingsScroll.isHidden = true
        adjustmentPanel.addArrangedSubview(cameraSettingsScroll)

        cameraSettingsStack.translatesAutoresizingMaskIntoConstraints = false
        cameraSettingsStack.axis = .vertical
        cameraSettingsStack.spacing = 2
        cameraSettingsScroll.addSubview(cameraSettingsStack)
        NSLayoutConstraint.activate([
            cameraSettingsStack.topAnchor.constraint(equalTo: cameraSettingsScroll.contentLayoutGuide.topAnchor),
            cameraSettingsStack.bottomAnchor.constraint(equalTo: cameraSettingsScroll.contentLayoutGuide.bottomAnchor),
            cameraSettingsStack.leadingAnchor.constraint(equalTo: cameraSettingsScroll.contentLayoutGuide.leadingAnchor),
            cameraSettingsStack.trailingAnchor.constraint(equalTo: cameraSettingsScroll.contentLayoutGuide.trailingAnchor),
            cameraSettingsStack.widthAnchor.constraint(equalTo: cameraSettingsScroll.frameLayoutGuide.widthAnchor)
        ])
        addCameraSettingRow(title: "前置镜像", hint: "自拍画面与成片保持镜像", key: "frontMirrorEnabled", initial: frontMirrorEnabled)
        addCameraSettingRow(title: "水平仪", hint: "取景器中央显示水平参考线", key: "levelEnabled", initial: levelEnabled)
        addCameraSettingRow(title: "位置信息", hint: "拍照保存时记录拍摄地点", key: "locationEnabled", initial: locationEnabled)
        addCameraSettingRow(title: "音量键快门", hint: "按手机音量键单手触发快门", key: "volumeShutterEnabled", initial: volumeShutterEnabled)
        addCameraSettingRow(title: "跟随相机画幅", hint: "切换相机时自动匹配推荐画幅", key: "autoPresetRatioEnabled", initial: autoPresetRatioEnabled)
    }

    private func addCameraSettingRow(title: String, hint: String, key: String, initial: Bool) {
        let label = UILabel(); label.text = "\(title)\n\(hint)"; label.numberOfLines = 2
        label.font = .systemFont(ofSize: 11); label.textColor = .white
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let toggle = UISwitch(); toggle.isOn = initial; toggle.onTintColor = UIColor(red: 0.91, green: 0.73, blue: 0.39, alpha: 1)
        toggle.tag = cameraSettingSwitches.count; toggle.addTarget(self, action: #selector(didToggleCameraSetting(_:)), for: .valueChanged)
        cameraSettingSwitches.append(toggle)
        let row = UIStackView(arrangedSubviews: [label, toggle]); row.axis = .horizontal; row.alignment = .center; row.spacing = 10
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        cameraSettingsStack.addArrangedSubview(row)
    }

    @objc private func didChangePanelTab(_ sender: UISegmentedControl) {
        cameraSettingsVisible = sender.selectedSegmentIndex == 1
        resetButton.isHidden = cameraSettingsVisible
        adjustmentHeading.isHidden = cameraSettingsVisible
        adjustmentSliders.forEach { $0.superview?.isHidden = cameraSettingsVisible }
        adjustmentValues.forEach { $0.isHidden = cameraSettingsVisible }
        cameraSettingsScroll.isHidden = !cameraSettingsVisible
        let panelHeight: CGFloat = cameraSettingsVisible ? 194 : (isLandscapeLayout ? 194 : 222)
        adjustmentPanelHeightConstraint?.constant = panelHeight
        if adjustButton.isSelected { dockHeightConstraint?.constant = panelHeight }
        view.layoutIfNeeded()
        layoutViewfinderOverlays()
    }

    @objc private func didToggleCameraSetting(_ sender: UISwitch) {
        switch sender.tag {
        case 0:
            frontMirrorEnabled = sender.isOn
            UserDefaults.standard.set(frontMirrorEnabled, forKey: "frontMirrorEnabled")
            engine?.setFrontMirrorEnabled(frontMirrorEnabled)
        case 1:
            levelEnabled = sender.isOn
            UserDefaults.standard.set(levelEnabled, forKey: "levelEnabled")
            levelOverlay.isHidden = !levelEnabled
            if levelEnabled && viewIfLoaded?.window != nil { startLevelUpdates() } else { stopLevelUpdates() }
        case 2:
            locationEnabled = sender.isOn
            UserDefaults.standard.set(locationEnabled, forKey: "locationEnabled")
            if locationEnabled { updateLocationAuthorization() } else { locationManager.stopUpdatingLocation() }
        case 3:
            volumeShutterEnabled = sender.isOn
            UserDefaults.standard.set(volumeShutterEnabled, forKey: "volumeShutterEnabled")
            if volumeShutterEnabled && viewIfLoaded?.window != nil { startVolumeShutterMonitoring() } else { stopVolumeShutterMonitoring() }
        default:
            autoPresetRatioEnabled = sender.isOn
            UserDefaults.standard.set(autoPresetRatioEnabled, forKey: "autoPresetRatioEnabled")
        }
    }

    @objc private func didTapAdjust() {
        view.layoutIfNeeded()
        selectionFeedback.selectionChanged()
        adjustButton.isSelected.toggle()
        adjustButton.tintColor = adjustButton.isSelected ? UIColor(red: 0.91, green: 0.73, blue: 0.39, alpha: 1) : UIColor.white.withAlphaComponent(0.75)
        adjustButton.accessibilityValue = adjustButton.isSelected ? "已展开" : "已收起"
        refreshAdjustmentPanel()
        applyOrientationLayout(animated: false)
        adjustmentPanel.alpha = adjustButton.isSelected ? 0 : 1
        UIView.animate(withDuration: 0.22) {
            self.adjustmentPanel.alpha = 1
            self.view.layoutIfNeeded()
            self.layoutViewfinderOverlays()
        }
    }

    private func refreshAdjustmentPanel() {
        let preset = presets[selectedPresetIndex]
        let adjustments = engine?.adjustments(for: preset) ?? FilmAdjustments(preset: preset)
        adjustmentHeading.text = "\(preset.name) · 调节"
        resetButton.accessibilityLabel = "重置\(preset.name)的调节参数"
        for index in adjustmentSliders.indices {
            let value = adjustments[keyPath: adjustmentKeys[index]]
            adjustmentSliders[index].value = value
            let text = index == 0 || index == 4 ? String(format: "%+.2f", value)
                : String(format: "%.0f%%", value / adjustmentMaximums[index] * 100)
            adjustmentValues[index].text = text
            adjustmentSliders[index].accessibilityValue = text
        }
        let expText = abs(adjustments.exposureOffset) < 0.05 ? " 0" : String(format: " %+.1f", adjustments.exposureOffset)
        exposurePill.setTitle(expText, for: .normal)
        temperaturePill.tintColor = abs(adjustments.temperature) > 0.05 ? .systemYellow : .white
        exposurePill.tintColor = abs(adjustments.exposureOffset) > 0.05 ? .systemYellow : .white
    }

    @objc private func didChangeAdjustment(_ sender: UISlider) {
        let preset = presets[selectedPresetIndex]
        guard let engine else { return }
        var adjustments = engine.adjustments(for: preset)
        adjustments[keyPath: adjustmentKeys[sender.tag]] = sender.value
        engine.updateAdjustments(adjustments, for: preset)
        refreshAdjustmentPanel()
    }

    @objc private func didTapResetAdjustments() {
        engine?.resetAdjustments(for: presets[selectedPresetIndex])
        refreshAdjustmentPanel()
    }

    private func updateLocationAuthorization() {
        guard locationEnabled else { locationManager.stopUpdatingLocation(); return }
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            locationManager.startUpdatingLocation()
        case .denied, .restricted:
            locationEnabled = false
            UserDefaults.standard.set(false, forKey: "locationEnabled")
            if cameraSettingSwitches.indices.contains(2) {
                cameraSettingSwitches[2].setOn(false, animated: true)
            }
            showToast("请在系统设置中允许定位权限")
        @unknown default:
            break
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if locationEnabled { updateLocationAuthorization() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        latestLocation = locations.last
    }

    @objc private func didTapShutter() {
        guard let engine, !isCapturing else { return }
        isCapturing = true
        shutterButton.isEnabled = false
        for control in [ratioButton, rotateButton, flashButton, flipButton, cameraButton] { control.isEnabled = false }
        let stamp = dateEnabled ? dateStamp(Date()) : nil
        let capturedPreset = presets[selectedPresetIndex]
        shutterFeedback.impactOccurred()
        animateShutterFlash()
        engine.capturePhoto(flashMode: flashMode) { [weak self] image in
            guard let self else { return }
            self.isCapturing = false
            self.shutterButton.isEnabled = true
            for control in [self.ratioButton, self.flashButton, self.flipButton, self.cameraButton] { control.isEnabled = true }
            self.rotateButton.isEnabled = self.selectedAspectRatio != .oneByOne
            guard let image else { self.showToast("拍摄失败，请重试"); return }
            let result = PhotoFinishComposer.finish(image: image, preset: capturedPreset, dateText: stamp)
            self.recentImage = result
            self.photoCount += 1
            self.thumbnailButton.setImage(result.withRenderingMode(.alwaysOriginal), for: .normal)
            self.thumbnailButton.accessibilityLabel = "打开最近拍摄的照片，第\(self.photoCount)张"
            self.countLabel.text = "\(self.photoCount)"
            self.countLabel.isHidden = false
            self.saveImageToLibrary(result)
            self.shutterFeedback.prepare()
        }
    }

    private func saveImageToLibrary(_ image: UIImage) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { self?.showToast("保存失败，请检查相册权限") }
                return
            }
            PHPhotoLibrary.shared().performChanges({ [weak self] in
                let request = PHAssetChangeRequest.creationRequestForAsset(from: image)
                if self?.locationEnabled == true, let location = self?.latestLocation {
                    request.location = location
                }
            }, completionHandler: { [weak self] success, _ in
                DispatchQueue.main.async {
                    if success {
                        let withLocation = self?.locationEnabled == true && self?.latestLocation != nil
                        self?.showToast(withLocation ? "已保存到相册（含位置）" : "已保存到相册")
                        return
                    }
                    self?.showToast(success ? "已保存到相册" : "保存失败，请检查相册权限")
                }
            })
        }
    }

    private func animateShutterFlash() {
        flashOverlay.layer.removeAllAnimations()
        flashOverlay.alpha = 0
        UIView.animate(withDuration: 0.05, animations: {
            self.flashOverlay.alpha = 0.85
        }) { _ in
            UIView.animate(withDuration: 0.18) {
                self.flashOverlay.alpha = 0
            }
        }
    }
}
