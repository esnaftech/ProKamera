import CoreImage
import ImageIO
import Photos
import UIKit

struct ProcessingOptions {
    let style: Style
    let keepDNG: Bool
    let keepOriginal: Bool
}

struct ProcessedResult {
    let preview: UIImage
    /// Efektsiz hali: inceleme ekranında karşılaştırmak için.
    let original: UIImage?
    let note: String?
}

/// Çekilen veriyi "banyo eder": RAW geliştirme, portre bulanıklığı, renk profili, kayıt.
final class PhotoProcessor {
    private let queue = DispatchQueue(label: "prokamera.develop", qos: .userInitiated)
    private let colorSpace = CGColorSpace(name: CGColorSpace.displayP3)!
    private let context = CIContext(options: [.cacheIntermediates: false])

    /// Birden çok kare verilirse en net olanı işlenir.
    func process(_ photos: [CapturedPhoto], options: ProcessingOptions,
                 completion: @escaping (Result<ProcessedResult, Error>) -> Void) {
        queue.async {
            autoreleasepool {
                do {
                    guard let photo = self.sharpest(photos) else {
                        throw CameraError(message: "Fotoğraf alınamadı.")
                    }
                    let (heif, preview, original, note) = try self.render(photo, options: options)
                    let dng = photo.isRAW && options.keepDNG ? photo.data : nil
                    // Efektsiz orijinal ayrı bir fotoğraf olarak saklanır.
                    if options.keepOriginal, !photo.isRAW {
                        Library.savePhoto(photo.data, dng: nil) { _ in }
                    }
                    Library.savePhoto(heif, dng: dng) { error in
                        if let error {
                            completion(.failure(error))
                        } else {
                            completion(.success(ProcessedResult(preview: preview, original: original, note: note)))
                        }
                    }
                } catch {
                    completion(.failure(error))
                }
            }
        }
    }

    /// Filtre ve preset kartları için küçük örnek görüntüler.
    func thumbnails(of sample: CIImage, styles: [String: Style],
                    completion: @escaping ([String: UIImage]) -> Void) {
        queue.async {
            var result: [String: UIImage] = [:]
            for (key, style) in styles {
                autoreleasepool {
                    let image = FrameRenderer.render(sample, mask: nil, style: style)
                    if let cg = self.context.createCGImage(image, from: image.extent) {
                        result[key] = UIImage(cgImage: cg)
                    }
                }
            }
            completion(result)
        }
    }

    /// Kenar enerjisi en yüksek kare = en az titreyen / en iyi odaklanan kare.
    private func sharpest(_ photos: [CapturedPhoto]) -> CapturedPhoto? {
        guard photos.count > 1 else { return photos.first }
        var best: CapturedPhoto?
        var bestScore = -1
        for photo in photos {
            autoreleasepool {
                let score = self.sharpnessScore(photo.data)
                if score > bestScore {
                    bestScore = score
                    best = photo
                }
            }
        }
        return best
    }

