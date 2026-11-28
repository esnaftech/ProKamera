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
        case .lumix: return 0.16
        case .compact: return 0.08
        case .cinema: return 0.18
        case .mono: return 0.24
        default: return 0
        }
    }

    var vignette: Float {
        switch self {
        case .cinema: return 0.70
        case .lumix, .mono: return 0.50
        case .compact: return 0.35
        case .natural: return 0
        default: return 0.20
        }
    }

    // MARK: - Renk dönüşümü (0...1, ekran gamasında)

    private func map(_ input: SIMD3<Float>) -> SIMD3<Float> {
        var c = input
        switch self {
        case .natural:
            c = sCurve(c, 0.10)
        case .canon:
            // Sıcak, yumuşak ten tonları.
            c = gamma(c, 0.90)
            c = sCurve(c, 0.30)
            c = saturate(c, 1.18)
            c = tone(c, shadows: [0.025, -0.008, -0.010], highlights: [0.080, 0.015, -0.070])
        case .nikon:
            // Nötr-serin, derin kontrast, canlı yeşil ve mavi.
            c = sCurve(c, 0.55)
            c = saturate(c, 1.25)
            c = tone(c, shadows: [-0.045, 0.005, 0.065], highlights: [-0.025, 0.015, 0.020])
        case .lumix:
            // Soluk siyahlar, sakin renkler.
            c = sCurve(c, 0.20)
            c = saturate(c, 0.72)
            c = lift(c, 0.095)
            c = tone(c, shadows: [-0.045, 0.045, 0.012], highlights: [0.055, 0.022, -0.060])
        case .compact:
            // Parlak, sıcak, hafif pembe kompakt makine havası.
            c = gamma(c, 0.78)
            c = sCurve(c, 0.35)
            c = saturate(c, 1.12)
            c = lift(c, 0.040)
            c = tone(c, shadows: [0.035, -0.008, 0.028], highlights: [0.085, -0.012, -0.035])
        case .cinema:
            // Turkuaz gölgeler, turuncu ışıklar.
            c = sCurve(c, 0.45)
            c = saturate(c, 0.92)
            c = lift(c, 0.025)
            c = tone(c, shadows: [-0.130, 0.035, 0.135], highlights: [0.130, 0.030, -0.130])
        case .mono:
            let y = c.x * 0.30 + c.y * 0.60 + c.z * 0.10
            c = sCurve(SIMD3<Float>(repeating: y), 0.65)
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
    private static let cacheLock = NSLock()
    private static var cache: [Look: Data] = [:]

    /// Her karede yeniden hesaplanmasın diye tablo saklanır.
    private func cubeData() -> Data {
        Self.cacheLock.lock()
        defer { Self.cacheLock.unlock() }
        if let data = Self.cache[self] { return data }
        let data = makeCube()
        Self.cache[self] = data
        return data
    }

    private func makeCube() -> Data {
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
    func applyFinish(to image: CIImage, grainShift: CGFloat = 0) -> CIImage {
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
            // Videoda gren her karede yer değiştirir.
            matrix.inputImage = noise
                .transformed(by: CGAffineTransform(translationX: grainShift, y: grainShift))
                .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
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
