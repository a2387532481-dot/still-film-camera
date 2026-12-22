import UIKit

/// Renders distinct miniature hardware icons for each bundled camera preset.
enum CameraGlyphRenderer {
    static func image(for presetId: String, size: CGSize = CGSize(width: 62, height: 44)) -> UIImage {
        let resourceName = "cam_\(presetId.replacingOccurrences(of: "-", with: "_"))"
        if let bundled = loadBundledIcon(named: resourceName) {
            return renderAspectFit(bundled, into: size)
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreen.main.scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let scaleX = size.width / 58.0
            let scaleY = size.height / 40.0
            cg.scaleBy(x: scaleX, y: scaleY)
            switch presetId {
            case "fuji-nc": drawFujiNC()
            case "d-classic": drawDClassic()
            case "ccd-r": drawCCDR()
            case "135-half": draw135Half()
            case "gr3-neg": drawGR3Neg()
            case "lumix-l": drawLumixL()
            case "inst-p": drawInstP()
            default: drawCPM35()
            }
        }
    }

    private static func loadBundledIcon(named name: String) -> UIImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png")
            ?? Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "CameraIcons"),
           let image = UIImage(contentsOfFile: url.path) {
            return image
        }
        return UIImage(named: name)
    }

    private static func renderAspectFit(_ source: UIImage, into size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreen.main.scale
        format.opaque = false
        let scale = min(size.width / max(1, source.size.width), size.height / max(1, source.size.height))
        let drawSize = CGSize(width: source.size.width * scale, height: source.size.height * scale)
        let origin = CGPoint(x: (size.width - drawSize.width) * 0.5, y: (size.height - drawSize.height) * 0.5)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            source.draw(in: CGRect(origin: origin, size: drawSize))
        }
    }

    private static func drawLens(center: CGPoint, radius: CGFloat, ringColor: UIColor, glassTint: UIColor) {
        let outer = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        UIColor(white: 0.16, alpha: 1).setFill()
        UIBezierPath(ovalIn: outer).fill()
        ringColor.setStroke()
        let ringPath = UIBezierPath(ovalIn: outer.insetBy(dx: 0.8, dy: 0.8))
        ringPath.lineWidth = 1.7
        ringPath.stroke()

        let mid = outer.insetBy(dx: radius * 0.24, dy: radius * 0.24)
        UIColor(white: 0.08, alpha: 1).setFill()
        UIBezierPath(ovalIn: mid).fill()
        UIColor(white: 0.42, alpha: 1).setStroke()
        let midStroke = UIBezierPath(ovalIn: mid)
        midStroke.lineWidth = 0.8
        midStroke.stroke()

        let glass = outer.insetBy(dx: radius * 0.44, dy: radius * 0.44)
        glassTint.setFill()
        UIBezierPath(ovalIn: glass).fill()

        let glare = CGRect(x: glass.minX + glass.width * 0.18, y: glass.minY + glass.height * 0.16, width: glass.width * 0.34, height: glass.height * 0.22)
        UIColor(white: 1, alpha: 0.48).setFill()
        UIBezierPath(ovalIn: glare).fill()
    }

    /// CPM35: classic rounded matte dark compact with silver top plate and upper-right viewfinder.
    private static func drawCPM35() {
        let body = UIBezierPath(roundedRect: CGRect(x: 4, y: 8, width: 50, height: 28), cornerRadius: 7)
        UIColor(red: 0.18, green: 0.19, blue: 0.20, alpha: 1).setFill(); body.fill()
        UIColor(white: 0.72, alpha: 1).setStroke(); body.lineWidth = 1.1; body.stroke()

        let topPlate = UIBezierPath(roundedRect: CGRect(x: 5, y: 8, width: 48, height: 7), byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 6, height: 6))
        UIColor(white: 0.76, alpha: 1).setFill(); topPlate.fill()

        UIColor(red: 0.11, green: 0.15, blue: 0.18, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 41, y: 10, width: 8, height: 5), cornerRadius: 1.5).fill()
        UIColor(red: 0.90, green: 0.78, blue: 0.56, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 9, y: 10, width: 7, height: 4), cornerRadius: 1).fill()

        drawLens(center: CGPoint(x: 29, y: 24), radius: 10.2, ringColor: UIColor(white: 0.78, alpha: 1), glassTint: UIColor(red: 0.15, green: 0.29, blue: 0.34, alpha: 1))

        UIColor(red: 0.88, green: 0.28, blue: 0.20, alpha: 1).setFill()
        UIBezierPath(ovalIn: CGRect(x: 45, y: 18, width: 3.5, height: 3.5)).fill()
    }

    /// Fuji NC: silver-black rangefinder with vertical leather stripe and raised round shutter dial.
    private static func drawFujiNC() {
        UIColor(white: 0.88, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 11, y: 4, width: 7, height: 4.5), cornerRadius: 1.5).fill()
        UIColor(red: 0.86, green: 0.28, blue: 0.20, alpha: 1).setFill()
        UIBezierPath(ovalIn: CGRect(x: 12.8, y: 2.2, width: 3.4, height: 3.4)).fill()

        let body = UIBezierPath(roundedRect: CGRect(x: 4, y: 8, width: 50, height: 28), cornerRadius: 5)
        UIColor(white: 0.18, alpha: 1).setFill(); body.fill()
        UIColor(white: 0.86, alpha: 1).setStroke(); body.lineWidth = 1.1; body.stroke()

        let topPlate = UIBezierPath(roundedRect: CGRect(x: 5, y: 8, width: 48, height: 8.5), byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 4.5, height: 4.5))
        UIColor(white: 0.86, alpha: 1).setFill(); topPlate.fill()

        // Vertical grip ribs on left side.
        UIColor(white: 0.30, alpha: 1).setFill()
        for x in stride(from: 8.0, through: 14.0, by: 3.0) {
            UIBezierPath(roundedRect: CGRect(x: x, y: 19, width: 1.4, height: 13), cornerRadius: 0.7).fill()
        }

        UIColor(red: 0.12, green: 0.16, blue: 0.20, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 41, y: 10, width: 8, height: 5), cornerRadius: 1.2).fill()

        drawLens(center: CGPoint(x: 31, y: 25), radius: 9.8, ringColor: UIColor(white: 0.88, alpha: 1), glassTint: UIColor(red: 0.18, green: 0.34, blue: 0.36, alpha: 1))
    }

    /// D Classic: warm vintage boxy rangefinder / dual-window square aesthetic.
    private static func drawDClassic() {
        let body = UIBezierPath(roundedRect: CGRect(x: 7, y: 6, width: 44, height: 30), cornerRadius: 4)
        UIColor(red: 0.42, green: 0.29, blue: 0.20, alpha: 1).setFill(); body.fill()
        UIColor(red: 0.78, green: 0.61, blue: 0.40, alpha: 1).setStroke(); body.lineWidth = 1.2; body.stroke()

        let topPlate = UIBezierPath(roundedRect: CGRect(x: 8, y: 6, width: 42, height: 8), byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 3.5, height: 3.5))
        UIColor(red: 0.76, green: 0.60, blue: 0.40, alpha: 1).setFill(); topPlate.fill()

        // Dual rangefinder windows.
        UIColor(white: 0.14, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 12, y: 8, width: 6, height: 4.5), cornerRadius: 1).fill()
        UIBezierPath(roundedRect: CGRect(x: 21, y: 8.5, width: 4, height: 3.5), cornerRadius: 1).fill()

        // Secondary small optical window + main lens.
        drawLens(center: CGPoint(x: 29, y: 24.5), radius: 9.6, ringColor: UIColor(red: 0.82, green: 0.68, blue: 0.48, alpha: 1), glassTint: UIColor(red: 0.25, green: 0.24, blue: 0.22, alpha: 1))
        UIColor(red: 0.85, green: 0.72, blue: 0.50, alpha: 1).setFill()
        UIBezierPath(ovalIn: CGRect(x: 41.5, y: 18, width: 4.5, height: 4.5)).fill()
    }

    /// CCD-R: slim metallic silver digital compact with upper-right circular flash and square lens bezel.
    private static func drawCCDR() {
        let body = UIBezierPath(roundedRect: CGRect(x: 4, y: 10, width: 50, height: 24), cornerRadius: 5)
        UIColor(red: 0.66, green: 0.71, blue: 0.75, alpha: 1).setFill(); body.fill()
        UIColor(white: 0.90, alpha: 1).setStroke(); body.lineWidth = 1.1; body.stroke()

        // Brushed metallic band.
        UIColor(red: 0.50, green: 0.55, blue: 0.59, alpha: 1).setFill()
        UIBezierPath(rect: CGRect(x: 5, y: 18, width: 48, height: 8)).fill()

        // Upper-right round flash.
        UIColor(red: 0.96, green: 0.94, blue: 0.84, alpha: 1).setFill()
        UIBezierPath(ovalIn: CGRect(x: 43, y: 12.5, width: 5.5, height: 5.5)).fill()

        // Square metallic lens surround.
        let bezel = UIBezierPath(roundedRect: CGRect(x: 20, y: 13, width: 18, height: 18), cornerRadius: 3.5)
        UIColor(white: 0.22, alpha: 1).setFill(); bezel.fill()
        UIColor(white: 0.88, alpha: 1).setStroke(); bezel.lineWidth = 1.2; bezel.stroke()
        drawLens(center: CGPoint(x: 29, y: 22), radius: 7.2, ringColor: UIColor(red: 0.54, green: 0.76, blue: 0.90, alpha: 1), glassTint: UIColor(red: 0.16, green: 0.34, blue: 0.48, alpha: 1))
    }

    /// 135 Half: elongated olive-green half-frame body with crisp vertical half-frame divider line.
    private static func draw135Half() {
        let body = UIBezierPath(roundedRect: CGRect(x: 2, y: 9, width: 54, height: 25), cornerRadius: 4)
        UIColor(red: 0.34, green: 0.37, blue: 0.25, alpha: 1).setFill(); body.fill()
        UIColor(red: 0.67, green: 0.69, blue: 0.52, alpha: 1).setStroke(); body.lineWidth = 1.1; body.stroke()

        let topPlate = UIBezierPath(roundedRect: CGRect(x: 3, y: 9, width: 52, height: 6), byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 3.5, height: 3.5))
        UIColor(red: 0.66, green: 0.68, blue: 0.52, alpha: 1).setFill(); topPlate.fill()

        // Vertical half-frame split line.
        UIColor(red: 0.88, green: 0.86, blue: 0.72, alpha: 0.78).setFill()
        UIBezierPath(rect: CGRect(x: 35.5, y: 16, width: 1.3, height: 17)).fill()

        // Half-frame badge dot on right panel.
        UIColor(red: 0.90, green: 0.44, blue: 0.20, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 42, y: 19, width: 8, height: 5), cornerRadius: 1.5).fill()

        drawLens(center: CGPoint(x: 20, y: 23), radius: 8.6, ringColor: UIColor(red: 0.76, green: 0.77, blue: 0.62, alpha: 1), glassTint: UIColor(red: 0.24, green: 0.21, blue: 0.16, alpha: 1))
    }

    /// GR3 Neg: minimalist matte charcoal flat street camera with signature blue lens ring.
    private static func drawGR3Neg() {
        // Minimal top hotshoe.
        UIColor(white: 0.26, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 23, y: 5.5, width: 12, height: 3.5), cornerRadius: 1).fill()

        let body = UIBezierPath(roundedRect: CGRect(x: 4, y: 9, width: 50, height: 27), cornerRadius: 4.5)
        UIColor(red: 0.13, green: 0.14, blue: 0.16, alpha: 1).setFill(); body.fill()
        UIColor(white: 0.34, alpha: 1).setStroke(); body.lineWidth = 1.1; body.stroke()

        // Subtle right-side matte grip edge.
        UIColor(white: 0.20, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 6, y: 12, width: 6, height: 21), cornerRadius: 2).fill()

        // Signature GR blue ring around large centered lens.
        drawLens(
            center: CGPoint(x: 30, y: 22.5),
            radius: 10.6,
            ringColor: UIColor(red: 0.20, green: 0.50, blue: 0.96, alpha: 1),
            glassTint: UIColor(red: 0.11, green: 0.20, blue: 0.30, alpha: 1)
        )
    }

    /// Lumix L: rounded black-silver mirrorless body with central EVF viewfinder hump and red badge dot.
    private static func drawLumixL() {
        // Central EVF prism hump.
        let hump = UIBezierPath(roundedRect: CGRect(x: 19, y: 3.5, width: 20, height: 9), cornerRadius: 4)
        UIColor(white: 0.20, alpha: 1).setFill(); hump.fill()
        UIColor(white: 0.72, alpha: 1).setStroke(); hump.lineWidth = 1.0; hump.stroke()

        let body = UIBezierPath(roundedRect: CGRect(x: 4, y: 9.5, width: 50, height: 26.5), cornerRadius: 6.5)
        UIColor(red: 0.14, green: 0.15, blue: 0.17, alpha: 1).setFill(); body.fill()
        UIColor(white: 0.68, alpha: 1).setStroke(); body.lineWidth = 1.1; body.stroke()

        // Silver shoulder strip.
        UIColor(white: 0.74, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 5, y: 9.5, width: 48, height: 5.5), byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 5.5, height: 5.5)).fill()

        drawLens(center: CGPoint(x: 29, y: 23.5), radius: 10.4, ringColor: UIColor(white: 0.80, alpha: 1), glassTint: UIColor(red: 0.14, green: 0.27, blue: 0.30, alpha: 1))

        // Iconic red accent dot.
        UIColor(red: 0.88, green: 0.18, blue: 0.18, alpha: 1).setFill()
        UIBezierPath(ovalIn: CGRect(x: 43, y: 17.5, width: 4.2, height: 4.2)).fill()
    }

    /// Inst P: rounded cream-white instant camera box with top film slot, offset big dark lens, and coral shutter dot.
    private static func drawInstP() {
        let body = UIBezierPath(roundedRect: CGRect(x: 11, y: 3.5, width: 36, height: 33), cornerRadius: 8.5)
        UIColor(red: 0.96, green: 0.95, blue: 0.92, alpha: 1).setFill(); body.fill()
        UIColor(white: 0.78, alpha: 1).setStroke(); body.lineWidth = 1.1; body.stroke()

        // Horizontal film ejection slot near top.
        UIColor(white: 0.20, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 18, y: 6.5, width: 22, height: 2.2), cornerRadius: 1.1).fill()

        // Small flash + viewfinder windows.
        UIColor(white: 0.25, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 38, y: 11, width: 5, height: 4.5), cornerRadius: 1.5).fill()
        UIColor(red: 0.90, green: 0.34, blue: 0.22, alpha: 1).setFill()
        UIBezierPath(ovalIn: CGRect(x: 14.5, y: 17.5, width: 5.2, height: 5.2)).fill()

        // Offset chunky black lens.
        drawLens(center: CGPoint(x: 31.5, y: 23), radius: 9.2, ringColor: UIColor(white: 0.84, alpha: 1), glassTint: UIColor(red: 0.14, green: 0.18, blue: 0.20, alpha: 1))
    }
}

