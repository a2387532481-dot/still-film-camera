import CoreLocation
import Photos
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// Shared post-processing composer for date stamp and instant-film paper frame.
enum PhotoFinishComposer {
    static func dateStampText(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "''yy MM dd"
        return formatter.string(from: date)
    }

    static func finish(image: UIImage, preset: CameraPreset, dateText: String?) -> UIImage {
        if preset.hasInstantFrame {
            return applyInstantFrame(to: image, dateText: dateText)
        }
        guard let dateText else { return image }
        return stampImage(image, text: dateText)
    }

    static func stampImage(_ image: UIImage, text: String) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(at: .zero)
            let font = UIFont.monospacedSystemFont(ofSize: image.size.width * 0.035, weight: .medium)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.systemOrange]
            let size = (text as NSString).size(withAttributes: attributes)
            let inset = image.size.width * 0.045
            (text as NSString).draw(
                at: CGPoint(x: image.size.width - size.width - inset, y: image.size.height - size.height - inset),
                withAttributes: attributes
            )
        }
    }

    static func applyInstantFrame(to image: UIImage, dateText: String?) -> UIImage {
        let side = (image.size.width * 0.08).rounded()
        let bottom = (image.size.height * 0.20).rounded()
        let canvasSize = CGSize(width: image.size.width + side * 2, height: image.size.height + side + bottom)
        let photoRect = CGRect(x: side, y: side, width: image.size.width, height: image.size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: canvasSize, format: format).image { context in
            UIColor(red: 245.0 / 255.0, green: 244.0 / 255.0, blue: 239.0 / 255.0, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: canvasSize))
            image.draw(in: photoRect)
            let borderWidth = max(2, image.size.width * 0.0025)
            UIColor.black.withAlphaComponent(0.12).setStroke()
            let innerPath = UIBezierPath(rect: photoRect.insetBy(dx: borderWidth * 0.5, dy: borderWidth * 0.5))
            innerPath.lineWidth = borderWidth
            innerPath.stroke()
            if let dateText {
                let font = UIFont.monospacedSystemFont(ofSize: max(20, image.size.width * 0.032), weight: .regular)
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: UIColor(red: 138.0 / 255.0, green: 135.0 / 255.0, blue: 126.0 / 255.0, alpha: 1)
                ]
                let textSize = (dateText as NSString).size(withAttributes: attributes)
                let y = photoRect.maxY + (bottom - textSize.height) * 0.5
                (dateText as NSString).draw(at: CGPoint(x: side, y: y), withAttributes: attributes)
            }
        }
    }

    /// Save full-resolution image as high-quality JPEG (0.96) directly via PHAssetCreationRequest
    /// to avoid iOS's aggressive default UIImage re-compression.
    static func saveToLibrary(
        _ image: UIImage,
        location: CLLocation? = nil,
        completion: @escaping (_ success: Bool, _ permissionDenied: Bool) -> Void
    ) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { completion(false, true) }
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let jpegData = image.jpegData(compressionQuality: 0.96)
                PHPhotoLibrary.shared().performChanges({
                    if let jpegData {
                        let request = PHAssetCreationRequest.forAsset()
                        let options = PHAssetResourceCreationOptions()
                        options.uniformTypeIdentifier = UTType.jpeg.identifier
                        request.addResource(with: .photo, data: jpegData, options: options)
                        if let location { request.location = location }
                    } else {
                        let request = PHAssetChangeRequest.creationRequestForAsset(from: image)
                        if let location { request.location = location }
                    }
                }) { success, _ in
                    DispatchQueue.main.async { completion(success, false) }
                }
            }
        }
    }
}

/// Minimal OLED darkroom editor: import any photo from library and apply the real Metal 3D LUTs & instant frame.
final class DarkroomViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, PHPickerViewControllerDelegate {
    private let engine: FilmCameraEngine
    private let presets: [CameraPreset]
    private var selectedIndex: Int
    private var sourceImage: UIImage?
    private var renderedPreview: UIImage?
    private var dateEnabled: Bool
    private var renderTicket = 0

