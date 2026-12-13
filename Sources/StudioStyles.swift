import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// Stüdyo stili: farklı makinelerden gelen fotoğrafları tek bir "aynı makineyle çekilmiş" havaya sokar.
/// Değerler ilgili makinelerin havasından esinlenen yaklaşık ayarlardır; üreticilerin renk bilimi değildir.
struct StudioStyle: Identifiable, Equatable {
    let id: String
    let name: String
    /// Kartın altındaki küçük açıklama (makine / film).
    let detail: String
    let look: Look
    var adjust: Adjustments
    var effect: Effect = .off

    static let all: [StudioStyle] = [
        StudioStyle(id: "nikonz", name: "Nikon Z", detail: "Z6 · Standart", look: .nikon,
                    adjust: Adjustments(intensity: 0.9, contrast: 0.10, highlights: 0.25, shadows: 0.15,
                                        sharpness: 0.45, clarity: 0.30)),
        StudioStyle(id: "canoneos", name: "Canon EOS", detail: "R6 · Portre", look: .canon,
                    adjust: Adjustments(intensity: 0.9, exposure: 0.05, warmth: 0.06, highlights: 0.20,
                                        shadows: 0.15, sharpness: 0.35, clarity: 0.10)),
        StudioStyle(id: "gx7", name: "Lumix GX7", detail: "Panasonic · Sokak", look: .lumix,
                    adjust: Adjustments(intensity: 1, contrast: 0.15, sharpness: 0.40, clarity: 0.30,
                                        grain: 0.10)),
        StudioStyle(id: "g7x", name: "Canon G7X", detail: "PowerShot · Vlog", look: .compact,
                    adjust: Adjustments(intensity: 1, exposure: 0.10, sharpness: 0.30, clarity: 0.05)),
        StudioStyle(id: "sony", name: "Sony α7", detail: "Alpha · Temiz", look: .sony,
                    adjust: Adjustments(intensity: 1, contrast: 0.08, highlights: 0.30, shadows: 0.20,
                                        sharpness: 0.55, clarity: 0.35)),
        StudioStyle(id: "leica", name: "Leica M", detail: "Telemetre · Derin", look: .leica,
                    adjust: Adjustments(intensity: 1, sharpness: 0.40, clarity: 0.25, vignette: 0.10)),
        StudioStyle(id: "x100", name: "Fuji X100", detail: "Klasik Krom", look: .classicChrome,
                    adjust: Adjustments(intensity: 1, sharpness: 0.35, clarity: 0.20)),
        StudioStyle(id: "velvia", name: "Velvia 50", detail: "Fujichrome · Slayt", look: .velvia,
                    adjust: Adjustments(intensity: 0.9, highlights: 0.20, sharpness: 0.40, clarity: 0.30)),
        StudioStyle(id: "portra", name: "Portra 400", detail: "Kodak · Negatif", look: .portra,
                    adjust: Adjustments(intensity: 1, exposure: 0.08, sharpness: 0.15, clarity: 0, grain: 0.15)),
        StudioStyle(id: "cinestill", name: "CineStill 800T", detail: "Tungsten · Hale", look: .cinestill,
                    adjust: Adjustments(intensity: 1, sharpness: 0.15, clarity: 0, grain: 0.20),
                    effect: .dream),
        StudioStyle(id: "ricoh", name: "Ricoh GR III", detail: "Pozitif film", look: .ricoh,
                    adjust: Adjustments(intensity: 1, sharpness: 0.50, clarity: 0.40, grain: 0.10)),
        StudioStyle(id: "hassel", name: "Hasselblad", detail: "X2D · Orta format", look: .hasselblad,
                    adjust: Adjustments(intensity: 1, highlights: 0.35, shadows: 0.25, sharpness: 0.35,
                                        clarity: 0.15)),
        StudioStyle(id: "polaroid", name: "Polaroid", detail: "SX-70 · Anlık", look: .polaroid,
                    adjust: Adjustments(intensity: 1, exposure: 0.05, sharpness: 0.05, clarity: 0, grain: 0.10)),
        StudioStyle(id: "contax", name: "Contax T2", detail: "Kompakt film · Tarih", look: .kodak,
                    adjust: Adjustments(intensity: 0.9, warmth: 0.10, sharpness: 0.25, clarity: 0, grain: 0.20),
                    effect: .date),
        StudioStyle(id: "pro400h", name: "Pro 400H", detail: "Fujifilm · Pastel ten", look: .fuji,
                    adjust: Adjustments(intensity: 1, exposure: 0.10, saturation: -0.05, sharpness: 0.20,
                                        clarity: 0, grain: 0.12)),
        StudioStyle(id: "arri", name: "ARRI Sinema", detail: "Alexa · Turuncu-turkuaz", look: .cinema,
                    adjust: Adjustments(intensity: 0.9, highlights: 0.20, sharpness: 0.25, clarity: 0.10,
                                        grain: 0.08)),
        StudioStyle(id: "golden", name: "Altın Saat", detail: "Gün batımı", look: .golden,
                    adjust: Adjustments(intensity: 0.9, warmth: 0.10, highlights: 0.25, sharpness: 0.30,
                                        clarity: 0.15),
                    effect: .leak),
        StudioStyle(id: "hp5", name: "Ilford HP5", detail: "S/B · 400", look: .mono,
                    adjust: Adjustments(intensity: 1, contrast: 0.10, sharpness: 0.40, clarity: 0.30, grain: 0.35)),
        StudioStyle(id: "noir", name: "Kara Film", detail: "S/B · Sert", look: .noir,
                    adjust: Adjustments(intensity: 0.95, sharpness: 0.50, clarity: 0.45)),
        StudioStyle(id: "pastel", name: "Pastel Rüya", detail: "Yumuşak · Açık", look: .pastel,
                    adjust: Adjustments(intensity: 1, exposure: 0.10, sharpness: 0.15, clarity: 0),
                    effect: .mist),
        StudioStyle(id: "bleach", name: "Soluk Aksiyon", detail: "Bleach bypass", look: .bleach,
                    adjust: Adjustments(intensity: 0.9, sharpness: 0.50, clarity: 0.40, grain: 0.10))
    ]
}