/// Dazz-inspired pure-black 4x2 icon grid camera selector sheet.
final class CameraPickerViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let presets: [CameraPreset]
    private var selectedIndex: Int
    private let onSelect: (Int) -> Void

    private let dimView = UIView()
    private let sheetView = UIView()
    private let summaryLabel = UILabel()
    private let collectionView: UICollectionView
    private let closeButton = UIButton(type: .system)
    private let selectionFeedback = UISelectionFeedbackGenerator()
    private var sheetBottomConstraint: NSLayoutConstraint?

    init(presets: [CameraPreset], selectedIndex: Int, onSelect: @escaping (Int) -> Void) {
        self.presets = presets
        self.selectedIndex = selectedIndex
        self.onSelect = onSelect
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 22
        self.collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        selectionFeedback.prepare()

        dimView.translatesAutoresizingMaskIntoConstraints = false
        dimView.backgroundColor = UIColor.black.withAlphaComponent(0.76)
        dimView.alpha = 0
        dimView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(didTapClose)))
        view.addSubview(dimView)

        sheetView.translatesAutoresizingMaskIntoConstraints = false
        sheetView.backgroundColor = .black
        sheetView.layer.cornerRadius = 26
        sheetView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        sheetView.layer.borderWidth = 0.6
        sheetView.layer.borderColor = UIColor(white: 0.16, alpha: 1).cgColor
        view.addSubview(sheetView)

        let handle = UIView()
        handle.translatesAutoresizingMaskIntoConstraints = false
        handle.backgroundColor = UIColor(white: 0.28, alpha: 1)
        handle.layer.cornerRadius = 2
        sheetView.addSubview(handle)

        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        summaryLabel.font = .systemFont(ofSize: 13, weight: .medium)
        summaryLabel.textColor = UIColor(white: 0.66, alpha: 1)
        summaryLabel.textAlignment = .center
        sheetView.addSubview(summaryLabel)
        refreshSummary()

        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.showsVerticalScrollIndicator = false
        collectionView.register(CameraGridCell.self, forCellWithReuseIdentifier: CameraGridCell.reuseIdentifier)
        sheetView.addSubview(collectionView)

        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.setImage(
            UIImage(systemName: "chevron.down", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)),
            for: .normal
        )
        closeButton.tintColor = .white
        closeButton.backgroundColor = UIColor(white: 0.14, alpha: 1)
        closeButton.layer.cornerRadius = 22
        closeButton.accessibilityLabel = "收起相机选择"
        closeButton.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)
        sheetView.addSubview(closeButton)

        let bottomConstraint = sheetView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: 380)
        sheetBottomConstraint = bottomConstraint
        NSLayoutConstraint.activate([
            dimView.topAnchor.constraint(equalTo: view.topAnchor),
            dimView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            dimView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            sheetView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sheetView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomConstraint,

            handle.topAnchor.constraint(equalTo: sheetView.topAnchor, constant: 10),
            handle.centerXAnchor.constraint(equalTo: sheetView.centerXAnchor),
            handle.widthAnchor.constraint(equalToConstant: 34),
            handle.heightAnchor.constraint(equalToConstant: 4),

            summaryLabel.topAnchor.constraint(equalTo: handle.bottomAnchor, constant: 16),
            summaryLabel.leadingAnchor.constraint(equalTo: sheetView.leadingAnchor, constant: 20),
            summaryLabel.trailingAnchor.constraint(equalTo: sheetView.trailingAnchor, constant: -20),

            collectionView.topAnchor.constraint(equalTo: summaryLabel.bottomAnchor, constant: 22),
            collectionView.leadingAnchor.constraint(equalTo: sheetView.safeAreaLayoutGuide.leadingAnchor, constant: 14),
            collectionView.trailingAnchor.constraint(equalTo: sheetView.safeAreaLayoutGuide.trailingAnchor, constant: -14),
            collectionView.heightAnchor.constraint(equalToConstant: 210),

            closeButton.topAnchor.constraint(equalTo: collectionView.bottomAnchor, constant: 16),
            closeButton.centerXAnchor.constraint(equalTo: sheetView.centerXAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 44),
            closeButton.heightAnchor.constraint(equalToConstant: 44),
            closeButton.bottomAnchor.constraint(equalTo: sheetView.safeAreaLayoutGuide.bottomAnchor, constant: -14)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        sheetBottomConstraint?.constant = 0
        UIView.animate(withDuration: 0.28, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0.4, options: .curveEaseOut) {
            self.dimView.alpha = 1
            self.view.layoutIfNeeded()
        }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { _ in
            self.collectionView.collectionViewLayout.invalidateLayout()
        })
    }

    private func refreshSummary() {
        guard presets.indices.contains(selectedIndex) else { return }
        let preset = presets[selectedIndex]
        summaryLabel.text = "\(preset.name) · \(preset.subtitle)"
    }

    @objc private func didTapClose() {
        dismissSheet()
    }

    private func dismissSheet() {
        sheetBottomConstraint?.constant = 380
        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseIn, animations: {
            self.dimView.alpha = 0
            self.view.layoutIfNeeded()
        }) { _ in
            self.dismiss(animated: false)
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        presets.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: CameraGridCell.reuseIdentifier, for: indexPath) as? CameraGridCell else {
            return UICollectionViewCell()
        }
        let preset = presets[indexPath.item]
        cell.configure(preset: preset, selected: indexPath.item == selectedIndex)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let columns: CGFloat = 4
        let spacing: CGFloat = 8
        let width = floor((collectionView.bounds.width - spacing * (columns - 1)) / columns)
        return CGSize(width: max(68, width), height: 88)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        selectedIndex = indexPath.item
        selectionFeedback.selectionChanged()
        refreshSummary()
        collectionView.reloadData()
        onSelect(indexPath.item)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.dismissSheet()
        }
    }
}

