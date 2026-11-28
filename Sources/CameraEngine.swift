import AVFoundation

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
    /// Donanıma verilen zoom (Bayer RAW için 1 kalmalı).
    var deviceZoom: CGFloat = 1
    /// Çekimden sonra ortadan kırpma oranı.
    var crop: CGFloat = 1
    var id: String { label }
}

struct CameraInfo {
    var hasBayerRAW = false
    var hasDepth = false
    var hasFlash = false
    var evRange: ClosedRange<Float> = -2...2
    var isoRange: ClosedRange<Float> = 50...3200
    var apertureRange: ClosedRange<Float>?
    var aperture: Float = 2.8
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

/// AVFoundation ile ilgili her şey. Tüm durum `queue` üzerinde yaşar.
final class CameraEngine: NSObject {
    let session = AVCaptureSession()

    private let queue = DispatchQueue(label: "prokamera.session")
    private var device: AVCaptureDevice?
    private var videoInput: AVCaptureDeviceInput?
    private var photoOutput: AVCapturePhotoOutput?
    private var movieOutput: AVCaptureMovieFileOutput?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var mode: CaptureMode = .photo
    private var inFlight: [Int64: PhotoCaptureDelegate] = [:]
    private var recordingFinished: ((URL, Error?) -> Void)?

    // MARK: - Lensler

    static func lenses(mode: CaptureMode, position: AVCaptureDevice.Position) -> [Lens] {
        func exists(_ type: AVCaptureDevice.DeviceType) -> Bool {
            AVCaptureDevice.default(type, for: .video, position: position) != nil
        }

        if position == .front {
            if mode != .photo, exists(.builtInTrueDepthCamera) {
                return [Lens(label: "1", deviceType: .builtInTrueDepthCamera)]
            }
            return [Lens(label: "1", deviceType: .builtInWideAngleCamera)]
        }

        // Telefoto büyütmesi: üçlü kameranın geçiş noktalarından hesaplanır.
        var tele: CGFloat?
        if exists(.builtInTelephotoCamera),
           let triple = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back) {
            let factors = triple.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat($0.doubleValue) }
            if factors.count == 2, factors[0] > 0 { tele = factors[1] / factors[0] }
        }
        func name(_ value: CGFloat) -> String { String(Int(value.rounded())) }

        switch mode {
        case .photo:
            var list: [Lens] = []
            if exists(.builtInUltraWideCamera) {
                list.append(Lens(label: "0.5", deviceType: .builtInUltraWideCamera))
            }
            list.append(Lens(label: "1", deviceType: .builtInWideAngleCamera))
            list.append(Lens(label: "2", deviceType: .builtInWideAngleCamera, crop: 2))
            if let tele {
                list.append(Lens(label: name(tele), deviceType: .builtInTelephotoCamera))
                list.append(Lens(label: name(tele * 2), deviceType: .builtInTelephotoCamera, crop: 2))
            }
            return list

        case .portrait:
            var list: [Lens] = []
            if let dual = AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back) {
                let wide = CGFloat(dual.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue ?? 2)
                list.append(Lens(label: "1", deviceType: .builtInDualWideCamera, deviceZoom: wide))
                list.append(Lens(label: "2", deviceType: .builtInDualWideCamera, deviceZoom: wide, crop: 2))
            } else {
                list.append(Lens(label: "1", deviceType: .builtInWideAngleCamera))
            }
            if let tele {
                list.append(Lens(label: name(tele), deviceType: .builtInTelephotoCamera))
            }
            return list

