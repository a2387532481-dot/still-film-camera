import AVFoundation
import MetalKit
import Photos
import UIKit

/// Minimal camera: three top actions, framing tools, and a three-slot shutter row.
final class CameraViewController: UIViewController, UIGestureRecognizerDelegate {
    private let mtkView = MTKView()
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
    private let adjustButton = UIButton(type: .system)
    private let cameraButton = UIButton(type: .system)
    private let thumbnailButton = UIButton(type: .custom)
    private let shutterButton = UIButton(type: .system)
    private let countLabel = UILabel()
    private let dateLabel = UILabel()
    private let reticles = CAShapeLayer()
    private let flashOverlay = UIView()
    private let toastLabel = UILabel()
    private let zoomBadge = UIButton(type: .system)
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
    private let adjustmentNames = ["曝光", "强度", "颗粒", "暗角"]
    private let adjustmentKeys: [WritableKeyPath<FilmAdjustments, Float>] = [
        \.exposureOffset, \.lutIntensity, \.grainIntensity, \.vignetteStrength
    ]
    private let adjustmentMaximums: [Float] = [1, 1, 0.15, 1]
    private let captureRatios: [CameraPreset.AspectRatio] = [.fourByThree, .sixteenByNine, .oneByOne]
    private var selectedAspectRatio: CameraPreset.AspectRatio = .fourByThree
    private var frameOrientation: FrameOrientation = .portrait
    private var dateEnabled: Bool { wantsDate && presets[selectedPresetIndex].supportsDateStamp }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.098, green: 0.11, blue: 0.098, alpha: 1)
        for area in [topBar, viewfinderArea, dockContent, shutterRow] {
            area.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(area)
        }
        configureTopBar()
        configureToolStrip()
        configureAdjustmentPanel()
        configureShutterRow()
        configureViewfinder()
        configureToast()
        configureLayout()
        engine = FilmCameraEngine(mtkView: mtkView)
        engine?.onAspectRatioChange = { [weak self] ratio in
            guard let self else { return }
            self.updateViewfinderRatio(ratio, animated: self.view.window != nil)
        }
        isLandscapeLayout = view.bounds.width > view.bounds.height
        applyOrientationLayout(animated: false)
        engine?.setInterfaceOrientation(currentInterfaceOrientation)
        engine?.setAspectRatio(selectedAspectRatio)
        selectPreset(at: 0)
        updateViewfinderRatio(selectedAspectRatio, animated: false)
        shutterButton.isEnabled = engine != nil
        selectionFeedback.prepare()
        shutterFeedback.prepare()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshDate()
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            guard granted else { return }
            DispatchQueue.main.async {
                guard let self, self.viewIfLoaded?.window != nil else { return }
                self.engine?.startSession()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        engine?.stopSession()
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
        let rect = mtkView.bounds.insetBy(dx: 10, dy: 10)
        let path = UIBezierPath()
        for (x, y, dx, dy) in [(rect.minX, rect.minY, CGFloat(1), CGFloat(1)),
                              (rect.maxX, rect.minY, -1, 1),
                              (rect.minX, rect.maxY, 1, -1),
                              (rect.maxX, rect.maxY, -1, -1)] {
            path.move(to: CGPoint(x: x + 13 * dx, y: y))
            path.addLine(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x, y: y + 13 * dy))
        }
        reticles.frame = mtkView.bounds
        reticles.path = path.cgPath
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
            viewfinderArea.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 12),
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
            topBar.heightAnchor.constraint(equalToConstant: 54),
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
        let panelHeight: CGFloat = isLandscapeLayout ? 136 : 148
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
        toolStrip.backgroundColor = UIColor(white: 0.14, alpha: 1)
        toolStrip.layer.cornerRadius = 24
        dockContent.addSubview(toolStrip)
        for (button, action) in [(ratioButton, #selector(didTapRatio)), (rotateButton, #selector(didTapRotate)), (flashButton, #selector(didTapFlash))] {
            button.titleLabel?.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
            button.setTitleColor(.white, for: .normal)
            button.setTitleColor(.darkGray, for: .disabled)
            button.addTarget(self, action: action, for: .touchUpInside)
            toolStrip.addArrangedSubview(button)
        }
        rotateButton.setTitle("90°", for: .normal)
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
        mtkView.translatesAutoresizingMaskIntoConstraints = false
        mtkView.clipsToBounds = true
        mtkView.layer.cornerRadius = 4
        viewfinderArea.addSubview(mtkView)
        let preferredWidth = mtkView.widthAnchor.constraint(equalTo: viewfinderArea.widthAnchor)
        preferredWidth.priority = .defaultHigh
        reticles.strokeColor = UIColor.white.withAlphaComponent(0.65).cgColor
        reticles.fillColor = UIColor.clear.cgColor
        reticles.lineWidth = 1
        mtkView.layer.addSublayer(reticles)
        dateLabel.translatesAutoresizingMaskIntoConstraints = false
        dateLabel.textColor = .systemOrange
        dateLabel.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        mtkView.addSubview(dateLabel)
        flashOverlay.translatesAutoresizingMaskIntoConstraints = false
        flashOverlay.backgroundColor = .white
        flashOverlay.alpha = 0
        flashOverlay.isUserInteractionEnabled = false
        mtkView.addSubview(flashOverlay)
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
        mtkView.addSubview(zoomBadge)
        NSLayoutConstraint.activate([
            mtkView.centerXAnchor.constraint(equalTo: viewfinderArea.centerXAnchor),
            mtkView.centerYAnchor.constraint(equalTo: viewfinderArea.centerYAnchor),
            mtkView.widthAnchor.constraint(lessThanOrEqualTo: viewfinderArea.widthAnchor),
            mtkView.heightAnchor.constraint(lessThanOrEqualTo: viewfinderArea.heightAnchor), preferredWidth,
            dateLabel.trailingAnchor.constraint(equalTo: mtkView.trailingAnchor, constant: -14),
            dateLabel.bottomAnchor.constraint(equalTo: mtkView.bottomAnchor, constant: -14),
            flashOverlay.leadingAnchor.constraint(equalTo: mtkView.leadingAnchor),
            flashOverlay.trailingAnchor.constraint(equalTo: mtkView.trailingAnchor),
            flashOverlay.topAnchor.constraint(equalTo: mtkView.topAnchor),
            flashOverlay.bottomAnchor.constraint(equalTo: mtkView.bottomAnchor)
            ,zoomBadge.centerXAnchor.constraint(equalTo: mtkView.centerXAnchor)
            ,zoomBadge.topAnchor.constraint(equalTo: mtkView.topAnchor, constant: 12)
        ])
    }

    private func configureFramingGestures() {
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.minimumNumberOfTouches = 1
        pan.maximumNumberOfTouches = 2
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(didDoubleTapViewfinder))
        doubleTap.numberOfTapsRequired = 2
        [pinch, pan, doubleTap].forEach {
            $0.delegate = self
            mtkView.addGestureRecognizer($0)
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        (gestureRecognizer is UIPinchGestureRecognizer && otherGestureRecognizer is UIPanGestureRecognizer)
            || (gestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer is UIPinchGestureRecognizer)
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        guard let engine else { return }
        if recognizer.state == .began { pinchStartZoom = engine.currentZoomScale }
        if recognizer.state == .began || recognizer.state == .changed {
            let result = engine.updateFraming(zoomScale: pinchStartZoom * Float(recognizer.scale), panDeltaInView: .zero)
            showFramingBadge(result.zoomScale)
        } else if recognizer.state == .ended || recognizer.state == .cancelled || recognizer.state == .failed {
            scheduleFramingBadgeFade()
        }
    }

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        guard let engine else { return }
        let zoom = engine.currentZoomScale
        guard zoom > 1.01 || recognizer.numberOfTouches > 1 else { return }
        let translation = recognizer.translation(in: mtkView)
        recognizer.setTranslation(.zero, in: mtkView)
        let size = mtkView.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let result = engine.updateFraming(
            zoomScale: zoom,
            panDeltaInView: SIMD2<Float>(Float(translation.x / size.width), Float(translation.y / size.height))
        )
        if recognizer.state == .began || recognizer.state == .changed { showFramingBadge(result.zoomScale) }
        if recognizer.state == .ended || recognizer.state == .cancelled || recognizer.state == .failed { scheduleFramingBadgeFade() }
    }

    @objc private func didDoubleTapViewfinder() {
        resetFramingWithFeedback()
    }

    @objc private func didTapZoomBadge() {
        resetFramingWithFeedback()
    }

    private func resetFramingWithFeedback() {
        guard let engine else { return }
        selectionFeedback.selectionChanged()
        _ = engine.resetFraming()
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
        let picker = UIAlertController(title: "选择相机", message: nil, preferredStyle: .actionSheet)
        picker.overrideUserInterfaceStyle = .dark
        for (index, preset) in presets.enumerated() {
            let title = "\(index == selectedPresetIndex ? "✓ " : "")\(preset.name) · \(preset.subtitle)"
            picker.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                self?.selectionFeedback.selectionChanged()
                self?.selectPreset(at: index)
            })
        }
        picker.addAction(UIAlertAction(title: "关闭", style: .cancel))
        picker.popoverPresentationController?.sourceView = cameraButton
        picker.popoverPresentationController?.sourceRect = cameraButton.bounds
        present(picker, animated: true)
    }

    private func selectPreset(at index: Int) {
        guard presets.indices.contains(index) else { return }
        selectedPresetIndex = index
        let preset = presets[index]
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: "camera")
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
        engine?.apply(preset: preset)
        refreshAdjustmentPanel()
        refreshDate()
    }

    @objc private func didTapDate() {
        selectionFeedback.selectionChanged()
        wantsDate.toggle()
        refreshDate()
    }

    private func dateStamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "''yy MM dd"
        return formatter.string(from: date)
    }

    private func refreshDate() {
        dateLabel.text = dateStamp(Date())
        dateLabel.isHidden = !dateEnabled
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
        refreshFlash()
    }

    private func refreshFlash() {
        let label = flashMode == .auto ? "自动" : flashMode == .on ? "开启" : "关闭"
        flashButton.setTitle("ϟ \(label)", for: .normal)
        flashButton.accessibilityLabel = "闪光灯\(label)，切换闪光灯模式"
    }

    @objc private func didTapGallery() {
        guard !isCapturing else { return }
        guard let image = recentImage else { showToast("拍摄一张照片后在这里查看"); return }
        let preview = UIViewController()
        preview.view.backgroundColor = .black
        preview.modalPresentationStyle = .fullScreen
        let photo = UIImageView(image: image)
        photo.contentMode = .scaleAspectFit
        photo.translatesAutoresizingMaskIntoConstraints = false
        preview.view.addSubview(photo)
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
        engine?.setFrameOrientation(frameOrientation)
        updateViewfinderRatio(selectedAspectRatio, animated: true)
    }

    private func updateViewfinderRatio(_ ratio: CameraPreset.AspectRatio, animated: Bool) {
        let landscapeFrame = frameOrientation == .landscape
        guard selectedAspectRatio != ratio || viewfinderAspectConstraint == nil || viewfinderAspectIsLandscape != landscapeFrame else { return }
        if animated { view.layoutIfNeeded() }
        selectedAspectRatio = ratio
        let label = landscapeFrame ? ratio.rawValue : ratio.rawValue.split(separator: ":").reversed().joined(separator: ":")
        ratioButton.setTitle(label, for: .normal)
        ratioButton.accessibilityLabel = "画幅比例 \(label)"
        rotateButton.isEnabled = engine != nil && ratio != .oneByOne
        rotateButton.alpha = rotateButton.isEnabled ? 1 : 0.3
        // Constraint multipliers are immutable; replace the previous ratio constraint.
        viewfinderAspectConstraint?.isActive = false
        viewfinderAspectIsLandscape = landscapeFrame
        let constraint = mtkView.widthAnchor.constraint(
            equalTo: mtkView.heightAnchor,
            multiplier: CGFloat(landscapeFrame ? ratio.widthToHeight : ratio.portraitWidthToHeight)
        )
        viewfinderAspectConstraint = constraint
        constraint.isActive = true
        if animated {
            UIView.animate(withDuration: 0.28, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut]) {
                self.view.layoutIfNeeded()
            }
        } else {
            view.layoutIfNeeded()
        }
    }

    private func configureAdjustmentPanel() {
        adjustmentPanel.translatesAutoresizingMaskIntoConstraints = false
        adjustmentPanel.axis = .vertical
        adjustmentPanel.isHidden = true
        dockContent.addSubview(adjustmentPanel)
        adjustmentPanelLeadingConstraint = adjustmentPanel.leadingAnchor.constraint(equalTo: dockContent.leadingAnchor, constant: 12)
        adjustmentPanelTrailingConstraint = adjustmentPanel.trailingAnchor.constraint(equalTo: dockContent.trailingAnchor, constant: -12)
        adjustmentPanelHeightConstraint = adjustmentPanel.heightAnchor.constraint(equalToConstant: 148)
        NSLayoutConstraint.activate([
            adjustmentPanelLeadingConstraint!,
            adjustmentPanelTrailingConstraint!,
            adjustmentPanel.topAnchor.constraint(equalTo: dockContent.topAnchor),
            adjustmentPanelHeightConstraint!
        ])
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
            slider.minimumValue = index == 0 ? -1 : 0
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
    }

    @objc private func didTapAdjust() {
        view.layoutIfNeeded()
        selectionFeedback.selectionChanged()
        adjustButton.isSelected.toggle()
        adjustButton.tintColor = adjustButton.isSelected ? .systemYellow : .lightGray
        adjustButton.accessibilityValue = adjustButton.isSelected ? "已展开" : "已收起"
        refreshAdjustmentPanel()
        applyOrientationLayout(animated: false)
        adjustmentPanel.alpha = adjustButton.isSelected ? 0 : 1
        UIView.animate(withDuration: 0.22) {
            self.adjustmentPanel.alpha = 1
            self.view.layoutIfNeeded()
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
            let text = index == 0 ? String(format: "%+.2f", value)
                : String(format: "%.0f%%", value / adjustmentMaximums[index] * 100)
            adjustmentValues[index].text = text
            adjustmentSliders[index].accessibilityValue = text
        }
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

    @objc private func didTapShutter() {
        guard let engine, !isCapturing else { return }
        isCapturing = true
        shutterButton.isEnabled = false
        for control in [ratioButton, rotateButton, flashButton, flipButton, cameraButton] { control.isEnabled = false }
        let stamp = dateEnabled ? dateStamp(Date()) : nil
        shutterFeedback.impactOccurred()
        animateShutterFlash()
        engine.capturePhoto(flashMode: flashMode) { [weak self] image in
            guard let self else { return }
            self.isCapturing = false
            self.shutterButton.isEnabled = true
            for control in [self.ratioButton, self.flashButton, self.flipButton, self.cameraButton] { control.isEnabled = true }
            self.rotateButton.isEnabled = self.selectedAspectRatio != .oneByOne
            guard let image else { self.showToast("拍摄失败，请重试"); return }
            let result = stamp.map { self.stampImage(image, text: $0) } ?? image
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

    private func stampImage(_ image: UIImage, text: String) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(at: .zero)
            let font = UIFont.monospacedSystemFont(ofSize: image.size.width * 0.035, weight: .medium)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.systemOrange]
            let size = (text as NSString).size(withAttributes: attributes)
            let inset = image.size.width * 0.045
            (text as NSString).draw(at: CGPoint(x: image.size.width - size.width - inset, y: image.size.height - size.height - inset), withAttributes: attributes)
        }
    }

    private func saveImageToLibrary(_ image: UIImage) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { self?.showToast("保存失败，请检查相册权限") }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }, completionHandler: { [weak self] success, _ in
                DispatchQueue.main.async {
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
