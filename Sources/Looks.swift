import CoreImage
import CoreImage.CIFilterBuiltins

/// Renk profilleri. Bunlar ilgili makinelerin havasından esinlenen yaklaşık ayarlardır;
/// üreticilerin gerçek renk bilimi değildir.
enum Look: String, CaseIterable, Identifiable {
    case natural, canon, nikon, lumix, compact, cinema, mono
    var id: String { rawValue }

    var title: String {
        switch self {
        case .natural: return "Doğal"
        case .canon: return "Canon tarzı"
        case .nikon: return "Nikon tarzı"
        case .lumix: return "Lumix GX"
        case .compact: return "G7X"
        case .cinema: return "Sinema"
        case .mono: return "S/B"
        }
    }

    var grain: Float {
        switch self {
        case .lumix: return 0.10
        case .compact: return 0.06
        case .cinema: return 0.12
        case .mono: return 0.16
        default: return 0
        }
    }

    var vignette: Float {
        switch self {
        case .cinema: return 0.40
        case .lumix, .mono: return 0.28
        case .compact: return 0.18
        default: return 0.10
        }
    }

    // MARK: - Renk dönüşümü (0...1, ekran gamasında)

    private func map(_ input: SIMD3<Float>) -> SIMD3<Float> {
        var c = input
        switch self {
        case .natural:
            c = sCurve(c, 0.12)
        case .canon:
            // Sıcak, yumuşak ten tonları.
            c = gamma(c, 0.96)
            c = sCurve(c, 0.18)
            c = saturate(c, 1.07)
            c = tone(c, shadows: [0.006, -0.002, 0.000], highlights: [0.022, 0.004, -0.018])
        case .nikon:
            // Nötr-serin, derin kontrast, canlı yeşil ve mavi.
            c = sCurve(c, 0.30)
            c = saturate(c, 1.10)
            c = tone(c, shadows: [-0.006, 0.002, 0.010], highlights: [0.000, 0.004, -0.004])
        case .lumix:
            // Soluk siyahlar, sakin renkler.
            c = sCurve(c, 0.16)
            c = saturate(c, 0.90)
            c = lift(c, 0.035)
            c = tone(c, shadows: [-0.010, 0.012, 0.004], highlights: [0.016, 0.006, -0.014])
        case .compact:
            // Parlak, sıcak, hafif pembe kompakt makine havası.
            c = gamma(c, 0.90)
            c = sCurve(c, 0.20)
            c = saturate(c, 1.04)
            c = lift(c, 0.018)
            c = tone(c, shadows: [0.010, -0.002, 0.006], highlights: [0.024, -0.002, -0.012])
        case .cinema:
            // Turkuaz gölgeler, turuncu ışıklar.
            c = sCurve(c, 0.26)
            c = saturate(c, 0.92)
            c = lift(c, 0.020)
            c = tone(c, shadows: [-0.040, 0.012, 0.042], highlights: [0.044, 0.010, -0.040])
        case .mono:
            let y = c.x * 0.30 + c.y * 0.60 + c.z * 0.10
            c = sCurve(SIMD3<Float>(repeating: y), 0.40)
        }
        return c.clamped(lowerBound: SIMD3<Float>(repeating: 0), upperBound: SIMD3<Float>(repeating: 1))
    }

    private func sCurve(_ c: SIMD3<Float>, _ amount: Float) -> SIMD3<Float> {
        let s = c * c * (SIMD3<Float>(repeating: 3) - 2 * c)
        return c + (s - c) * amount
    }

    private func gamma(_ c: SIMD3<Float>, _ g: Float) -> SIMD3<Float> {
        SIMD3<Float>(powf(c.x, g), powf(c.y, g), powf(c.z, g))
    }

    private func luma(_ c: SIMD3<Float>) -> Float {
        c.x * 0.2290 + c.y * 0.6917 + c.z * 0.0793
    }

    private func saturate(_ c: SIMD3<Float>, _ amount: Float) -> SIMD3<Float> {
        let y = SIMD3<Float>(repeating: luma(c))
        return y + (c - y) * amount
    }

    private func lift(_ c: SIMD3<Float>, _ amount: Float) -> SIMD3<Float> {
        c * (1 - amount) + SIMD3<Float>(repeating: amount)
    }

    /// Gölge ve ışıklara ayrı renk kayması; saf siyah ve saf beyaz korunur.
    private func tone(_ c: SIMD3<Float>, shadows: SIMD3<Float>, highlights: SIMD3<Float>) -> SIMD3<Float> {
        let y = min(max(luma(c), 0), 1)
        let shadowWeight = (1 - y) * (1 - y) * min(y * 6, 1)
        let highlightWeight = y * y * min((1 - y) * 6, 1)
        return c + shadows * (shadowWeight * 1.6) + highlights * (highlightWeight * 1.6)
    }

    // MARK: - Uygulama

    private static let cubeSize = 33

    private func cubeData() -> Data {
        let n = Self.cubeSize
        var values: [Float] = []
        values.reserveCapacity(n * n * n * 4)
        let step = 1 / Float(n - 1)
        for b in 0..<n {
            for g in 0..<n {
                for r in 0..<n {
                    let out = map(SIMD3<Float>(Float(r), Float(g), Float(b)) * step)
                    values.append(contentsOf: [out.x, out.y, out.z, 1])
                }
            }
        }
        return values.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    func applyColor(to image: CIImage) -> CIImage {
        let filter = CIFilter.colorCubeWithColorSpace()
        filter.inputImage = image
        filter.cubeDimension = Float(Self.cubeSize)
        filter.cubeData = cubeData()
        filter.colorSpace = CGColorSpace(name: CGColorSpace.displayP3)
        return filter.outputImage ?? image
    }

    /// Vinyet ve film greni; kırpmadan sonra uygulanmalı.
    func applyFinish(to image: CIImage) -> CIImage {
        let extent = image.extent
        var result = image

        if vignette > 0 {
            let filter = CIFilter.vignetteEffect()
            filter.inputImage = result
            filter.center = CGPoint(x: extent.midX, y: extent.midY)
            filter.radius = Float(max(extent.width, extent.height) * 0.68)
            filter.intensity = vignette
            filter.falloff = 0.5
            result = filter.outputImage?.cropped(to: extent) ?? result
        }

        if grain > 0, let noise = CIFilter.randomGenerator().outputImage {
            // Gren boyutu çözünürlükle orantılı olsun.
            let scale = max(1, max(extent.width, extent.height) / 3000)
            let matrix = CIFilter.colorMatrix()
            matrix.inputImage = noise.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let row = CIVector(x: CGFloat(grain), y: 0, z: 0, w: 0)
            matrix.rVector = row
            matrix.gVector = row
            matrix.bVector = row
            matrix.aVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            let base = CGFloat(0.5 - grain / 2)
            matrix.biasVector = CIVector(x: base, y: base, z: base, w: 1)

            let blend = CIFilter.softLightBlendMode()
            blend.inputImage = matrix.outputImage?.cropped(to: extent)
            blend.backgroundImage = result
            result = blend.outputImage?.cropped(to: extent) ?? result
        }
        return result
    }
}