        case .cinematic:
            return [Lens(label: "1", deviceType: .builtInDualWideCamera, deviceZoom: 2)]
        }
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
        try buildGraph(device: device, mode: mode)

        // Aşağısı, oturum yeni biçime geçtikten sonra ayarlanmalı.
        var info = CameraInfo()
        try device.lockForConfiguration()
        let zoom = min(max(lens.deviceZoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
        device.videoZoomFactor = zoom
        device.unlockForConfiguration()

        if let output = photoOutput {
            if mode == .photo,
               let largest = device.activeFormat.supportedMaxPhotoDimensions.max(by: {
                   Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height)
               }) {
                output.maxPhotoDimensions = largest
            }
            info.hasBayerRAW = output.availableRawPhotoPixelFormatTypes.contains {
                AVCapturePhotoOutput.isBayerRAWPixelFormat($0)
            }
            info.hasDepth = output.isDepthDataDeliveryEnabled
            info.hasFlash = output.supportedFlashModes.contains(.on)
        }

        let evLow = max(device.minExposureTargetBias, -3)
        let evHigh = min(device.maxExposureTargetBias, 3)
        if evLow < evHigh { info.evRange = evLow...evHigh }
        let format = device.activeFormat
        if format.minISO < format.maxISO { info.isoRange = format.minISO...format.maxISO }

        switch mode {
        case .portrait:
            info.apertureRange = 1.4...8
            info.aperture = 2.2
        case .cinematic:
            if format.minSimulatedAperture > 0, format.minSimulatedAperture < format.maxSimulatedAperture {
                info.apertureRange = format.minSimulatedAperture...format.maxSimulatedAperture
                info.aperture = format.defaultSimulatedAperture
            }
        case .photo:
            break
        }

        rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        return info
    }

    private func buildGraph(device: AVCaptureDevice, mode: CaptureMode) throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        self.device = nil
        videoInput = nil
        photoOutput = nil
        movieOutput = nil

        session.sessionPreset = mode == .cinematic ? .high : .photo

        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw CameraError(message: "Kamera açılamadı.") }
        session.addInput(input)
        self.device = device
        videoInput = input

        if mode == .cinematic {
            try addCinematicOutputs(device: device, input: input)
        } else {
            let output = AVCapturePhotoOutput()
            guard session.canAddOutput(output) else { throw CameraError(message: "Fotoğraf çıkışı açılamadı.") }
            session.addOutput(output)
            output.maxPhotoQualityPrioritization = .quality
            if mode == .portrait, output.isDepthDataDeliverySupported {
                output.isDepthDataDeliveryEnabled = true
                if output.isPortraitEffectsMatteDeliverySupported {
                    output.isPortraitEffectsMatteDeliveryEnabled = true
                }
            }
            photoOutput = output
        }
    }

    private func addCinematicOutputs(device: AVCaptureDevice, input: AVCaptureDeviceInput) throws {
        let formats = device.formats.filter { $0.isCinematicVideoCaptureSupported }
        let uhd = formats.first {
            CMVideoFormatDescriptionGetDimensions($0.formatDescription).width == 3840
        }
        guard let format = uhd ?? formats.last else {
            throw CameraError(message: "Bu kamera sinematik çekimi desteklemiyor.")
        }
        try device.lockForConfiguration()
        device.activeFormat = format
        device.unlockForConfiguration()

        if let mic = AVCaptureDevice.default(for: .audio),
           let audio = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(audio) {
            session.addInput(audio)
        }

        let output = AVCaptureMovieFileOutput()
        guard session.canAddOutput(output) else { throw CameraError(message: "Video çıkışı açılamadı.") }
        session.addOutput(output)

        guard input.isCinematicVideoCaptureSupported else {
            throw CameraError(message: "Sinematik çekim etkinleştirilemedi.")
        }
        input.isCinematicVideoCaptureEnabled = true
        input.simulatedAperture = format.defaultSimulatedAperture

        if let connection = output.connection(with: .video), connection.isVideoStabilizationSupported {
            connection.preferredVideoStabilizationMode = .cinematicExtended
        }
        movieOutput = output
    }

    func resume() {
        queue.async {
            if !self.session.isRunning, !self.session.inputs.isEmpty { self.session.startRunning() }
        }
    }

    func stop() {
        queue.async {
            if self.movieOutput?.isRecording == true { self.movieOutput?.stopRecording() }
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    // MARK: - Ayarlar

    func setAperture(_ value: Float) {
        queue.async {
            guard self.mode == .cinematic, let input = self.videoInput,
                  self.movieOutput?.isRecording != true else { return }
            let format = input.device.activeFormat
            input.simulatedAperture = min(max(value, format.minSimulatedAperture), format.maxSimulatedAperture)
        }
    }

    func apply(_ settings: ManualSettings) {
        queue.async {
            guard let device = self.device, (try? device.lockForConfiguration()) != nil else { return }
            defer { device.unlockForConfiguration() }
            let format = device.activeFormat

            let bias = min(max(settings.ev, device.minExposureTargetBias), device.maxExposureTargetBias)
            device.setExposureTargetBias(bias, completionHandler: nil)

            // Sinematik modda yalnızca pozlama telafisi: odağı sistem yönetir.
            guard self.mode != .cinematic else { return }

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

            if self.mode == .cinematic {
                if lock {
                    device.setCinematicVideoFixedFocus(at: point, focusMode: .strong)
                } else {
                    device.setCinematicVideoTrackingFocus(at: point, focusMode: .strong)
                }
                return
            }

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

    private func applyRotation(to output: AVCaptureOutput) {
        guard let angle = rotation?.videoRotationAngleForHorizonLevelCapture,
              let connection = output.connection(with: .video),
              connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }

    func capturePhoto(preferRAW: Bool, flash: AVCaptureDevice.FlashMode,
                      completion: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        queue.async {
            guard self.session.isRunning, let output = self.photoOutput,
                  output.connection(with: .video) != nil else {
                completion(.failure(CameraError(message: "Kamera hazır değil.")))
                return
            }
            self.applyRotation(to: output)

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
                if output.isDepthDataDeliveryEnabled {
                    settings.isDepthDataDeliveryEnabled = true
                    settings.isPortraitEffectsMatteDeliveryEnabled = output.isPortraitEffectsMatteDeliveryEnabled
                }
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

    func startRecording(completion: @escaping (URL, Error?) -> Void) {
        queue.async {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("sinematik-\(UUID().uuidString).mov")
            guard self.session.isRunning, let output = self.movieOutput, !output.isRecording,
                  output.connection(with: .video) != nil else {
                completion(url, CameraError(message: "Video kaydı başlatılamadı."))
                return
            }
            self.applyRotation(to: output)
            self.recordingFinished = completion
            output.startRecording(to: url, recordingDelegate: self)
        }
    }

    func stopRecording() {
        queue.async { self.movieOutput?.stopRecording() }
    }
}

extension CameraEngine: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        // Bazı hatalarda (ör. depolama doldu) dosya yine de kullanılabilir.
        var failure = error
        if let error, (error as NSError).userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true {
            failure = nil
        }
        queue.async {
            self.recordingFinished?(outputFileURL, failure)
            self.recordingFinished = nil
        }
    }
}

struct CapturedPhoto {
    let data: Data
    let isRAW: Bool
}

final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let completion: (Result<CapturedPhoto, Error>) -> Void
    private var photo: CapturedPhoto?
    private var failure: Error?

    init(completion: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        self.completion = completion
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            failure = error
        } else if let data = photo.fileDataRepresentation() {
            self.photo = CapturedPhoto(data: data, isRAW: photo.isRawPhoto)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        if let photo {
            completion(.success(photo))
        } else {
            completion(.failure(error ?? failure ?? CameraError(message: "Fotoğraf alınamadı.")))
        }
    }
}
