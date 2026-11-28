import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Vision

/// Vizörde ne görünüyorsa kayda da o geçsin diye tek işleme yolu.
/// Bütün yarıçaplar uzun kenara oranlıdır: küçük vizör karesi ile büyük fotoğraf aynı görünür.
enum FrameRenderer {
    /// Öne çıkan özneyi (insan, hayvan, nesne) ayırır. Beyaz = özne. Özne yoksa `nil`.
    static func subjectMask(in image: CIImage) -> CIImage? {
        // 48 MP fotoğrafta bellek taşmasın; maske sonradan görüntü boyutuna ölçeklenir.
        let scale = min(1, 2048 / max(image.extent.width, image.extent.height))
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(ciImage: small)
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
                       extraSharpness: Float = 0, restoreSize: Bool = false, grainShift: CGFloat = 0) -> CIImage {
        let full = image.extent
        let longSide = max(full.width, full.height)
        let adjust = style.adjust
        var result = image

        if adjust.denoise > 0 {
            let filter = CIFilter.noiseReduction()
            filter.inputImage = result
            filter.noiseLevel = adjust.denoise * 0.06
            filter.sharpness = 0.4
            result = filter.outputImage?.cropped(to: full) ?? result
        }

        if style.blurBackground, let mask {
            result = depth(result, mask: mask, style: style)
        }

        result = tune(result, adjust)

        // Renk profili ve gücü.
        let colored = style.look.applyColor(to: result)
        if adjust.intensity >= 0.999 {
            result = colored
        } else {
            let mix = CIFilter.dissolveTransition()
            mix.inputImage = result
            mix.targetImage = colored
            mix.time = adjust.intensity
            result = mix.outputImage?.cropped(to: full) ?? colored
        }

        // Detay: geniş yarıçaplı yerel kontrast.
        if adjust.clarity > 0 {
            let filter = CIFilter.unsharpMask()
            filter.inputImage = result.clampedToExtent()
            filter.radius = Float(longSide) * 0.012
            filter.intensity = adjust.clarity * 0.9
            result = filter.outputImage?.cropped(to: full) ?? result
        }

        // Netlik: ince kenar keskinleştirme.
        let sharpness = adjust.sharpness + extraSharpness
        if sharpness > 0 {
            let filter = CIFilter.sharpenLuminance()
            filter.inputImage = result.clampedToExtent()
            filter.sharpness = sharpness * 1.1
            filter.radius = Float(max(1.2, longSide / 2200))
            result = filter.outputImage?.cropped(to: full) ?? result
        }

        result = crop(result, style: style, restoreSize: restoreSize)
        result = apply(style.effect, to: result)

        return style.look.applyFinish(to: result,
                                      grain: style.look.grain * adjust.intensity + adjust.grain * 0.35,
                                      vignette: min(1, style.look.vignette * adjust.intensity + adjust.vignette),
                                      grainShift: grainShift)
    }

    // MARK: - Ayarlar

    private static func tune(_ image: CIImage, _ adjust: Adjustments) -> CIImage {
        let extent = image.extent
        var result = image

        if adjust.exposure != 0 {
            let filter = CIFilter.exposureAdjust()
            filter.inputImage = result
            filter.ev = adjust.exposure
            result = filter.outputImage ?? result
        }
        if adjust.highlights > 0 || adjust.shadows != 0 {
            let filter = CIFilter.highlightShadowAdjust()
            filter.inputImage = result
            filter.highlightAmount = 1 - adjust.highlights * 0.7
            filter.shadowAmount = adjust.shadows
            result = filter.outputImage?.cropped(to: extent) ?? result
        }
        if adjust.warmth != 0 {
            let w = CGFloat(adjust.warmth) * 0.18
            let filter = CIFilter.colorMatrix()
            filter.inputImage = result
            filter.rVector = CIVector(x: 1 + w, y: 0, z: 0, w: 0)
            filter.bVector = CIVector(x: 0, y: 0, z: 1 - w, w: 0)
            result = filter.outputImage ?? result
        }
        if adjust.contrast != 0 || adjust.saturation != 0 {
            let filter = CIFilter.colorControls()
            filter.inputImage = result
            filter.contrast = 1 + adjust.contrast * 0.25
            filter.saturation = 1 + adjust.saturation
            result = filter.outputImage ?? result
        }
        return result
    }

