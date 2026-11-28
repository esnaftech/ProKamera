import AVFoundation
import CoreImage
import UIKit
import Vision

enum CaptureMode: String, CaseIterable, Identifiable {
    case photo = "FOTO"
    case portrait = "PORTRE"
    case cinematic = "SİNEMATİK"
    var id: String { rawValue }
}

/// Arayüzdeki 0.5 / 1 / 2 / 4 / 8 düğmelerinden biri.
struct Lens: Identifiable, Equatable {
    let label: String
    let deviceType: AVCaptureDevice.DeviceType
    /// Çekimden sonra ortadan kırpma oranı.
    var crop: CGFloat = 1
    var id: String { label }
}

struct CameraInfo {
    var hasBayerRAW = false
    var hasFlash = false
    var evRange: ClosedRange<Float> = -2...2
    var isoRange: ClosedRange<Float> = 50...3200
}

struct ManualSettings: Equatable {
    var ev: Float = 0
    var manualExposure = false
    var iso: Float = 100
    var shutterIndex: Double = 8
    var manualFocus = false
    var focus: Float = 0.5
    var manualWhiteBalance = false
    var kelvin: Float = 5500

    /// Enstantane değerleri (paydalar): 1/4000 ... 1/2 sn
    static let shutterSpeeds: [Int32] = [4000, 2000, 1000, 500, 250, 200, 160, 125, 100, 60, 50, 30, 15, 8, 4, 2]

    var shutterDenominator: Int32 {
        let i = min(max(Int(shutterIndex.rounded()), 0), Self.shutterSpeeds.count - 1)
        return Self.shutterSpeeds[i]
    }
}

struct CameraError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// AVFoundation ile ilgili her şey. Oturum `queue`, kareler `frameQueue` üzerinde yaşar.
final class CameraEngine: NSObject {
    let session = AVCaptureSession()

    private let queue = DispatchQueue(label: "prokamera.session")
    private var device: AVCaptureDevice?
    private var photoOutput: AVCapturePhotoOutput?
    private var videoDataOutput: AVCaptureVideoDataOutput?
    private var audioOutput: AVCaptureAudioDataOutput?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private var previewAngle: CGFloat = 90
    private var isFront = false
    private var mode: CaptureMode = .photo
    private var inFlight: [Int64: PhotoCaptureDelegate] = [:]

    // Yalnızca frameQueue
    private let frameQueue = DispatchQueue(label: "prokamera.frames", qos: .userInteractive)
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var style = Style()
    private var frameHandler: ((UIImage, Bool) -> Void)?
    private var recorder: MovieRecorder?
    private var lastMask: CIImage?
    private var frameCount = 0
    private var frameDevice: AVCaptureDevice?
    private var sceneHandler: ((SceneKind) -> Void)?
    private var pendingScene: SceneKind?
    private var reportedScene: SceneKind?
    private var snapshotRequest: ((CIImage) -> Void)?

    func setSceneHandler(_ handler: @escaping (SceneKind) -> Void) {
        frameQueue.async { self.sceneHandler = handler }
    }

    /// Sahne yeniden bildirilsin (ör. Otomatik mod yeniden seçildiğinde).
    func resetScene() {
        frameQueue.async {
            self.pendingScene = nil
            self.reportedScene = nil
        }
    }

    /// Sıradaki ham karenin küçük bir kopyasını verir.
    func snapshot(completion: @escaping (CIImage) -> Void) {
        frameQueue.async { self.snapshotRequest = completion }
    }

    func attach(previewLayer: AVCaptureVideoPreviewLayer) {
        queue.async { self.previewLayer = previewLayer }
    }

    /// `handler`: işlenmiş kare ve (bulanıklık açıksa) öznenin bulunup bulunmadığı.
    func setFrameHandler(_ handler: @escaping (UIImage, Bool) -> Void) {
        frameQueue.async { self.frameHandler = handler }
    }

    func setStyle(_ newStyle: Style) {
        frameQueue.async {
            if !newStyle.blurBackground { self.lastMask = nil }
            self.style = newStyle
        }
    }

    // MARK: - Lensler

