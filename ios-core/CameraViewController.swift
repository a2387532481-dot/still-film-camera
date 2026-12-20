import AVFoundation
import MetalKit
import Photos
import UIKit

/// 胶片相机视图控制器示例：实时切换相机预设、调整取景画幅与拍照保存。
final class CameraViewController: UIViewController {

    private let mtkView = MTKView()
    private var engine: FilmCameraEngine?
    private let presets = CameraPreset.load()
    private let viewfinderArea = UIView()
    private let presetScrollView = UIScrollView()
    private let presetStackView = UIStackView()
    private let flashOverlay = UIView()
    private let toastLabel = UILabel()
    private let shutterFeedback = UIImpactFeedbackGenerator(style: .medium)
    private var presetButtons: [UIButton] = []
    private var viewfinderAspectConstraint: NSLayoutConstraint?
    private var selectedPresetIndex = 0
    private let cameraNameLabel = UILabel()
    private let ratioButton = UIButton(type: .system)
    private let rotateButton = UIButton(type: .system)
    private let adjustButton = UIButton(type: .system)
    private let dockContent = UIView()
    private let adjustmentPanel = UIStackView()
    private let adjustmentHeading = UILabel()
    private let resetButton = UIButton(type: .system)
    private var dockHeightConstraint: NSLayoutConstraint?
    private var adjustmentPanelHeightConstraint: NSLayoutConstraint?
    private var adjustmentHeaderHeightConstraint: NSLayoutConstraint?
    private var adjustmentRowHeightConstraints: [NSLayoutConstraint] = []
    private var adjustmentPanelLeadingConstraint: NSLayoutConstraint?
    private var adjustmentPanelTrailingConstraint: NSLayoutConstraint?
    private var presetButtonWidthConstraints: [NSLayoutConstraint] = []
    private var presetButtonHeightConstraints: [NSLayoutConstraint] = []
    private var presetStackWidthConstraint: NSLayoutConstraint?
    private var presetStackHeightConstraint: NSLayoutConstraint?
    private var presetScrollHeightConstraint: NSLayoutConstraint?
    private var viewfinderAspectIsLandscape = false
    private var portraitLayoutConstraints: [NSLayoutConstraint] = []
    private var landscapeLayoutConstraints: [NSLayoutConstraint] = []
    private var isLandscapeLayout = false
    private var toastWorkItem: DispatchWorkItem?
    private var adjustmentSliders: [UISlider] = []
    private var adjustmentValues: [UILabel] = []
    private let adjustmentNames = ["曝光", "强度", "颗粒", "暗角"]
    private let adjustmentKeys: [WritableKeyPath<FilmAdjustments, Float>] = [
        \.exposureOffset, \.lutIntensity, \.grainIntensity, \.vignetteStrength
    ]
    private let adjustmentMaximums: [Float] = [1, 1, 0.15, 1]
    private let captureRatios: [CameraPreset.AspectRatio] = [.sixteenByNine, .fourByThree, .oneByOne]
    private var selectedAspectRatio: CameraPreset.AspectRatio = .fourByThree
    private var frameOrientation: FrameOrientation = .portrait

    private let shutterButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.backgroundColor = .white
        btn.layer.cornerRadius = 34
        btn.layer.borderWidth = 4
        btn.layer.borderColor = UIColor.systemGray4.cgColor
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.accessibilityLabel = "拍摄照片"
        return btn
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configureTopBar()
        configureToast()

        viewfinderArea.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(viewfinderArea)
        mtkView.translatesAutoresizingMaskIntoConstraints = false
        mtkView.clipsToBounds = true
        mtkView.layer.cornerRadius = 4
        viewfinderArea.addSubview(mtkView)
        flashOverlay.translatesAutoresizingMaskIntoConstraints = false
        flashOverlay.backgroundColor = .white
        flashOverlay.alpha = 0
        flashOverlay.isUserInteractionEnabled = false
        flashOverlay.isAccessibilityElement = false
        mtkView.addSubview(flashOverlay)

        dockContent.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(dockContent)
        configurePresetSelector()
        configureAdjustmentPanel()
        view.addSubview(shutterButton)

        // Keep the camera preview centered while the controls move to a side rail in landscape.
        let preferredViewfinderWidth = mtkView.widthAnchor.constraint(equalTo: viewfinderArea.widthAnchor)
        preferredViewfinderWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            mtkView.centerXAnchor.constraint(equalTo: viewfinderArea.centerXAnchor),
            mtkView.centerYAnchor.constraint(equalTo: viewfinderArea.centerYAnchor),
            mtkView.widthAnchor.constraint(lessThanOrEqualTo: viewfinderArea.widthAnchor),
            mtkView.heightAnchor.constraint(lessThanOrEqualTo: viewfinderArea.heightAnchor),
            preferredViewfinderWidth,

