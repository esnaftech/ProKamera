import CoreImage
import CoreImage.CIFilterBuiltins
import Vision

/// Vizör, fotoğraf ve videoda ortak ayarlar.
struct Style {
    var look: Look = .natural
    var aperture: Float = 2.2
    var crop: CGFloat = 1
    var blurBackground = false
}

/// Vizörde ne görünüyorsa kayda da o geçsin diye tek işleme yolu.
enum FrameRenderer {
    /// Öne çıkan özneyi (insan, hayvan, nesne) ayırır. Beyaz = özne. Özne yoksa `nil`.
    static func subjectMask(in image: CIImage) -> CIImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(ciImage: image)
        do {
            try handler.perform([request])
            guard let observation = request.results?.first else { return nil }
            let buffer = try observation.generateScaledMaskForImage(forInstances: observation.allInstances,
                                                                    from: handler)
            return CIImage(cvPixelBuffer: buffer)
        } catch {
            return nil
        }
    }

    /// `image` başlangıç noktası (0,0) olmalı. `restoreSize`: kırpmadan sonra eski boyuta büyüt (video için).
    static func render(_ image: CIImage, mask: CIImage?, style: Style,
                       sharpen: Bool = false, restoreSize: Bool = false, grainShift: CGFloat = 0) -> CIImage {
        let full = image.extent
        var result = image

        if style.blurBackground, let mask {
            result = blur(result, mask: mask, aperture: style.aperture)
        }

        result = style.look.applyColor(to: result)

        if sharpen {
            let filter = CIFilter.sharpenLuminance()
            filter.inputImage = result
            filter.sharpness = 0.3
            result = filter.outputImage?.cropped(to: full) ?? result
        }

        if style.crop > 1 {
            let w = (full.width / style.crop).rounded(.down)
            let h = (full.height / style.crop).rounded(.down)
            let rect = CGRect(x: ((full.width - w) / 2).rounded(), y: ((full.height - h) / 2).rounded(),
                              width: w, height: h)
            result = result.cropped(to: rect)
                .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
            if restoreSize {
                result = result
                    .transformed(by: CGAffineTransform(scaleX: full.width / w, y: full.height / h))
                    .cropped(to: full)
            }
        }

        return style.look.applyFinish(to: result, grainShift: grainShift)
    }

    private static func blur(_ image: CIImage, mask: CIImage, aperture: Float) -> CIImage {
        let extent = image.extent
        let longSide = max(extent.width, extent.height)
        let fitted = mask.transformed(by: CGAffineTransform(scaleX: extent.width / mask.extent.width,
                                                            y: extent.height / mask.extent.height))

        // Vision maskesi yalnızca kırmızı kanalda gelir. Ters çevirip griye yay:
        // beyaz = bulanık olacak yer.
        let negative = CIVector(x: -1, y: 0, z: 0, w: 0)
        let background = fitted
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": negative,
                "inputGVector": negative,
                "inputBVector": negative,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: 1, y: 1, z: 1, w: 1)
            ])
            .clampedToExtent()
            .applyingGaussianBlur(sigma: Double(longSide) * 0.0015)
            .cropped(to: extent)

        let filter = CIFilter.maskedVariableBlur()
        filter.inputImage = image.clampedToExtent()
        filter.mask = background
        filter.radius = Float(longSide) * 0.045 / aperture
        return filter.outputImage?.cropped(to: extent) ?? image
    }
}