    static func lenses(position: AVCaptureDevice.Position, mode: CaptureMode) -> [Lens] {
        func exists(_ type: AVCaptureDevice.DeviceType) -> Bool {
            AVCaptureDevice.default(type, for: .video, position: position) != nil
        }

        if position == .front {
            return [Lens(label: "1", deviceType: .builtInWideAngleCamera)]
        }

        // Telefoto büyütmesi: üçlü kameranın geçiş noktalarından hesaplanır.
        var tele: CGFloat?
        if exists(.builtInTelephotoCamera),
           let triple = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back) {
            let factors = triple.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat($0.doubleValue) }
            if factors.count == 2, factors[0] > 0 { tele = factors[1] / factors[0] }
        }

        var list: [Lens] = []
        if mode == .photo, exists(.builtInUltraWideCamera) {
            list.append(Lens(label: "0.5", deviceType: .builtInUltraWideCamera))
        }
        list.append(Lens(label: "1", deviceType: .builtInWideAngleCamera))
        list.append(Lens(label: "2", deviceType: .builtInWideAngleCamera, crop: 2))
        if let tele {
            list.append(Lens(label: String(Int(tele.rounded())), deviceType: .builtInTelephotoCamera))
            if mode == .photo {
                list.append(Lens(label: String(Int((tele * 2).rounded())),
                                 deviceType: .builtInTelephotoCamera, crop: 2))
            }
        }
        return list
    }

    // MARK: - Kurulum

    func configure(mode: CaptureMode, lens: Lens, position: AVCaptureDevice.Position,
                   completion: @escaping (Result<CameraInfo, Error>) -> Void) {
        queue.async {
            do {
                let info = try self.rebuild(mode: mode, lens: lens, position: position)
                if !self.session.isRunning { self.session.startRunning() }
                completion(.success(info))
            } catch {
                completion(.failure(error))
            }
        }
    }

    private func rebuild(mode: CaptureMode, lens: Lens, position: AVCaptureDevice.Position) throws -> CameraInfo {
        guard let device = AVCaptureDevice.default(lens.deviceType, for: .video, position: position) else {
            throw CameraError(message: "Bu kamera bu telefonda bulunamadı.")
        }
        self.mode = mode
        isFront = position == .front
        frameQueue.sync {
            self.lastMask = nil
            self.frameDevice = device
            self.pendingScene = nil
            self.reportedScene = nil
        }
        try buildGraph(device: device, mode: mode)

        // Aşağısı, oturum yeni biçime geçtikten sonra ayarlanmalı.
        var info = CameraInfo()
        let format = device.activeFormat

        try device.lockForConfiguration()
        device.videoZoomFactor = max(1, device.minAvailableVideoZoomFactor)
        // Sinema akıcılığı: 24 kare/sn.
        if mode == .cinematic,
           format.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= 24 && $0.maxFrameRate >= 24 }) {
            device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 24)
            device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 24)
        }
        device.unlockForConfiguration()

        if let output = photoOutput {
            if mode == .photo,
               let largest = format.supportedMaxPhotoDimensions.max(by: {
                   Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height)
               }) {
                output.maxPhotoDimensions = largest
            }
            info.hasBayerRAW = output.availableRawPhotoPixelFormatTypes.contains {
                AVCapturePhotoOutput.isBayerRAWPixelFormat($0)
            }
            info.hasFlash = output.supportedFlashModes.contains(.on)
        }

        let evLow = max(device.minExposureTargetBias, -3)
        let evHigh = min(device.maxExposureTargetBias, 3)
        if evLow < evHigh { info.evRange = evLow...evHigh }
        if format.minISO < format.maxISO { info.isoRange = format.minISO...format.maxISO }

        // Canlı vizör, sistem vizörüyle aynı yöne baksın.
        previewAngle = previewLayer?.connection?.videoRotationAngle ?? 90
        if let connection = videoDataOutput?.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(previewAngle) {
                connection.videoRotationAngle = previewAngle
            }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = isFront
            }
        }

        rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        return info
    }

    private func buildGraph(device: AVCaptureDevice, mode: CaptureMode) throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        self.device = nil
        photoOutput = nil
        videoDataOutput = nil
        audioOutput = nil

        let preset: AVCaptureSession.Preset = mode == .cinematic ? .hd1920x1080 : .photo

        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw CameraError(message: "Kamera açılamadı.") }
        session.addInput(input)
        guard session.canSetSessionPreset(preset) else {
            throw CameraError(message: "Bu kamera istenen çözünürlüğü desteklemiyor.")
        }
        session.sessionPreset = preset
        self.device = device

        let frames = AVCaptureVideoDataOutput()
        frames.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        frames.alwaysDiscardsLateVideoFrames = true
        frames.setSampleBufferDelegate(self, queue: frameQueue)

        if mode == .cinematic {
            if let mic = AVCaptureDevice.default(for: .audio),
               let audioInput = try? AVCaptureDeviceInput(device: mic),
               session.canAddInput(audioInput) {
                session.addInput(audioInput)
                let audio = AVCaptureAudioDataOutput()
                if session.canAddOutput(audio) {
                    audio.setSampleBufferDelegate(self, queue: frameQueue)
                    session.addOutput(audio)
                    audioOutput = audio
                }
            }
        } else {
            let output = AVCapturePhotoOutput()
            guard session.canAddOutput(output) else { throw CameraError(message: "Fotoğraf çıkışı açılamadı.") }
            session.addOutput(output)
            output.maxPhotoQualityPrioritization = .quality
            photoOutput = output
        }

        guard session.canAddOutput(frames) else { throw CameraError(message: "Canlı vizör açılamadı.") }
        session.addOutput(frames)
        videoDataOutput = frames
    }

    func resume() {
        queue.async {
            if !self.session.isRunning, !self.session.inputs.isEmpty { self.session.startRunning() }
        }
    }

    func stop() {
        stopRecording()
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    // MARK: - Ayarlar

    func apply(_ settings: ManualSettings) {
        queue.async {
            guard let device = self.device, (try? device.lockForConfiguration()) != nil else { return }
            defer { device.unlockForConfiguration() }
            let format = device.activeFormat

            let bias = min(max(settings.ev, device.minExposureTargetBias), device.maxExposureTargetBias)
            device.setExposureTargetBias(bias, completionHandler: nil)

            if settings.manualExposure, device.isExposureModeSupported(.custom) {
                var duration = CMTime(value: 1, timescale: settings.shutterDenominator)
                duration = CMTimeMaximum(duration, format.minExposureDuration)
                duration = CMTimeMinimum(duration, format.maxExposureDuration)
                let iso = min(max(settings.iso, format.minISO), format.maxISO)
                device.setExposureModeCustom(duration: duration, iso: iso, completionHandler: nil)
            } else if device.exposureMode == .custom, device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }

            if settings.manualFocus, device.isLockingFocusWithCustomLensPositionSupported {
                device.setFocusModeLocked(lensPosition: min(max(settings.focus, 0), 1), completionHandler: nil)
            } else if device.focusMode == .locked, device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }

            if settings.manualWhiteBalance, device.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
                let values = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: settings.kelvin, tint: 0)
                var gains = device.deviceWhiteBalanceGains(for: values)
                let limit = device.maxWhiteBalanceGain
                gains.redGain = min(max(gains.redGain, 1), limit)
                gains.greenGain = min(max(gains.greenGain, 1), limit)
                gains.blueGain = min(max(gains.blueGain, 1), limit)
                device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
            } else if device.whiteBalanceMode == .locked,
                      device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }
        }
    }

    /// `point` 0...1 aralığında sensör koordinatıdır. `lock`: uzun basma.
    func focus(at point: CGPoint, lock: Bool, manual: ManualSettings) {
        queue.async {
            guard let device = self.device, (try? device.lockForConfiguration()) != nil else { return }
            defer { device.unlockForConfiguration() }

            if !manual.manualFocus, device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = point
                let wanted: AVCaptureDevice.FocusMode = lock ? .autoFocus : .continuousAutoFocus
                if device.isFocusModeSupported(wanted) { device.focusMode = wanted }
            }
            if !manual.manualExposure, device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = point
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
            }
        }
    }

    // MARK: - Çekim

    func capturePhoto(preferRAW: Bool, flash: AVCaptureDevice.FlashMode, focusWait: Int = 8,
                      completion: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        queue.async {
            // Net çekim: odak hâlâ hareket ediyorsa kısa süre bekle (en fazla ~0,6 sn).
            if focusWait > 0, self.device?.isAdjustingFocus == true {
                self.queue.asyncAfter(deadline: .now() + 0.08) {
                    self.capturePhoto(preferRAW: preferRAW, flash: flash, focusWait: focusWait - 1,
                                      completion: completion)
                }
                return
            }
            guard self.session.isRunning, let output = self.photoOutput,
                  let connection = output.connection(with: .video) else {
                completion(.failure(CameraError(message: "Kamera hazır değil.")))
                return
            }
            if let angle = self.rotation?.videoRotationAngleForHorizonLevelCapture,
               connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }

            let bayer = output.availableRawPhotoPixelFormatTypes.first {
                AVCapturePhotoOutput.isBayerRAWPixelFormat($0)
            }
            let settings: AVCapturePhotoSettings
            if preferRAW, self.mode == .photo, let bayer {
                // Saf sensör verisi: Apple'ın HDR / yumuşatma / aşırı keskinleştirmesi uygulanmaz.
                settings = AVCapturePhotoSettings(rawPixelFormatType: bayer)
                settings.photoQualityPrioritization = .speed
            } else {
                if output.availablePhotoCodecTypes.contains(.hevc) {
                    settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                } else {
                    settings = AVCapturePhotoSettings()
                }
                settings.photoQualityPrioritization = .quality
                if self.mode == .photo { settings.maxPhotoDimensions = output.maxPhotoDimensions }
            }
            if output.supportedFlashModes.contains(flash) { settings.flashMode = flash }

            let id = settings.uniqueID
            let delegate = PhotoCaptureDelegate { [weak self] result in
                self?.queue.async { self?.inFlight[id] = nil }
                completion(result)
            }
            self.inFlight[id] = delegate
            output.capturePhoto(with: settings, delegate: delegate)
        }
    }

    func startRecording(completion: @escaping (Result<URL, Error>) -> Void) {
        queue.async {
            guard self.session.isRunning, self.mode == .cinematic else {
                completion(.failure(CameraError(message: "Video kaydı başlatılamadı.")))
                return
            }
            // Telefon yan tutuluyorsa videoya döndürme bilgisi yaz.
            let captureAngle = self.rotation?.videoRotationAngleForHorizonLevelCapture ?? self.previewAngle
            var delta = (captureAngle - self.previewAngle) * .pi / 180
            if self.isFront { delta = -delta }
            let audio = self.audioOutput?.recommendedAudioSettingsForAssetWriter(writingTo: .mov) as? [String: Any]
            let transform = CGAffineTransform(rotationAngle: delta)
            self.frameQueue.async {
                self.recorder = MovieRecorder(transform: transform, audioSettings: audio, completion: completion)
            }
        }
    }

    func stopRecording() {
        queue.async {
            self.frameQueue.async {
                self.recorder?.finish()
                self.recorder = nil
            }
        }
    }
}