    // MARK: - Derinlik

    private static func depth(_ image: CIImage, mask: CIImage, style: Style) -> CIImage {
        let extent = image.extent
        let longSide = max(extent.width, extent.height)
        let fitted = mask.transformed(by: CGAffineTransform(scaleX: extent.width / mask.extent.width,
                                                            y: extent.height / mask.extent.height))
        let radius = longSide * 0.045 / CGFloat(style.aperture)
        var result: CIImage

        switch style.bokeh {
        case .soft:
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
            filter.radius = Float(radius)
            result = filter.outputImage?.cropped(to: extent) ?? image

        case .lens:
            // Yuvarlak ışık toplarıyla mercek bulanıklığı; hız için küçültülmüş görüntüde.
            let scale = min(1, 1400 / longSide)
            let filter = CIFilter.bokehBlur()
            filter.inputImage = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).clampedToExtent()
            filter.radius = Float(radius * scale)
            filter.ringAmount = 0.3
            filter.ringSize = 0.1
            filter.softness = 0.8
            let blurred = filter.outputImage?
                .transformed(by: CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
                .cropped(to: extent) ?? image
            result = blend(subject: image, background: blurred, mask: fitted)
        }

        if style.backgroundDim > 0 {
            let darker = result.applyingFilter("CIExposureAdjust",
                                               parameters: ["inputEV": -style.backgroundDim * 2])
            result = blend(subject: result, background: darker, mask: fitted)
        }
        return result
    }

    private static func blend(subject: CIImage, background: CIImage, mask: CIImage) -> CIImage {
        let filter = CIFilter.blendWithRedMask()
        filter.inputImage = subject
        filter.backgroundImage = background
        filter.maskImage = mask
        return filter.outputImage?.cropped(to: subject.extent) ?? subject
    }

    // MARK: - Kırpma

    private static func crop(_ image: CIImage, style: Style, restoreSize: Bool) -> CIImage {
        let full = image.extent
        var w = full.width / max(style.crop, 1)
        var h = full.height / max(style.crop, 1)

        if let ratio = style.aspect?.ratio {
            if h >= w {
                if h / w > ratio { h = w * ratio } else { w = h / ratio }
            } else {
                if w / h > ratio { w = h * ratio } else { h = w / ratio }
            }
        }
        w = (w / 2).rounded(.down) * 2
        h = (h / 2).rounded(.down) * 2
        guard w < full.width - 1 || h < full.height - 1 else { return image }

        let rect = CGRect(x: ((full.width - w) / 2).rounded(), y: ((full.height - h) / 2).rounded(),
                          width: w, height: h)
        var result = image.cropped(to: rect)
            .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
        if restoreSize {
            result = result
                .transformed(by: CGAffineTransform(scaleX: full.width / w, y: full.height / h))
                .cropped(to: full)
        }
        return result
    }

    // MARK: - Efektler