    private let closeButton = UIButton(type: .system)
    private let importButton = UIButton(type: .system)
    private let dateButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let imageView = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let emptyHintButton = UIButton(type: .system)
    private let captionLabel = UILabel()
    private let collectionView: UICollectionView
    private let toastLabel = UILabel()
    private var toastWorkItem: DispatchWorkItem?
    private let feedback = UISelectionFeedbackGenerator()
    private var autoOpenedPicker = false

    init(engine: FilmCameraEngine, presets: [CameraPreset], selectedIndex: Int, dateEnabled: Bool, initialImage: UIImage? = nil) {
        self.engine = engine
        self.presets = presets
        self.selectedIndex = max(0, min(selectedIndex, max(0, presets.count - 1)))
        self.dateEnabled = dateEnabled
        self.sourceImage = initialImage
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumInteritemSpacing = 10
        layout.minimumLineSpacing = 10
        self.collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        feedback.prepare()
        configureUI()
        refreshDateButton()
        if sourceImage != nil {
            renderPreview()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if sourceImage == nil && !autoOpenedPicker {
            autoOpenedPicker = true
            presentPhotoPicker()
        }
    }

    private func configureUI() {
        let safe = view.safeAreaLayoutGuide
        let topBar = UIView()
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)

        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.tintColor = .white
        closeButton.accessibilityLabel = "关闭暗房"
        closeButton.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)