    private func sharpnessScore(_ data: Data) -> Int {
        guard let image = CIImage(data: data) else { return 0 }
        let extent = image.extent
        // Ortadaki yarıya bak.
        let center = extent.insetBy(dx: extent.width / 4, dy: extent.height / 4)
        let scale = min(1, 1600 / max(center.width, center.height))
        let small = image.cropped(to: center)
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let edges = small.applyingFilter("CIEdges", parameters: ["inputIntensity": 4])
        let average = edges.applyingFilter("CIAreaAverage",
                                           parameters: [kCIInputExtentKey: CIVector(cgRect: small.extent)])
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(average, toBitmap: &pixel, rowBytes: 4,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: colorSpace)
        return Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2])
    }

    private func render(_ photo: CapturedPhoto, options: ProcessingOptions) throws
        -> (Data, UIImage, UIImage?, String?) {
        var image: CIImage
        if photo.isRAW {
            image = try developRAW(photo.data)
        } else {
            guard let loaded = CIImage(data: photo.data, options: [.applyOrientationProperty: true]) else {
                throw CameraError(message: "Fotoğraf okunamadı.")
            }
            image = loaded
        }
        image = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))

        var mask: CIImage?
        var note: String?
        if options.style.blurBackground {
            mask = FrameRenderer.subjectMask(in: image)
            if mask == nil {
                note = "Belirgin bir özne bulunamadı; arka plan bulanıklaştırılmadı."
            }
        }

        // Karşılaştırma için efektsiz, aynı kırpımlı kopya.
        var neutral = Style()
        neutral.adjust = Adjustments.neutral
        neutral.crop = options.style.crop
        neutral.aspect = options.style.aspect
        let untouched = FrameRenderer.render(image, mask: nil, style: neutral)

        // RAW'da Apple keskinleştirmesi az olduğundan biraz eklenir.
        image = FrameRenderer.render(image, mask: mask, style: options.style,
                                     extraSharpness: photo.isRAW ? 0.25 : 0, highQuality: true)
        image = image.settingProperties(metadata(from: photo.data))

        let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        // 10 bit: gökyüzü ve ten geçişlerinde bantlanma olmaz.
        var encoded = try? context.heif10Representation(of: image, colorSpace: colorSpace,
                                                        options: [quality: 0.97])
        if encoded == nil {
            encoded = context.heifRepresentation(of: image, format: .RGBA8, colorSpace: colorSpace,
                                                 options: [quality: 0.97])
        }
        guard let heif = encoded else {
            throw CameraError(message: "Fotoğraf kaydedilemedi.")
        }

        guard let preview = screenImage(image) else {
            throw CameraError(message: "Önizleme oluşturulamadı.")
        }
        return (heif, preview, screenImage(untouched), note)
    }

    /// Yakınlaştırınca da net görünsün diye yüksek çözünürlüklü inceleme görüntüsü.
    private func screenImage(_ image: CIImage) -> UIImage? {
        let scale = min(1, 4096 / max(image.extent.width, image.extent.height))
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = context.createCGImage(small, from: small.extent, format: .RGBA8,
                                             colorSpace: colorSpace) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// Yumuşak bir RAW geliştirme: daha az keskinleştirme ve yerel ton eşleme.
    private func developRAW(_ data: Data) throws -> CIImage {
        guard let raw = CIRAWFilter(imageData: data, identifierHint: "com.adobe.raw-image") else {
            throw CameraError(message: "RAW dosyası açılamadı.")
        }
        if raw.isSharpnessSupported { raw.sharpnessAmount *= 0.8 }
        if raw.isLocalToneMapSupported { raw.localToneMapAmount *= 0.7 }
        guard let output = raw.outputImage else {
            throw CameraError(message: "RAW dosyası geliştirilemedi.")
        }
        return output
    }

    /// EXIF/GPS bilgilerini korur; görüntü zaten döndürüldüğü için yönü sıfırlar.
    private func metadata(from data: Data) -> [String: Any] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
            return [kCGImagePropertyOrientation as String: 1]
        }
        var result: [String: Any] = [kCGImagePropertyOrientation as String: 1]
        if let exif = all[kCGImagePropertyExifDictionary as String] {
            result[kCGImagePropertyExifDictionary as String] = exif
        }
        if let gps = all[kCGImagePropertyGPSDictionary as String] {
            result[kCGImagePropertyGPSDictionary as String] = gps
        }
        if var tiff = all[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            tiff[kCGImagePropertyTIFFOrientation as String] = 1
            result[kCGImagePropertyTIFFDictionary as String] = tiff
        }
        return result
    }
}

enum Library {
    static func savePhoto(_ heif: Data, dng: Data?, completion: @escaping (Error?) -> Void) {
        PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: heif, options: nil)
            if let dng {
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = "ProKamera-\(Int(Date().timeIntervalSince1970)).dng"
                request.addResource(with: .alternatePhoto, data: dng, options: options)
            }
        } completionHandler: { success, error in
            completion(success ? nil : (error ?? CameraError(message: "Fotoğraflar'a kaydedilemedi.")))
        }
    }

    static func saveVideo(_ url: URL, completion: @escaping (Error?) -> Void) {
        PHPhotoLibrary.shared().performChanges {
            let options = PHAssetResourceCreationOptions()
            options.shouldMoveFile = true
            PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: options)
        } completionHandler: { success, error in
            completion(success ? nil : (error ?? CameraError(message: "Video kaydedilemedi.")))
        }
    }
}