            flashOverlay.topAnchor.constraint(equalTo: mtkView.topAnchor),
            flashOverlay.bottomAnchor.constraint(equalTo: mtkView.bottomAnchor),
            flashOverlay.leadingAnchor.constraint(equalTo: mtkView.leadingAnchor),
            flashOverlay.trailingAnchor.constraint(equalTo: mtkView.trailingAnchor)
        ])

        portraitLayoutConstraints = [
            viewfinderArea.topAnchor.constraint(equalTo: ratioButton.bottomAnchor, constant: 16),
            viewfinderArea.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            viewfinderArea.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -24),
            viewfinderArea.bottomAnchor.constraint(equalTo: dockContent.topAnchor, constant: -16),
            dockContent.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            dockContent.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            dockContent.bottomAnchor.constraint(equalTo: shutterButton.topAnchor, constant: -18),
            presetScrollView.leadingAnchor.constraint(equalTo: dockContent.leadingAnchor),
            presetScrollView.trailingAnchor.constraint(equalTo: dockContent.trailingAnchor),
            presetScrollView.bottomAnchor.constraint(equalTo: dockContent.bottomAnchor),
            shutterButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            shutterButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
            shutterButton.widthAnchor.constraint(equalToConstant: 68),
            shutterButton.heightAnchor.constraint(equalToConstant: 68)
        ]
        landscapeLayoutConstraints = [
            viewfinderArea.topAnchor.constraint(equalTo: ratioButton.bottomAnchor, constant: 10),
            viewfinderArea.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            viewfinderArea.trailingAnchor.constraint(equalTo: dockContent.leadingAnchor, constant: -14),
            viewfinderArea.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
            dockContent.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            dockContent.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 66),
            dockContent.widthAnchor.constraint(equalToConstant: 164),
            dockContent.bottomAnchor.constraint(equalTo: shutterButton.topAnchor, constant: -10),
            presetScrollView.leadingAnchor.constraint(equalTo: dockContent.leadingAnchor),
            presetScrollView.trailingAnchor.constraint(equalTo: dockContent.trailingAnchor),
            presetScrollView.topAnchor.constraint(equalTo: dockContent.topAnchor),
            presetScrollView.bottomAnchor.constraint(equalTo: dockContent.bottomAnchor),
            shutterButton.centerXAnchor.constraint(equalTo: dockContent.centerXAnchor),
            shutterButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            shutterButton.widthAnchor.constraint(equalToConstant: 62),
            shutterButton.heightAnchor.constraint(equalToConstant: 62)
        ]
        dockHeightConstraint = dockContent.heightAnchor.constraint(equalToConstant: 52)

        shutterButton.addTarget(self, action: #selector(didTapShutter), for: .touchUpInside)

        engine = FilmCameraEngine(mtkView: mtkView)
        engine?.onAspectRatioChange = { [weak self] ratio in
            guard let self else { return }
            self.updateViewfinderRatio(ratio, animated: self.view.window != nil)
        }
        isLandscapeLayout = view.bounds.width > view.bounds.height
        applyOrientationLayout(animated: false)
        engine?.setInterfaceOrientation(currentInterfaceOrientation)
        engine?.setAspectRatio(selectedAspectRatio)
        updateViewfinderRatio(selectedAspectRatio, animated: false)
        shutterButton.isEnabled = engine != nil
        ratioButton.isEnabled = engine != nil
        rotateButton.isEnabled = engine != nil && selectedAspectRatio != .oneByOne
        rotateButton.alpha = rotateButton.isEnabled ? 1 : 0.3
        adjustButton.isEnabled = engine != nil
        selectPreset(at: 0, animated: false)
        shutterFeedback.prepare()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            guard granted else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.viewIfLoaded?.window != nil else { return }
                self.engine?.startSession()
            }
        }
        shutterFeedback.prepare()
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
        let nextIsLandscape = size.width > size.height
        coordinator.animate(alongsideTransition: { [weak self] _ in
            guard let self else { return }
            self.isLandscapeLayout = nextIsLandscape
            self.applyOrientationLayout(animated: false)
            self.view.layoutIfNeeded()
        }, completion: { [weak self] _ in
            guard let self else { return }
            self.engine?.setInterfaceOrientation(self.currentInterfaceOrientation)
            self.updateViewfinderRatio(self.selectedAspectRatio, animated: false)
        })
    }

    private var currentInterfaceOrientation: UIInterfaceOrientation {
        if let orientation = view.window?.windowScene?.interfaceOrientation, orientation != .unknown {
            return orientation
        }
        return isLandscapeLayout ? .landscapeRight : .portrait
    }

    private func applyOrientationLayout(animated: Bool) {
        NSLayoutConstraint.deactivate(portraitLayoutConstraints + landscapeLayoutConstraints)
        NSLayoutConstraint.activate(isLandscapeLayout ? landscapeLayoutConstraints : portraitLayoutConstraints)
        presetStackView.axis = isLandscapeLayout ? .vertical : .horizontal
        presetStackView.spacing = isLandscapeLayout ? 6 : 10
        presetScrollView.alwaysBounceHorizontal = !isLandscapeLayout
        presetScrollView.alwaysBounceVertical = isLandscapeLayout
        presetScrollHeightConstraint?.constant = 52
        presetScrollHeightConstraint?.isActive = !isLandscapeLayout
        presetStackHeightConstraint?.isActive = !isLandscapeLayout
        presetStackWidthConstraint?.isActive = isLandscapeLayout
        dockHeightConstraint?.isActive = !isLandscapeLayout
        adjustmentPanelHeightConstraint?.constant = isLandscapeLayout ? 140 : 196
        adjustmentPanelLeadingConstraint?.constant = isLandscapeLayout ? 6 : 24
        adjustmentPanelTrailingConstraint?.constant = isLandscapeLayout ? -6 : -24
        adjustmentHeaderHeightConstraint?.constant = isLandscapeLayout ? 28 : 36
        adjustmentRowHeightConstraints.forEach { $0.constant = isLandscapeLayout ? 28 : 40 }
        presetButtonWidthConstraints.forEach { $0.constant = isLandscapeLayout ? 132 : 104 }
        presetButtonHeightConstraints.forEach { $0.constant = isLandscapeLayout ? 40 : 52 }
        dockHeightConstraint?.constant = adjustButton.isSelected ? 196 : 52
        presetScrollView.isHidden = adjustButton.isSelected
        adjustmentPanel.isHidden = !adjustButton.isSelected
        updateViewfinderRatio(selectedAspectRatio, animated: animated)
    }

    private func configureTopBar() {
        cameraNameLabel.translatesAutoresizingMaskIntoConstraints = false
        cameraNameLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        cameraNameLabel.textColor = .white
        view.addSubview(cameraNameLabel)

        ratioButton.translatesAutoresizingMaskIntoConstraints = false
        ratioButton.titleLabel?.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        ratioButton.setTitleColor(.white, for: .normal)
        ratioButton.backgroundColor = UIColor(white: 0.14, alpha: 1)
        ratioButton.layer.cornerRadius = 14
        ratioButton.accessibilityHint = "切换 16:9、4:3 和 1:1 画幅"
        ratioButton.addTarget(self, action: #selector(didTapRatio), for: .touchUpInside)
        view.addSubview(ratioButton)
        rotateButton.translatesAutoresizingMaskIntoConstraints = false
        rotateButton.setTitle("旋转", for: .normal)
        rotateButton.titleLabel?.font = .systemFont(ofSize: 12, weight: .medium)
        rotateButton.setTitleColor(.white, for: .normal)
        rotateButton.backgroundColor = UIColor(white: 0.14, alpha: 1)
        rotateButton.layer.cornerRadius = 14
        rotateButton.accessibilityLabel = "90度旋转画幅方向"
        rotateButton.addTarget(self, action: #selector(didTapRotate), for: .touchUpInside)
        view.addSubview(rotateButton)
        adjustButton.translatesAutoresizingMaskIntoConstraints = false
        adjustButton.setImage(UIImage(systemName: "slider.horizontal.3"), for: .normal)
        adjustButton.tintColor = .white
        adjustButton.backgroundColor = UIColor(white: 0.14, alpha: 1)
        adjustButton.layer.cornerRadius = 14
        adjustButton.accessibilityLabel = "调节"
        adjustButton.accessibilityHint = "调节曝光、强度、颗粒和暗角"
        adjustButton.addTarget(self, action: #selector(didTapAdjust), for: .touchUpInside)
        view.addSubview(adjustButton)
        NSLayoutConstraint.activate([
            ratioButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            ratioButton.trailingAnchor.constraint(equalTo: rotateButton.leadingAnchor, constant: -8),
            rotateButton.trailingAnchor.constraint(equalTo: adjustButton.leadingAnchor, constant: -8),
            rotateButton.centerYAnchor.constraint(equalTo: ratioButton.centerYAnchor),
            rotateButton.widthAnchor.constraint(equalToConstant: 44),
            rotateButton.heightAnchor.constraint(equalToConstant: 44),
            adjustButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            adjustButton.centerYAnchor.constraint(equalTo: ratioButton.centerYAnchor),
            adjustButton.widthAnchor.constraint(equalToConstant: 44),
            adjustButton.heightAnchor.constraint(equalToConstant: 44),
            ratioButton.widthAnchor.constraint(equalToConstant: 64),
            ratioButton.heightAnchor.constraint(equalToConstant: 44),
            cameraNameLabel.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            cameraNameLabel.centerYAnchor.constraint(equalTo: ratioButton.centerYAnchor),
            cameraNameLabel.trailingAnchor.constraint(lessThanOrEqualTo: ratioButton.leadingAnchor, constant: -12)
        ])
    }

    private func configureToast() {
        toastLabel.translatesAutoresizingMaskIntoConstraints = false
        toastLabel.alpha = 0
        toastLabel.textAlignment = .center
        toastLabel.numberOfLines = 2
        toastLabel.font = .systemFont(ofSize: 12, weight: .medium)
        toastLabel.textColor = .white
        toastLabel.backgroundColor = UIColor(white: 0.16, alpha: 0.94)
        toastLabel.layer.cornerRadius = 14
        toastLabel.layer.masksToBounds = true
        toastLabel.isAccessibilityElement = true
        view.addSubview(toastLabel)
        NSLayoutConstraint.activate([
            toastLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toastLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 62),
            toastLabel.widthAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.widthAnchor, constant: -40),
            toastLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
    }

    private func showToast(_ message: String) {
        toastWorkItem?.cancel()
        toastLabel.text = message
        UIView.animate(withDuration: 0.18) { self.toastLabel.alpha = 1 }
        let work = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.22) { self?.toastLabel.alpha = 0 }
        }
        toastWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6, execute: work)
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

    private func configurePresetSelector() {
        presetScrollView.translatesAutoresizingMaskIntoConstraints = false
        presetScrollView.showsHorizontalScrollIndicator = false
        presetScrollView.alwaysBounceHorizontal = true
        dockContent.addSubview(presetScrollView)

        presetStackView.translatesAutoresizingMaskIntoConstraints = false
        presetStackView.axis = .horizontal
        presetStackView.spacing = 10
        presetScrollView.addSubview(presetStackView)
        let stackHeightConstraint = presetStackView.heightAnchor.constraint(equalTo: presetScrollView.frameLayoutGuide.heightAnchor)
        presetStackHeightConstraint = stackHeightConstraint
        presetStackWidthConstraint = presetStackView.widthAnchor.constraint(equalTo: presetScrollView.frameLayoutGuide.widthAnchor, constant: -24)
        let scrollHeightConstraint = presetScrollView.heightAnchor.constraint(equalToConstant: 52)
        presetScrollHeightConstraint = scrollHeightConstraint
        NSLayoutConstraint.activate([
            presetStackView.leadingAnchor.constraint(equalTo: presetScrollView.contentLayoutGuide.leadingAnchor, constant: 12),
            presetStackView.trailingAnchor.constraint(equalTo: presetScrollView.contentLayoutGuide.trailingAnchor, constant: -12),
            presetStackView.topAnchor.constraint(equalTo: presetScrollView.contentLayoutGuide.topAnchor),
            presetStackView.bottomAnchor.constraint(equalTo: presetScrollView.contentLayoutGuide.bottomAnchor),
            stackHeightConstraint,
            scrollHeightConstraint
        ])

        for (index, preset) in presets.enumerated() {
            let button = UIButton(type: .system)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.tag = index
            button.setTitle(preset.name, for: .normal)
            button.titleLabel?.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
            button.titleLabel?.numberOfLines = 1
            button.titleLabel?.textAlignment = .center
            button.setTitleColor(.white, for: .normal)
            button.setTitleColor(.black, for: .selected)
            button.layer.cornerRadius = 12
            button.layer.borderWidth = 1
            button.accessibilityLabel = "\(preset.name)，\(preset.subtitle)"
            button.accessibilityHint = "应用相机预设"
            button.addTarget(self, action: #selector(didTapPreset(_:)), for: .touchUpInside)
            presetStackView.addArrangedSubview(button)
            let widthConstraint = button.widthAnchor.constraint(equalToConstant: 104)
            widthConstraint.isActive = true
            presetButtonWidthConstraints.append(widthConstraint)
            let heightConstraint = button.heightAnchor.constraint(equalToConstant: 52)
            heightConstraint.isActive = true
            presetButtonHeightConstraints.append(heightConstraint)
            presetButtons.append(button)
        }
    }

    @objc private func didTapPreset(_ sender: UIButton) {
        guard sender.tag != selectedPresetIndex else { return }
        selectPreset(at: sender.tag, animated: true)
    }

    private func selectPreset(at index: Int, animated: Bool) {
        guard presets.indices.contains(index) else { return }
        let preset = presets[index]
        if animated { view.layoutIfNeeded() }
        selectedPresetIndex = index
        cameraNameLabel.text = preset.name
        engine?.apply(preset: preset)
        refreshAdjustmentPanel()

        for (buttonIndex, button) in presetButtons.enumerated() {
            let isSelected = buttonIndex == index
            button.isSelected = isSelected
            let isFuji = preset.id == "fuji-nc"
            let accent = isFuji ? UIColor(red: 0.71, green: 0.74, blue: 0.78, alpha: 1) : .systemYellow
            let card = isFuji ? UIColor(red: 0.17, green: 0.20, blue: 0.22, alpha: 1) : accent
            button.setTitleColor(isFuji ? .white : .black, for: .selected)
            button.backgroundColor = isSelected ? card : UIColor(white: 0.12, alpha: 1)
            button.layer.borderColor = (isSelected ? accent : .darkGray).cgColor
            button.accessibilityTraits = isSelected ? [.button, .selected] : .button
        }

        let buttonRect = presetButtons[index].convert(presetButtons[index].bounds, to: presetScrollView)
        presetScrollView.scrollRectToVisible(buttonRect.insetBy(dx: -12, dy: 0), animated: animated)
    }

    private func configureAdjustmentPanel() {
        adjustmentPanel.translatesAutoresizingMaskIntoConstraints = false
        adjustmentPanel.axis = .vertical
        adjustmentPanel.isHidden = true
        dockContent.addSubview(adjustmentPanel)
        adjustmentPanelLeadingConstraint = adjustmentPanel.leadingAnchor.constraint(equalTo: dockContent.leadingAnchor, constant: 24)
        adjustmentPanelTrailingConstraint = adjustmentPanel.trailingAnchor.constraint(equalTo: dockContent.trailingAnchor, constant: -24)
        adjustmentPanelHeightConstraint = adjustmentPanel.heightAnchor.constraint(equalToConstant: 196)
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
        adjustmentHeaderHeightConstraint = header.heightAnchor.constraint(equalToConstant: 36)
        adjustmentHeaderHeightConstraint?.isActive = true
        adjustmentPanel.addArrangedSubview(header)

        for index in adjustmentNames.indices {
            let label = UILabel()
            label.text = adjustmentNames[index]
            label.font = .systemFont(ofSize: 11)
            label.textColor = .white
            label.widthAnchor.constraint(equalToConstant: 58).isActive = true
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
            value.widthAnchor.constraint(equalToConstant: 48).isActive = true
            let row = UIStackView(arrangedSubviews: [label, slider, value])
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 10
            let rowHeightConstraint = row.heightAnchor.constraint(equalToConstant: 40)
            rowHeightConstraint.isActive = true
            adjustmentRowHeightConstraints.append(rowHeightConstraint)
            adjustmentPanel.addArrangedSubview(row)
            adjustmentSliders.append(slider)
            adjustmentValues.append(value)
        }
    }

    @objc private func didTapAdjust() {
        view.layoutIfNeeded()
        adjustButton.isSelected.toggle()
        adjustmentPanel.isHidden = !adjustButton.isSelected
        presetScrollView.isHidden = adjustButton.isSelected
        if !isLandscapeLayout { dockHeightConstraint?.constant = adjustButton.isSelected ? 196 : 52 }
        adjustButton.tintColor = adjustButton.isSelected ? .systemYellow : .white
        adjustButton.accessibilityValue = adjustButton.isSelected ? "已展开" : "已收起"
        refreshAdjustmentPanel()
        UIView.animate(withDuration: 0.2) { self.view.layoutIfNeeded() }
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
        guard let engine, shutterButton.isEnabled else { return }
        shutterButton.isEnabled = false
        shutterFeedback.impactOccurred()
        animateShutterFlash()

        engine.capturePhoto { [weak self] image in
            self?.shutterButton.isEnabled = true
            self?.shutterFeedback.prepare()
            guard let image else { return }
            self?.saveImageToLibrary(image)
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
