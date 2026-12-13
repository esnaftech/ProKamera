import CoreImage
import CoreImage.CIFilterBuiltins

/// Renk profilleri. Bunlar ilgili makinelerin havasından esinlenen yaklaşık ayarlardır;
/// üreticilerin gerçek renk bilimi değildir.
enum Look: String, CaseIterable, Identifiable {
    case natural, canon, nikon, lumix, compact, cinema
    case kodak, fuji, vintage, golden, night, pastel, bleach
    case mono, noir
    case sony, leica, classicChrome, velvia, portra, cinestill, ricoh, hasselblad, polaroid
    var id: String { rawValue }

    var title: String {
        switch self {
        case .natural: return "Doğal"
        case .canon: return "Canon tarzı"
        case .nikon: return "Nikon tarzı"
        case .lumix: return "Lumix GX"
        case .compact: return "G7X"
        case .cinema: return "Sinema"
        case .kodak: return "Kodak tarzı"
        case .fuji: return "Fuji tarzı"
        case .vintage: return "Nostalji"
        case .golden: return "Altın saat"
        case .night: return "Gece"
        case .pastel: return "Pastel"
        case .bleach: return "Soluk aksiyon"
        case .mono: return "S/B"
        case .noir: return "Kara film"
        case .sony: return "Sony α"
        case .leica: return "Leica tarzı"
        case .classicChrome: return "Klasik Krom"
        case .velvia: return "Velvia"
        case .portra: return "Portra 400"
        case .cinestill: return "CineStill"
        case .ricoh: return "Ricoh GR"
        case .hasselblad: return "Hasselblad"
        case .polaroid: return "Polaroid"
        }
    }

    var grain: Float {
        switch self {
        case .lumix: return 0.16
        case .compact: return 0.08
        case .cinema: return 0.18
        case .mono: return 0.24
        case .kodak: return 0.14
        case .vintage: return 0.26
        case .noir: return 0.30
        case .portra: return 0.12
        case .cinestill: return 0.18
        case .polaroid: return 0.10
        case .ricoh: return 0.10
        case .classicChrome: return 0.06
        default: return 0
        }
    }

    var vignette: Float {
        switch self {
        case .cinema: return 0.70
        case .lumix, .mono: return 0.50
        case .vintage, .noir: return 0.90
        case .compact: return 0.35
        case .leica: return 0.60
        case .ricoh, .polaroid: return 0.45
        case .natural, .hasselblad, .sony: return 0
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
        case .kodak:
            // Sıcak sarılar, dolgun kırmızılar.
            c = sCurve(c, 0.35)
            c = saturate(c, 1.15)
            c = lift(c, 0.020)
            c = tone(c, shadows: [0.015, 0.005, -0.030], highlights: [0.090, 0.045, -0.085])
        case .fuji:
            // Serin yeşiller, yumuşak ışıklar.
            c = gamma(c, 0.93)
            c = sCurve(c, 0.28)
            c = saturate(c, 1.08)
            c = tone(c, shadows: [-0.035, 0.035, 0.030], highlights: [0.010, 0.025, -0.025])
        case .vintage:
            c = sCurve(c, 0.10)
            c = saturate(c, 0.65)
            c = lift(c, 0.120)
            c = tone(c, shadows: [0.030, 0.005, 0.040], highlights: [0.100, 0.050, -0.100])
        case .golden:
            c = gamma(c, 0.90)
            c = sCurve(c, 0.25)
            c = saturate(c, 1.12)
            c = tone(c, shadows: [0.050, 0.005, -0.040], highlights: [0.130, 0.055, -0.130])
        case .night:
            c = sCurve(c, 0.40)
            c = saturate(c, 1.05)
            c = tone(c, shadows: [-0.060, -0.010, 0.110], highlights: [0.030, -0.025, 0.060])
        case .pastel:
            c = gamma(c, 0.82)
            c = saturate(c, 0.82)
            c = lift(c, 0.100)
            c = tone(c, shadows: [0.010, 0.010, 0.050], highlights: [0.050, -0.005, 0.015])
        case .bleach:
            c = sCurve(c, 0.75)
            c = saturate(c, 0.45)
            c = tone(c, shadows: [-0.020, 0.000, 0.025], highlights: [0.010, 0.005, -0.010])
        case .mono:
            let y = c.x * 0.30 + c.y * 0.60 + c.z * 0.10
            c = sCurve(SIMD3<Float>(repeating: y), 0.65)
        case .noir:
            let y = c.x * 0.45 + c.y * 0.50 + c.z * 0.05
            c = gamma(SIMD3<Float>(repeating: y), 1.20)
            c = sCurve(sCurve(c, 0.80), 0.40)
        case .sony:
            // Nötr-serin, temiz ve keskin.
            c = sCurve(c, 0.40)
            c = saturate(c, 1.10)
            c = tone(c, shadows: [-0.020, 0.020, 0.030], highlights: [-0.010, 0.015, 0.000])
        case .leica:
            // Derin siyahlar, zengin ve sıcak orta tonlar.
            c = gamma(c, 1.05)
            c = sCurve(c, 0.60)
            c = saturate(c, 1.12)
            c = tone(c, shadows: [0.010, -0.010, 0.030], highlights: [0.060, 0.030, -0.040])
        case .classicChrome:
            // Kısık renkler, sert kontrast, serin gölgeler.
            c = sCurve(c, 0.55)
            c = saturate(c, 0.70)
            c = lift(c, 0.030)
            c = tone(c, shadows: [-0.050, 0.020, 0.060], highlights: [0.060, 0.030, -0.030])
        case .velvia:
            // Çok doygun slayt filmi.
            c = sCurve(c, 0.55)
            c = saturate(c, 1.45)
            c = tone(c, shadows: [-0.020, 0.000, 0.050], highlights: [0.030, 0.020, -0.020])
        case .portra:
            // Sıcak ten, yumuşak geçiş, hafif soluk siyah.
            c = gamma(c, 0.92)
            c = sCurve(c, 0.20)
            c = saturate(c, 0.95)
            c = lift(c, 0.050)
            c = tone(c, shadows: [0.000, 0.015, 0.030], highlights: [0.080, 0.040, -0.050])
        case .cinestill:
            // Tungsten filmi: serin genel ton, kırmızımsı ışıklar.
            c = sCurve(c, 0.45)
            c = saturate(c, 1.05)
            c = lift(c, 0.030)
            c = tone(c, shadows: [-0.080, 0.000, 0.120], highlights: [0.100, -0.010, -0.020])
        case .ricoh:
            // Sert, vurucu "pozitif film".
            c = sCurve(c, 0.70)
            c = saturate(c, 1.20)
            c = tone(c, shadows: [0.020, -0.020, 0.040], highlights: [0.050, -0.010, 0.000])
        case .hasselblad:
            // Düz, pürüzsüz ve doğal ton geçişleri.
            c = gamma(c, 0.97)
            c = sCurve(c, 0.18)
            c = saturate(c, 1.04)
            c = tone(c, shadows: [0.000, 0.000, 0.010], highlights: [0.030, 0.015, -0.020])
        case .polaroid:
            // Soluk, yeşilimsi gölgeler, sıcak ışıklar.
            c = gamma(c, 0.88)
            c = sCurve(c, 0.15)
            c = saturate(c, 0.75)
            c = lift(c, 0.110)
            c = tone(c, shadows: [-0.020, 0.040, 0.030], highlights: [0.080, 0.040, -0.060])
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
    func applyFinish(to image: CIImage, grain: Float, vignette: Float, grainShift: CGFloat = 0) -> CIImage {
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