    private static func apply(_ effect: Effect, to image: CIImage) -> CIImage {
        let extent = image.extent
        let longSide = max(extent.width, extent.height)

        switch effect {
        case .off:
            return image

        case .mist:
            return glow(image, radius: longSide * 0.010, intensity: 0.7)

        case .dream:
            return glow(image, radius: longSide * 0.028, intensity: 1.0)
                .applyingFilter("CIColorControls", parameters: [
                    "inputBrightness": 0.03,
                    "inputSaturation": 0.88,
                    "inputContrast": 0.94
                ])

        case .leak:
            let gradient = CIFilter.radialGradient()
            gradient.center = CGPoint(x: 0, y: extent.height * 0.85)
            gradient.radius0 = 0
            gradient.radius1 = Float(longSide * 0.75)
            gradient.color0 = CIColor(red: 1, green: 0.35, blue: 0.08, alpha: 0.75)
            gradient.color1 = CIColor(red: 1, green: 0.1, blue: 0.2, alpha: 0)
            let screen = CIFilter.screenBlendMode()
            screen.inputImage = gradient.outputImage?.cropped(to: extent)
            screen.backgroundImage = image
            return screen.outputImage?.cropped(to: extent) ?? image

        case .miniature:
            // Üst ve alt şerit bulanık, orta net.
            let white = CIColor(red: 1, green: 1, blue: 1)
            let black = CIColor(red: 0, green: 0, blue: 0)
            let top = CIFilter.smoothLinearGradient()
            top.point0 = CGPoint(x: 0, y: extent.height * 0.62)
            top.point1 = CGPoint(x: 0, y: extent.height * 0.90)
            top.color0 = black
            top.color1 = white
            let bottom = CIFilter.smoothLinearGradient()
            bottom.point0 = CGPoint(x: 0, y: extent.height * 0.38)
            bottom.point1 = CGPoint(x: 0, y: extent.height * 0.10)
            bottom.color0 = black
            bottom.color1 = white
            let sum = CIFilter.additionCompositing()
            sum.inputImage = top.outputImage
            sum.backgroundImage = bottom.outputImage

            let blur = CIFilter.maskedVariableBlur()
            blur.inputImage = image.clampedToExtent()
            blur.mask = sum.outputImage?.cropped(to: extent)
            blur.radius = Float(longSide * 0.012)
            let result = blur.outputImage?.cropped(to: extent) ?? image
            return result.applyingFilter("CIColorControls", parameters: [
                "inputSaturation": 1.3,
                "inputContrast": 1.05
            ])

        case .fringe:
            // Eski mercek: kenarlarda kırmızı / mavi renk saçılması.
            let red = channel(image, r: 1, g: 0, b: 0, scale: 1.006)
            let green = channel(image, r: 0, g: 1, b: 0, scale: 1)
            let blue = channel(image, r: 0, g: 0, b: 1, scale: 0.994)
            let first = CIFilter.maximumCompositing()
            first.inputImage = red
            first.backgroundImage = green
            let second = CIFilter.maximumCompositing()
            second.inputImage = blue
            second.backgroundImage = first.outputImage
            return second.outputImage?.cropped(to: extent) ?? image

        case .date:
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "''yy MM dd"
            let text = CIFilter.textImageGenerator()
            text.text = formatter.string(from: Date())
            text.fontName = "Courier-Bold"
            text.fontSize = Float(longSide * 0.028)
            text.scaleFactor = 1
            guard let stamp = text.outputImage else { return image }
            let zero = CIVector(x: 0, y: 0, z: 0, w: 0)
            let orange = stamp.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": zero,
                "inputGVector": zero,
                "inputBVector": zero,
                "inputBiasVector": CIVector(x: 1, y: 0.5, z: 0.08, w: 0)
            ]).cropped(to: stamp.extent)
            let margin = longSide * 0.035
            return orange
                .transformed(by: CGAffineTransform(translationX: extent.maxX - stamp.extent.width - margin,
                                                   y: margin))
                .composited(over: image)
                .cropped(to: extent)

        case .bars:
            let height = (extent.height * 0.11).rounded()
            let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0))
            let bottom = black.cropped(to: CGRect(x: 0, y: 0, width: extent.width, height: height))
            let top = black.cropped(to: CGRect(x: 0, y: extent.height - height,
                                               width: extent.width, height: height))
            return top.composited(over: bottom.composited(over: image)).cropped(to: extent)
        }
    }

    private static func glow(_ image: CIImage, radius: CGFloat, intensity: Float) -> CIImage {
        let filter = CIFilter.bloom()
        filter.inputImage = image.clampedToExtent()
        filter.radius = Float(radius)
        filter.intensity = intensity
        return filter.outputImage?.cropped(to: image.extent) ?? image
    }

    private static func channel(_ image: CIImage, r: CGFloat, g: CGFloat, b: CGFloat, scale: CGFloat) -> CIImage {
        let center = CGPoint(x: image.extent.midX, y: image.extent.midY)
        let zoom = CGAffineTransform(translationX: center.x, y: center.y)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -center.x, y: -center.y)
        return image.clampedToExtent()
            .transformed(by: zoom)
            .cropped(to: image.extent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0)
            ])
    }
}
