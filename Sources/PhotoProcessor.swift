import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import Photos
import UIKit
import Vision

struct ProcessingOptions {
    let look: Look
    let crop: CGFloat
    let portrait: Bool
    let aperture: Float
    let keepDNG: Bool
}

struct ProcessedResult {
    let preview: UIImage
    let note: String?
}

/// Çekilen veriyi "banyo eder": RAW geliştirme, portre bulanıklığı, renk profili, kayıt.
final class PhotoProcessor {
    private let queue = DispatchQueue(label: "prokamera.develop", qos: .userInitiated)
    private let colorSpace = CGColorSpace(name: CGColorSpace.displayP3)!
    private lazy var context = CIContext(options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!,
        .cacheIntermediates: false
    ])

    func process(_ photo: CapturedPhoto, options: ProcessingOptions,
                 completion: @escaping (Result<ProcessedResult, Error>) -> Void) {
        queue.async {
            autoreleasepool {
                do {
                    let (heif, preview, note) = try self.render(photo, options: options)
                    let dng = photo.isRAW && options.keepDNG ? photo.data : nil
                    Library.savePhoto(heif, dng: dng) { error in
                        if let error {
                            completion(.failure(error))
                        } else {
                            completion(.success(ProcessedResult(preview: preview, note: note)))
                        }
                    }
                } catch {
                    completion(.failure(error))
                }
            }
        }
    }

    private func render(_ photo: CapturedPhoto, options: ProcessingOptions) throws -> (Data, UIImage, String?) {
        var image: CIImage
        var note: String?

        if photo.isRAW {
            image = try developRAW(photo.data)
        } else {
            guard let loaded = CIImage(data: photo.data, options: [.applyOrientationProperty: true]) else {
                throw CameraError(message: "Fotoğraf okunamadı.")
            }
            image = loaded
        }

        if options.portrait {
            if let blurred = depthBlur(image, data: photo.data, aperture: options.aperture) {
                image = blurred
            } else if let blurred = maskBlur(image, aperture: options.aperture) {
                image = blurred
            } else {
                note = "Belirgin bir özne bulunamadı; arka plan bulanıklaştırılmadı."
            }
        }

        image = options.look.applyColor(to: image)

        if photo.isRAW {
            let sharpen = CIFilter.sharpenLuminance()
            sharpen.inputImage = image
            sharpen.sharpness = 0.25
            image = sharpen.outputImage?.cropped(to: image.extent) ?? image
        }

        if options.crop > 1 {
            let e = image.extent
            let w = (e.width / options.crop).rounded(.down)
            let h = (e.height / options.crop).rounded(.down)
            image = image.cropped(to: CGRect(x: (e.midX - w / 2).rounded(), y: (e.midY - h / 2).rounded(),
                                             width: w, height: h))
        }

        image = options.look.applyFinish(to: image)
        image = image.settingProperties(metadata(from: photo.data))

        let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        guard let heif = context.heifRepresentation(of: image, format: .RGBA8, colorSpace: colorSpace,
                                                    options: [quality: 0.95]) else {
            throw CameraError(message: "Fotoğraf kaydedilemedi.")
        }

        let scale = min(1, 2000 / max(image.extent.width, image.extent.height))
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = context.createCGImage(small, from: small.extent, format: .RGBA8, colorSpace: colorSpace) else {
            throw CameraError(message: "Önizleme oluşturulamadı.")
        }
        return (heif, UIImage(cgImage: cg), note)
    }

    /// Büyük sensörlü makine hissi için yumuşak bir RAW geliştirme:
    /// daha az keskinleştirme, daha az gürültü silme, daha az yerel ton eşleme.
    private func developRAW(_ data: Data) throws -> CIImage {
        guard let raw = CIRAWFilter(imageData: data, identifierHint: "com.adobe.raw-image") else {
            throw CameraError(message: "RAW dosyası açılamadı.")
        }
        if raw.isSharpnessSupported { raw.sharpnessAmount *= 0.6 }
        if raw.isLuminanceNoiseReductionSupported { raw.luminanceNoiseReductionAmount *= 0.75 }
        if raw.isLocalToneMapSupported { raw.localToneMapAmount *= 0.5 }
        guard let output = raw.outputImage else {
            throw CameraError(message: "RAW dosyası geliştirilemedi.")
        }
        return output
    }

    // MARK: - Portre

    /// Derinlik verisi varsa Apple'ın mercek bulanıklığı filtresi.
    private func depthBlur(_ image: CIImage, data: Data, aperture: Float) -> CIImage? {
        var disparity = CIImage(data: data, options: [.auxiliaryDisparity: true, .applyOrientationProperty: true])
        if disparity == nil {
            disparity = CIImage(data: data, options: [.auxiliaryDepth: true, .applyOrientationProperty: true])?
                .applyingFilter("CIDepthToDisparity")
        }
        guard let disparity else { return nil }

        var parameters: [String: Any] = [
            kCIInputImageKey: image,
            "inputDisparityImage": disparity,
            "inputAperture": aperture,
            "inputFocusRect": focusRect(in: image)
        ]
        if let matte = CIImage(data: data, options: [.auxiliaryPortraitEffectsMatte: true,
                                                     .applyOrientationProperty: true]) {
            parameters["inputMatteImage"] = matte
        }
        return CIFilter(name: "CIDepthBlurEffect", parameters: parameters)?
            .outputImage?.cropped(to: image.extent)
    }

    /// En büyük yüze, yüz yoksa merkeze odaklan (0...1, sol alt köşe başlangıçlı).
    private func focusRect(in image: CIImage) -> CIVector {
        let request = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(ciImage: image).perform([request])
        let face = request.results?.map(\.boundingBox).max { $0.width * $0.height < $1.width * $1.height }
        return CIVector(cgRect: face ?? CGRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2))
    }

    /// Derinlik yoksa özneyi yapay zekâ ile ayırıp arka planı bulanıklaştır.
    private func maskBlur(_ image: CIImage, aperture: Float) -> CIImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(ciImage: image)
        do {
            try handler.perform([request])
            guard let observation = request.results?.first else { return nil }
            let buffer = try observation.generateScaledMaskForImage(forInstances: observation.allInstances,
                                                                    from: handler)
            let extent = image.extent
            var mask = CIImage(cvPixelBuffer: buffer)
            mask = mask.transformed(by: CGAffineTransform(scaleX: extent.width / mask.extent.width,
                                                          y: extent.height / mask.extent.height))
            mask = mask.transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))

            // Vision maskesi yalnızca kırmızı kanalda gelir. Ters çevirip griye yay:
            // beyaz = bulanık olacak yer.
            let negative = CIVector(x: -1, y: 0, z: 0, w: 0)
            let background = mask
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": negative,
                    "inputGVector": negative,
                    "inputBVector": negative,
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputBiasVector": CIVector(x: 1, y: 1, z: 1, w: 1)
                ])
                .clampedToExtent()
                .applyingGaussianBlur(sigma: Double(max(extent.width, extent.height)) * 0.001)
                .cropped(to: extent)

            let blur = CIFilter.maskedVariableBlur()
            blur.inputImage = image.clampedToExtent()
            blur.mask = background
            blur.radius = Float(max(extent.width, extent.height)) * 0.022 / aperture
            return blur.outputImage?.cropped(to: extent)
        } catch {
            return nil
        }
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
