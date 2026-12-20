import Foundation
import Metal
import simd

/// 3D LUT 解析与纹理生成工具
/// 支持标准 `.cube` 格式（如 DaVinci Resolve / Lightroom 导出的 32x32x32 或 64x64x64 LUT）
enum CubeLUTParser {

    enum ParseError: Error, LocalizedError {
        case invalidFileEncoding
        case missingLUTSize
        case invalidDataCount(expected: Int, actual: Int)
        case textureCreationFailed

        var errorDescription: String? {
            switch self {
            case .invalidFileEncoding: return "无法以 UTF-8 读取 .cube 文件"
            case .missingLUTSize: return "未找到 LUT_3D_SIZE 字段"
            case .invalidDataCount(let expected, let actual):
                return "LUT 数据行数不匹配，期望 \(expected)，实际 \(actual)"
            case .textureCreationFailed: return "创建 Metal 3D 纹理失败"
            }
        }
    }

    /// 从 Bundle 中的 .cube 文件加载并生成 Metal 3D 纹理
    static func loadTexture(named fileName: String, device: MTLDevice) throws -> MTLTexture {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: "cube") else {
            throw NSError(domain: "CubeLUTParser", code: 404, userInfo: [
                NSLocalizedDescriptionKey: "Bundle 中找不到 \(fileName).cube"
            ])
        }
        let content = try String(contentsOf: url, encoding: .utf8)
        return try parse(cubeContent: content, device: device)
    }

    /// 解析 .cube 文本内容并上传为 rgba8Unorm 3D 纹理（兼容真机与模拟器硬件三线性插值）
    static func parse(cubeContent: String, device: MTLDevice) throws -> MTLTexture {
        var size: Int = 0
        var domainMin = SIMD3<Float>(0, 0, 0)
        var domainMax = SIMD3<Float>(1, 1, 1)
        var rgbValues: [SIMD3<Float>] = []

        let lines = cubeContent.components(separatedBy: .newlines)
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }

            if line.hasPrefix("LUT_3D_SIZE") {
                let parts = line.split(whereSeparator: { $0.isWhitespace })
                if parts.count >= 2, let parsedSize = Int(parts[1]) {
                    size = parsedSize
                    rgbValues.reserveCapacity(size * size * size)
                }
                continue
            }

            if line.hasPrefix("DOMAIN_MIN") {
                let parts = line.split(whereSeparator: { $0.isWhitespace }).compactMap { Float($0) }
                if parts.count == 3 {
                    domainMin = SIMD3<Float>(parts[0], parts[1], parts[2])
                }
                continue
            }

            if line.hasPrefix("DOMAIN_MAX") {
                let parts = line.split(whereSeparator: { $0.isWhitespace }).compactMap { Float($0) }
                if parts.count == 3 {
                    domainMax = SIMD3<Float>(parts[0], parts[1], parts[2])
                }
                continue
            }

            // 跳过 TITLE 或其他元数据行
            if line.hasPrefix("TITLE") || line.hasPrefix("LUT_1D_SIZE") { continue }

            let components = line.split(whereSeparator: { $0.isWhitespace })
            if components.count >= 3,
               let r = Float(components[0]),
               let g = Float(components[1]),
               let b = Float(components[2]) {
                rgbValues.append(SIMD3<Float>(r, g, b))
            }
        }

        guard size > 0 else { throw ParseError.missingLUTSize }
        let expectedCount = size * size * size
        guard rgbValues.count == expectedCount else {
            throw ParseError.invalidDataCount(expected: expectedCount, actual: rgbValues.count)
        }

        // .cube 格式的数据顺序为：R 变化最快，其次 G，最后 B（与 Metal 3D 纹理 X/Y/Z 内存布局一致）
        let range = domainMax - domainMin
        var rgbaBytes = [UInt8](repeating: 255, count: expectedCount * 4)

        for i in 0..<expectedCount {
            let normalized = (rgbValues[i] - domainMin) / range
            let clamped = simd_clamp(normalized, SIMD3<Float>(repeating: 0), SIMD3<Float>(repeating: 1))
            let base = i * 4
            rgbaBytes[base]     = UInt8((clamped.x * 255.0).rounded())
            rgbaBytes[base + 1] = UInt8((clamped.y * 255.0).rounded())
            rgbaBytes[base + 2] = UInt8((clamped.z * 255.0).rounded())
            rgbaBytes[base + 3] = 255
        }

        return try make3DTexture(size: size, rgbaBytes: rgbaBytes, device: device)
    }

    /// 生成一个恒等（无偏色）3D LUT，便于在没有 .cube 文件时验证管线是否跑通
    static func makeIdentityTexture(size: Int = 32, device: MTLDevice) throws -> MTLTexture {
        var rgbaBytes = [UInt8](repeating: 255, count: size * size * size * 4)
        let denom = Float(max(size - 1, 1))
        var offset = 0

        for b in 0..<size {
            for g in 0..<size {
                for r in 0..<size {
                    rgbaBytes[offset]     = UInt8((Float(r) / denom * 255.0).rounded())
                    rgbaBytes[offset + 1] = UInt8((Float(g) / denom * 255.0).rounded())
                    rgbaBytes[offset + 2] = UInt8((Float(b) / denom * 255.0).rounded())
                    rgbaBytes[offset + 3] = 255
                    offset += 4
                }
            }
        }
        return try make3DTexture(size: size, rgbaBytes: rgbaBytes, device: device)
    }

    private static func make3DTexture(size: Int, rgbaBytes: [UInt8], device: MTLDevice) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type3D
        descriptor.pixelFormat = .rgba8Unorm
        descriptor.width = size
        descriptor.height = size
        descriptor.depth = size
        descriptor.usage = [.shaderRead]

        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw ParseError.textureCreationFailed
        }

        let region = MTLRegionMake3D(0, 0, 0, size, size, size)
        rgbaBytes.withUnsafeBytes { ptr in
            guard let baseAddress = ptr.baseAddress else { return }
            texture.replace(
                region: region,
                mipmapLevel: 0,
                slice: 0,
                withBytes: baseAddress,
                bytesPerRow: size * 4,
                bytesPerImage: size * size * 4
            )
        }
        return texture
    }
}