private final class CameraGridCell: UICollectionViewCell {
    static let reuseIdentifier = "CameraGridCell"

    private let iconView = UIImageView()
    private let pillView = UIView()
    private let nameLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        contentView.addSubview(iconView)

        pillView.translatesAutoresizingMaskIntoConstraints = false
        pillView.layer.cornerRadius = 11
        pillView.layer.borderWidth = 0.8
        contentView.addSubview(pillView)

        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        nameLabel.textAlignment = .center
        pillView.addSubview(nameLabel)

        NSLayoutConstraint.activate([
            iconView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            iconView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 60),
            iconView.heightAnchor.constraint(equalToConstant: 42),

            pillView.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 10),
            pillView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            pillView.heightAnchor.constraint(equalToConstant: 22),
            pillView.widthAnchor.constraint(lessThanOrEqualTo: contentView.widthAnchor),

            nameLabel.leadingAnchor.constraint(equalTo: pillView.leadingAnchor, constant: 8),
            nameLabel.trailingAnchor.constraint(equalTo: pillView.trailingAnchor, constant: -8),
            nameLabel.centerYAnchor.constraint(equalTo: pillView.centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(preset: CameraPreset, selected: Bool) {
        iconView.image = CameraGlyphRenderer.image(for: preset.id, size: CGSize(width: 60, height: 42))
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
        isAccessibilityElement = true
        accessibilityLabel = "\(preset.name)，\(preset.subtitle)"
        accessibilityTraits = selected ? [.button, .selected] : [.button]
    }
}