        importButton.setTitle("换一张", for: .normal)
        importButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        importButton.setTitleColor(UIColor(white: 0.86, alpha: 1), for: .normal)
        importButton.addTarget(self, action: #selector(didTapImport), for: .touchUpInside)

        dateButton.setImage(UIImage(systemName: "calendar"), for: .normal)
        dateButton.accessibilityLabel = "切换日期水印"
        dateButton.addTarget(self, action: #selector(didTapDate), for: .touchUpInside)

        saveButton.setTitle("保存", for: .normal)
        saveButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        saveButton.setTitleColor(.black, for: .normal)
        saveButton.backgroundColor = .white
        saveButton.layer.cornerRadius = 15
        saveButton.contentEdgeInsets = UIEdgeInsets(top: 6, left: 14, bottom: 6, right: 14)
        saveButton.addTarget(self, action: #selector(didTapSave), for: .touchUpInside)

        for button in [closeButton, importButton, dateButton, saveButton] {
            button.translatesAutoresizingMaskIntoConstraints = false
            topBar.addSubview(button)
        }

        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        view.addSubview(imageView)

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = .white
        spinner.hidesWhenStopped = true
        view.addSubview(spinner)

        emptyHintButton.translatesAutoresizingMaskIntoConstraints = false
        emptyHintButton.setTitle("从相册选择照片套滤镜", for: .normal)
        emptyHintButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
        emptyHintButton.setTitleColor(.white, for: .normal)
        emptyHintButton.backgroundColor = UIColor(white: 0.14, alpha: 1)
        emptyHintButton.layer.cornerRadius = 18
        emptyHintButton.contentEdgeInsets = UIEdgeInsets(top: 12, left: 20, bottom: 12, right: 20)
        emptyHintButton.addTarget(self, action: #selector(didTapImport), for: .touchUpInside)
        emptyHintButton.isHidden = sourceImage != nil
        view.addSubview(emptyHintButton)

        captionLabel.translatesAutoresizingMaskIntoConstraints = false
        captionLabel.font = .systemFont(ofSize: 12, weight: .medium)
        captionLabel.textColor = UIColor(white: 0.68, alpha: 1)
        captionLabel.textAlignment = .center
        view.addSubview(captionLabel)

        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.contentInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(DarkroomCameraCell.self, forCellWithReuseIdentifier: DarkroomCameraCell.reuseIdentifier)
        view.addSubview(collectionView)

        toastLabel.translatesAutoresizingMaskIntoConstraints = false
        toastLabel.alpha = 0
        toastLabel.textAlignment = .center
        toastLabel.font = .systemFont(ofSize: 12)
        toastLabel.textColor = .white
        toastLabel.backgroundColor = UIColor(white: 0.16, alpha: 0.94)
        toastLabel.layer.cornerRadius = 14
        toastLabel.clipsToBounds = true
        view.addSubview(toastLabel)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            topBar.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            topBar.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12),
            topBar.heightAnchor.constraint(equalToConstant: 44),

            closeButton.leadingAnchor.constraint(equalTo: topBar.leadingAnchor),
            closeButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 40),
            closeButton.heightAnchor.constraint(equalToConstant: 40),

            saveButton.trailingAnchor.constraint(equalTo: topBar.trailingAnchor),
            saveButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            dateButton.trailingAnchor.constraint(equalTo: saveButton.leadingAnchor, constant: -10),
            dateButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            dateButton.widthAnchor.constraint(equalToConstant: 36),
            dateButton.heightAnchor.constraint(equalToConstant: 36),

            importButton.trailingAnchor.constraint(equalTo: dateButton.leadingAnchor, constant: -8),
            importButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            imageView.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 12),
            imageView.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 18),
            imageView.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -18),
            imageView.bottomAnchor.constraint(equalTo: captionLabel.topAnchor, constant: -14),

            spinner.centerXAnchor.constraint(equalTo: imageView.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: imageView.centerYAnchor),

            emptyHintButton.centerXAnchor.constraint(equalTo: imageView.centerXAnchor),
            emptyHintButton.centerYAnchor.constraint(equalTo: imageView.centerYAnchor),

            captionLabel.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            captionLabel.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            captionLabel.bottomAnchor.constraint(equalTo: collectionView.topAnchor, constant: -10),

            collectionView.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -12),
            collectionView.heightAnchor.constraint(equalToConstant: 88),

            toastLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toastLabel.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 12),
            toastLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 34)
        ])
        refreshCaption()
    }

    private var currentPreset: CameraPreset { presets[selectedIndex] }
    private var effectiveDateEnabled: Bool { dateEnabled && currentPreset.supportsDateStamp }

    private func refreshCaption() {
        captionLabel.text = "\(currentPreset.name) · \(currentPreset.subtitle)"
        saveButton.isEnabled = sourceImage != nil
        saveButton.alpha = sourceImage != nil ? 1 : 0.45
    }

    private func refreshDateButton() {
        dateButton.isEnabled = currentPreset.supportsDateStamp
        dateButton.tintColor = effectiveDateEnabled ? .systemYellow : .lightGray
    }

    private func renderPreview() {
        guard let sourceImage else { return }
        emptyHintButton.isHidden = true
        refreshCaption()
        refreshDateButton()
        renderTicket += 1
        let ticket = renderTicket
        let preset = currentPreset
        let adjustments = engine.adjustments(for: preset)
        let stamp = effectiveDateEnabled ? PhotoFinishComposer.dateStampText() : nil
        spinner.startAnimating()
        engine.renderImportedImage(sourceImage, preset: preset, adjustments: adjustments, maxEdge: 1280) { [weak self] rendered in
            guard let self, self.renderTicket == ticket else { return }
            self.spinner.stopAnimating()
            guard let rendered else {
                self.showToast("滤镜渲染失败，请重试")
                return
            }
            let finished = PhotoFinishComposer.finish(image: rendered, preset: preset, dateText: stamp)
            self.renderedPreview = finished
            self.imageView.image = finished
        }
    }

    private func presentPhotoPicker() {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        picker.overrideUserInterfaceStyle = .dark
        present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else { return }
        spinner.startAnimating()
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] url, _ in
                let loadedImage: UIImage? = {
                    guard let url, let data = try? Data(contentsOf: url) else { return nil }
                    return UIImage(data: data)
                }()
                DispatchQueue.main.async {
                    guard let self else { return }
                    if let loadedImage {
                        self.sourceImage = loadedImage
                        self.renderPreview()
                    } else {
                        self.loadFallbackImage(from: provider)
                    }
                }
            }
        } else {
            loadFallbackImage(from: provider)
        }
    }

    private func loadFallbackImage(from provider: NSItemProvider) {
        guard provider.canLoadObject(ofClass: UIImage.self) else {
            spinner.stopAnimating()
            showToast("读取照片失败")
            return
        }
        provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if let image = object as? UIImage {
                    self.sourceImage = image
                    self.renderPreview()
                } else {
                    self.spinner.stopAnimating()
                    self.showToast("读取照片失败")
                }
            }
        }
    }

    @objc private func didTapClose() { dismiss(animated: true) }
    @objc private func didTapImport() { presentPhotoPicker() }

    @objc private func didTapDate() {
        feedback.selectionChanged()
        dateEnabled.toggle()
        refreshDateButton()
        renderPreview()
    }

    @objc private func didTapSave() {
        guard let sourceImage else { return }
        saveButton.isEnabled = false
        spinner.startAnimating()
        let preset = currentPreset
        let adjustments = engine.adjustments(for: preset)
        let stamp = effectiveDateEnabled ? PhotoFinishComposer.dateStampText() : nil
        engine.renderImportedImage(sourceImage, preset: preset, adjustments: adjustments, maxEdge: nil) { [weak self] rendered in
            guard let self else { return }
            guard let rendered else {
                self.spinner.stopAnimating()
                self.saveButton.isEnabled = true
                self.showToast("导出失败，请重试")
                return
            }
            let finished = PhotoFinishComposer.finish(image: rendered, preset: preset, dateText: stamp)
            let pixelW = Int((finished.size.width * finished.scale).rounded())
            let pixelH = Int((finished.size.height * finished.scale).rounded())
            PhotoFinishComposer.saveToLibrary(finished) { [weak self] success, permissionDenied in
                guard let self else { return }
                self.spinner.stopAnimating()
                self.saveButton.isEnabled = true
                if permissionDenied {
                    self.showToast("保存失败，请检查相册权限")
                } else if success {
                    self.showToast("已保存原尺寸成片 \(pixelW)×\(pixelH)")
                } else {
                    self.showToast("保存失败，请重试")
                }
            }
        }
    }

    private func showToast(_ message: String) {
        toastWorkItem?.cancel()
        toastLabel.text = "   \(message)   "
        UIView.animate(withDuration: 0.16) { self.toastLabel.alpha = 1 }
        let work = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.2) { self?.toastLabel.alpha = 0 }
        }
        toastWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        presets.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: DarkroomCameraCell.reuseIdentifier, for: indexPath) as? DarkroomCameraCell else {
            return UICollectionViewCell()
        }
        cell.configure(preset: presets[indexPath.item], selected: indexPath.item == selectedIndex)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        CGSize(width: 78, height: 82)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        selectedIndex = indexPath.item
        feedback.selectionChanged()
        collectionView.reloadData()
        renderPreview()
    }
}

