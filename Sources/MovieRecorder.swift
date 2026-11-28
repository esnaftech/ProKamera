import AVFoundation
import CoreImage

/// İşlenmiş kareleri ve sesi .mov dosyasına yazar. Yalnızca kare kuyruğunda kullanılır.
final class MovieRecorder {
    private let url: URL
    private let transform: CGAffineTransform
    private let audioSettings: [String: Any]?
    private let completion: (Result<URL, Error>) -> Void
    private let colorSpace = CGColorSpace(name: CGColorSpace.itur_709)!

    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var failed = false

    init(transform: CGAffineTransform, audioSettings: [String: Any]?,
         completion: @escaping (Result<URL, Error>) -> Void) {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("prokamera-\(UUID().uuidString).mov")
        self.transform = transform
        self.audioSettings = audioSettings
        self.completion = completion
    }

    private func start(size: CGSize, time: CMTime) throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let width = Int(size.width)
        let height = Int(size.height)

        let colors: [String: Any] = [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
        ]
        let compression: [String: Any] = [AVVideoAverageBitRateKey: 24_000_000]
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: colors,
            AVVideoCompressionPropertiesKey: compression
        ]
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        video.expectsMediaDataInRealTime = true
        video.transform = transform

        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video,
                                                           sourcePixelBufferAttributes: attributes)
        guard writer.canAdd(video) else { throw CameraError(message: "Video yazıcı kurulamadı.") }
        writer.add(video)

        if let audioSettings {
            let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            audio.expectsMediaDataInRealTime = true
            if writer.canAdd(audio) {
                writer.add(audio)
                audioInput = audio
            }
        }

        guard writer.startWriting() else {
            throw writer.error ?? CameraError(message: "Video kaydı başlatılamadı.")
        }
        writer.startSession(atSourceTime: time)
        self.writer = writer
        videoInput = video
        self.adaptor = adaptor
    }

    func appendVideo(_ image: CIImage, at time: CMTime, context: CIContext) {
        guard !failed else { return }
        if writer == nil {
            do {
                try start(size: image.extent.size, time: time)
            } catch {
                failed = true
                completion(.failure(error))
                return
            }
        }
        guard let videoInput, videoInput.isReadyForMoreMediaData,
              let adaptor, let pool = adaptor.pixelBufferPool else { return }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        guard let buffer else { return }
        context.render(image, to: buffer, bounds: image.extent, colorSpace: colorSpace)
        _ = adaptor.append(buffer, withPresentationTime: time)
    }

    func appendAudio(_ sample: CMSampleBuffer) {
        guard !failed, writer != nil, let audioInput, audioInput.isReadyForMoreMediaData else { return }
        _ = audioInput.append(sample)
    }

    func finish() {
        guard !failed else { return }
        guard let writer else {
            completion(.failure(CameraError(message: "Kayıt çok kısa.")))
            return
        }
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        let url = url
        let completion = completion
        writer.finishWriting {
            if writer.status == .completed {
                completion(.success(url))
            } else {
                completion(.failure(writer.error ?? CameraError(message: "Video kaydedilemedi.")))
            }
        }
    }
}
