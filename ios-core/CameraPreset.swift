import Foundation

/// A camera look that can be bundled as JSON or selected from the built-in collection.
struct CameraPreset: Codable, Equatable, Identifiable {
    enum AspectRatio: String, Codable, CaseIterable {
        case fourByThree = "4:3"
        case oneByOne = "1:1"
        case threeByTwo = "3:2"
        case sixteenByNine = "16:9"

        /// Conventional landscape width / height.
        var widthToHeight: Double {
            switch self {
            case .fourByThree: return 4.0 / 3.0
            case .oneByOne: return 1.0
            case .threeByTwo: return 3.0 / 2.0
            case .sixteenByNine: return 16.0 / 9.0
            }
        }

        /// Portrait width / height for the independently selected frame.
        var portraitWidthToHeight: Double { 1.0 / widthToHeight }
    }

    let id: String
    let name: String
    let subtitle: String
    /// A bundle resource name, with or without the .cube extension.
    let lutFileName: String
    let lutIntensity: Float
    let grainIntensity: Float
    let halationIntensity: Float
    let lightLeakIntensity: Float
    /// Normalized strength; the shader limits the channel displacement to a subtle fringe.
    let chromaticAberration: Float
    let vignetteStrength: Float
    let exposureOffset: Float
    let aspectRatio: AspectRatio
    let supportsDateStamp: Bool
    let hasInstantFrame: Bool

    static let builtIn: [CameraPreset] = [
        CameraPreset(
            id: "cpm35", name: "CPM35", subtitle: "暖调日常 35mm",
            lutFileName: "CPM35.cube", lutIntensity: 1.0, grainIntensity: 0.065,
            halationIntensity: 0.32, lightLeakIntensity: 0.12, chromaticAberration: 0.16,
            vignetteStrength: 0.36, exposureOffset: 0.10,
            aspectRatio: .fourByThree, supportsDateStamp: true, hasInstantFrame: false
        ),
        CameraPreset(
            id: "fuji-nc", name: "Fuji NC", subtitle: "经典负片胶片",
            lutFileName: "FujiNC.cube", lutIntensity: 0.96, grainIntensity: 0.068,
            halationIntensity: 0.30, lightLeakIntensity: 0.02, chromaticAberration: 0.08,
            vignetteStrength: 0.34, exposureOffset: -0.08,
            aspectRatio: .fourByThree, supportsDateStamp: true, hasInstantFrame: false
        ),
        CameraPreset(
            id: "d-classic", name: "D Classic", subtitle: "柔和怀旧方画幅",
            lutFileName: "DClassic.cube", lutIntensity: 0.85, grainIntensity: 0.045,
            halationIntensity: 0.20, lightLeakIntensity: 0.06, chromaticAberration: 0.10,
            vignetteStrength: 0.28, exposureOffset: 0.05,
            aspectRatio: .oneByOne, supportsDateStamp: true, hasInstantFrame: false
        ),
        CameraPreset(
            id: "ccd-r", name: "CCD-R", subtitle: "清透便携数码",
            lutFileName: "CCD-R.cube", lutIntensity: 0.90, grainIntensity: 0.018,
            halationIntensity: 0.04, lightLeakIntensity: 0.0, chromaticAberration: 0.30,
            vignetteStrength: 0.15, exposureOffset: 0.08,
            aspectRatio: .fourByThree, supportsDateStamp: false, hasInstantFrame: false
        ),
        CameraPreset(
            id: "135-half", name: "135 Half", subtitle: "复古高颗粒半格",
            lutFileName: "135Half.cube", lutIntensity: 0.95, grainIntensity: 0.10,
            halationIntensity: 0.38, lightLeakIntensity: 0.24, chromaticAberration: 0.22,
            vignetteStrength: 0.42, exposureOffset: 0.15,
            aspectRatio: .threeByTwo, supportsDateStamp: true, hasInstantFrame: false
        ),
        CameraPreset(
            id: "gr3-neg", name: "GR3 Neg", subtitle: "理光街拍负片",
            lutFileName: "GR3Neg.cube", lutIntensity: 0.96, grainIntensity: 0.018,
            halationIntensity: 0.10, lightLeakIntensity: 0.0, chromaticAberration: 0.06,
            vignetteStrength: 0.34, exposureOffset: -0.04,
            aspectRatio: .fourByThree, supportsDateStamp: true, hasInstantFrame: false
        ),
        CameraPreset(
            id: "lumix-l", name: "Lumix L", subtitle: "松下电影色彩",
            lutFileName: "LumixL.cube", lutIntensity: 0.95, grainIntensity: 0.014,
            halationIntensity: 0.12, lightLeakIntensity: 0.0, chromaticAberration: 0.04,
            vignetteStrength: 0.10, exposureOffset: 0.04,
            aspectRatio: .sixteenByNine, supportsDateStamp: false, hasInstantFrame: false
        ),
        CameraPreset(
            id: "inst-p", name: "Inst P", subtitle: "一次成像相纸",
            lutFileName: "InstP.cube", lutIntensity: 0.96, grainIntensity: 0.048,
            halationIntensity: 0.14, lightLeakIntensity: 0.04, chromaticAberration: 0.12,
            vignetteStrength: 0.35, exposureOffset: 0.02,
            aspectRatio: .fourByThree, supportsDateStamp: true, hasInstantFrame: true
        )
    ]

    /// Missing, malformed, empty, or invalid catalogs use the complete built-in collection.
    static func load(from bundle: Bundle = .main, named resourceName: String = "presets") -> [CameraPreset] {
        let name = (resourceName as NSString).pathExtension.lowercased() == "json"
            ? (resourceName as NSString).deletingPathExtension : resourceName
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            return builtIn
        }
        do {
            return try decode(from: Data(contentsOf: url))
        } catch {
            print("Unable to load camera presets; using built-in looks: \(error)")
            return builtIn
        }
    }

    /// Kept separate from bundle lookup so a catalog can also be loaded from downloaded data.
    static func decode(from data: Data) throws -> [CameraPreset] {
        let presets = try JSONDecoder().decode([CameraPreset].self, from: data)
        guard !presets.isEmpty,
              Set(presets.map { $0.id }).count == presets.count,
              presets.allSatisfy({ $0.isValid }) else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: [], debugDescription: "Presets need unique IDs, names, and valid effect ranges."
            ))
        }
        return presets
    }

    private var isValid: Bool {
        !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (0...1).contains(lutIntensity)
            && (0...0.15).contains(grainIntensity)
            && (0...1).contains(halationIntensity)
            && (0...1).contains(lightLeakIntensity)
            && (0...1).contains(chromaticAberration)
            && (0...1).contains(vignetteStrength)
            && (-1...1).contains(exposureOffset)
    }
}