/// Stüdyo araçlarının ortak görüntü işleme yolu.
enum StudioEngine {
    static let context = CIContext(options: [.cacheIntermediates: false])
    static let colorSpace = CGColorSpace(name: CGColorSpace.displayP3)!
    private static let linear = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!

    /// Veriyi açar, doğru yöne çevirir ve uzun kenarı `maxSide` olacak şekilde küçültür.
    static func load(_ data: Data, maxSide: CGFloat) -> CIImage? {
        guard var image = CIImage(data: data, options: [.applyOrientationProperty: true]) else { return nil }
        image = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
        let scale = min(1, maxSide / max(image.extent.width, image.extent.height))
        if scale < 1 {
            image = image.applyingFilter("CILanczosScaleTransform",
                                         parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1])
        }
        let size = CGRect(x: 0, y: 0, width: floor(image.extent.width), height: floor(image.extent.height))
        return image.cropped(to: size)
    }

    /// Doğrusal ortalama renk.
    static func averageColor(_ image: CIImage) -> SIMD3<Float> {
        let average = image.applyingFilter("CIAreaAverage",
                                           parameters: [kCIInputExtentKey: CIVector(cgRect: image.extent)])
        var pixel = [Float](repeating: 0, count: 4)
        context.render(average, toBitmap: &pixel, rowBytes: 16,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBAf, colorSpace: linear)
        return SIMD3<Float>(pixel[0], pixel[1], pixel[2])
    }

    /// Farklı makinelerin beyaz ayarı ve pozlama farkını kapatır: hepsi aynı başlangıç noktasına gelir.
    static func normalize(_ image: CIImage, average: SIMD3<Float>, strength: Float) -> CIImage {
        guard strength > 0 else { return image }
        let luma = max(0.01, average.x * 0.2126 + average.y * 0.7152 + average.z * 0.0722)
        func gain(_ value: Float) -> CGFloat {
            let raw = min(max(luma / max(value, 0.005), 0.7), 1.4)
            return CGFloat(1 + (raw - 1) * 0.65 * strength)
        }
        let matrix = CIFilter.colorMatrix()
        matrix.inputImage = image
        matrix.rVector = CIVector(x: gain(average.x), y: 0, z: 0, w: 0)
        matrix.gVector = CIVector(x: 0, y: gain(average.y), z: 0, w: 0)
        matrix.bVector = CIVector(x: 0, y: 0, z: gain(average.z), w: 0)
        var result = matrix.outputImage ?? image

        // Orta gri hedefi: karanlık çekim aydınlanır, parlak çekim biraz kısılır.
        let ev = min(max(log2f(0.18 / luma), -1), 1) * 0.7 * strength
        if abs(ev) > 0.02 {
            let exposure = CIFilter.exposureAdjust()
            exposure.inputImage = result
            exposure.ev = ev
            result = exposure.outputImage ?? result
        }
        return result.cropped(to: image.extent)
    }

    static func style(for preset: StudioStyle, strength: Float, depth: Bool) -> Style {
        var style = Style()
        style.look = preset.look
        style.adjust = preset.adjust
        style.adjust.intensity = preset.adjust.intensity * strength
        style.effect = preset.effect
        style.blurBackground = depth
        style.aperture = 2.0
        style.bokeh = .lens
        return style
    }

    static func apply(_ preset: StudioStyle?, to image: CIImage, average: SIMD3<Float>?,
                      strength: Float = 1, match: Float = 0.6, mask: CIImage? = nil,
                      highQuality: Bool = false) -> CIImage {
        guard let preset else { return image }
        var base = image
        if let average { base = normalize(image, average: average, strength: match) }
        return FrameRenderer.render(base, mask: mask, style: style(for: preset, strength: strength, depth: mask != nil),
                                    highQuality: highQuality)
    }

    static func uiImage(_ image: CIImage) -> UIImage? {
        guard let cg = context.createCGImage(image, from: image.extent, format: .RGBA8,
                                             colorSpace: colorSpace) else { return nil }
        return UIImage(cgImage: cg)
    }

    static func encode(_ image: CIImage) -> Data? {
        let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        if let heif = context.heifRepresentation(of: image, format: .RGBA8, colorSpace: colorSpace,
                                                 options: [quality: 0.95]) {
            return heif
        }
        return context.jpegRepresentation(of: image, colorSpace: colorSpace, options: [quality: 0.95])
    }

    /// Fotoğrafları sırayla kaydeder; Fotoğraflar'da da aynı sırada görünürler.
    static func saveInOrder(_ items: [Data], completion: @escaping (Error?) -> Void) {
        guard let first = items.first else {
            completion(nil)
            return
        }
        Library.savePhoto(first, dng: nil) { error in
            if let error {
                completion(error)
            } else {
                saveInOrder(Array(items.dropFirst()), completion: completion)
            }
        }
    }
}

/// Galeriden seçilen bir fotoğraf.
struct StudioPhoto: Identifiable {
    let id = UUID()
    /// Tam çözünürlüklü dışa aktarım için orijinal veri.
    let data: Data
    /// Ekranda çalışmak için küçültülmüş hali.
    let preview: CIImage
    let thumbnail: UIImage
    let average: SIMD3<Float>

    var aspect: CGFloat { preview.extent.width / max(preview.extent.height, 1) }

    static func make(from data: Data) -> StudioPhoto? {
        guard let preview = StudioEngine.load(data, maxSide: 1600),
              let thumbnail = StudioEngine.uiImage(preview) else { return nil }
        return StudioPhoto(data: data, preview: preview, thumbnail: thumbnail,
                           average: StudioEngine.averageColor(preview))
    }
}