extension CameraEngine: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        if output is AVCaptureAudioDataOutput {
            recorder?.appendAudio(sampleBuffer)
            return
        }
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        autoreleasepool {
            let image = CIImage(cvPixelBuffer: pixels)
            let current = style
            frameCount += 1
            if let request = snapshotRequest {
                snapshotRequest = nil
                let scale = 240 / max(image.extent.width, image.extent.height)
                let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                if let cg = context.createCGImage(small, from: small.extent) {
                    request(CIImage(cgImage: cg))
                }
            }
            if frameCount % 20 == 0, recorder == nil {
                analyze(image)
            }
            if current.blurBackground {
                // Özne ayırma pahalı: üç karede bir yenile.
                if lastMask == nil || frameCount % 3 == 0 {
                    lastMask = FrameRenderer.subjectMask(in: image)
                }
            }
            let shift = CGFloat((frameCount * 97) % 511)

            let shown: CIImage
            if let recorder {
                let rendered = FrameRenderer.render(image, mask: lastMask, style: current,
                                                    restoreSize: true, grainShift: shift)
                recorder.appendVideo(rendered, at: CMSampleBufferGetPresentationTimeStamp(sampleBuffer),
                                     context: context)
                shown = rendered
            } else {
                shown = FrameRenderer.render(image, mask: lastMask, style: current, grainShift: shift)
            }

            // Ekran çözünürlüğünün altına inme: vizör yumuşak görünmesin.
            let scale = min(1, 2200 / max(shown.extent.width, shown.extent.height))
            let small = shown.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            guard let cg = context.createCGImage(small, from: small.extent) else { return }
            frameHandler?(UIImage(cgImage: cg), !current.blurBackground || lastMask != nil)
        }
    }
}