private final class DarkroomCameraCell: UICollectionViewCell {
    static let reuseIdentifier = "DarkroomCameraCell"
    private let iconView = UIImageView()
    private let pillView = UIView()
    private let nameLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        contentView.addSubview(iconView)

        pillView.translatesAutoresizingMaskIntoConstraints = false
        pillView.layer.cornerRadius = 10
        pillView.layer.borderWidth = 0.8
        contentView.addSubview(pillView)

        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.font = .systemFont(ofSize: 10.5, weight: .semibold)
        nameLabel.textAlignment = .center
        pillView.addSubview(nameLabel)

        NSLayoutConstraint.activate([
            iconView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2),
            iconView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 58),
            iconView.heightAnchor.constraint(equalToConstant: 40),

            pillView.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 8),
            pillView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            pillView.heightAnchor.constraint(equalToConstant: 21),
            pillView.widthAnchor.constraint(lessThanOrEqualTo: contentView.widthAnchor),

            nameLabel.leadingAnchor.constraint(equalTo: pillView.leadingAnchor, constant: 7),
            nameLabel.trailingAnchor.constraint(equalTo: pillView.trailingAnchor, constant: -7),
            nameLabel.centerYAnchor.constraint(equalTo: pillView.centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(preset: CameraPreset, selected: Bool) {
        iconView.image = CameraGlyphRenderer.image(for: preset.id, size: CGSize(width: 58, height: 40))
        nameLabel.text = preset.name
        if selected {
            pillView.backgroundColor = .white
            pillView.layer.borderColor = UIColor.white.cgColor
            nameLabel.textColor = .black
        } else {
            pillView.backgroundColor = UIColor(white: 0.08, alpha: 1)
            pillView.layer.borderColor = UIColor(white: 0.24, alpha: 1).cgColor
            nameLabel.textColor = UIColor(white: 0.90, alpha: 1)
        }
    }
}