// MARK: - Sahne tanıma

extension CameraEngine {
    /// Yalnızca frameQueue üzerinde çağrılır.
    private func analyze(_ image: CIImage) {
        guard let handler = sceneHandler else { return }
        let scale = 480 / max(image.extent.width, image.extent.height)
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))

        let average = small.applyingFilter("CIAreaAverage",
                                           parameters: [kCIInputExtentKey: CIVector(cgRect: small.extent)])
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(average, toBitmap: &pixel, rowBytes: 4,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        let brightness = (Double(pixel[0]) * 0.3 + Double(pixel[1]) * 0.6 + Double(pixel[2]) * 0.1) / 255
        let iso = frameDevice?.iso ?? 0

        let request = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(ciImage: small).perform([request])
        let hasFace = request.results?.contains {
            $0.boundingBox.width * $0.boundingBox.height > 0.025
        } ?? false

        let scene: SceneKind
        if brightness < 0.22 || iso > 900 {
            scene = .night
        } else if hasFace {
            scene = .portrait
        } else if brightness > 0.45, iso < 150 {
            scene = .landscape
        } else {
            scene = .general
        }

        // Titremesin diye aynı sonuç art arda iki kez gelmeli.
        if scene == pendingScene, scene != reportedScene {
            reportedScene = scene
            handler(scene)
        }
        pendingScene = scene
    }
}

struct CapturedPhoto {
    let data: Data
    let isRAW: Bool
}

final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let completion: (Result<CapturedPhoto, Error>) -> Void
    private var captured: CapturedPhoto?
    private var failure: Error?

    init(completion: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        self.completion = completion
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            failure = error
        } else if let data = photo.fileDataRepresentation() {
            captured = CapturedPhoto(data: data, isRAW: photo.isRawPhoto)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        if let captured {
            completion(.success(captured))
        } else {
            let reason: Error = error ?? failure ?? CameraError(message: "Fotoğraf alınamadı.")
            completion(.failure(reason))
        }
    }
}
