import AVFoundation
import Photos
import SwiftUI

/// Arayüz durumu. `@Published` alanlar yalnızca ana iş parçacığında değiştirilir.
final class CameraModel: ObservableObject {
    let engine = CameraEngine()
    private let processor = PhotoProcessor()
    private var started = false
    private var generation = 0

    @Published private(set) var mode: CaptureMode = .photo
    @Published private(set) var position: AVCaptureDevice.Position = .back
    @Published private(set) var lenses: [Lens] = []
    @Published private(set) var lens: Lens?
    @Published private(set) var info = CameraInfo()
    @Published private(set) var isReady = false
    @Published private(set) var recordingStart: Date?
    @Published private(set) var pending = 0
    @Published private(set) var lastPhoto: UIImage?
    @Published private(set) var message: String?
    @Published private(set) var permissionDenied = false
    @Published private(set) var blink = false

    @Published var look: Look = Look(rawValue: UserDefaults.standard.string(forKey: "look") ?? "") ?? .natural {
        didSet { UserDefaults.standard.set(look.rawValue, forKey: "look") }
    }
    @Published var useRAW: Bool = (UserDefaults.standard.object(forKey: "raw") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(useRAW, forKey: "raw") }
    }
    @Published var keepDNG: Bool = UserDefaults.standard.bool(forKey: "dng") {
        didSet { UserDefaults.standard.set(keepDNG, forKey: "dng") }
    }
    @Published var flash: AVCaptureDevice.FlashMode = .off
    @Published var aperture: Float = 2.2 {
        didSet { if mode == .cinematic { engine.setAperture(aperture) } }
    }
    @Published var manual = ManualSettings() {
        didSet { if manual != oldValue { engine.apply(manual) } }
    }

    var isRecording: Bool { recordingStart != nil }

    // MARK: - Yaşam döngüsü

    func activate() {
        if started {
            engine.resume()
            return
        }
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                guard granted else {
                    self.permissionDenied = true
                    return
                }
                guard !self.started else { return }
                self.started = true
                self.permissionDenied = false
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { _ in }
                self.reloadLenses()
            }
        }
    }

    func deactivate() {
        engine.stop()
    }

    // MARK: - Seçimler

    func select(mode newMode: CaptureMode) {
        guard newMode != mode, !isRecording else { return }
        mode = newMode
        isReady = false
        if newMode == .cinematic {
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                DispatchQueue.main.async { self.reloadLenses() }
            }
        } else {
            reloadLenses()
        }
    }

    func flip() {
        guard !isRecording else { return }
        position = position == .back ? .front : .back
        reloadLenses()
    }

    func select(lens newLens: Lens) {
        guard newLens != lens, !isRecording else { return }
        let sameHardware = newLens.deviceType == lens?.deviceType && newLens.deviceZoom == lens?.deviceZoom
        lens = newLens
        if !sameHardware { reconfigure() }
    }

    private func reloadLenses() {
        lenses = CameraEngine.lenses(mode: mode, position: position)
        lens = lenses.first { $0.label == "1" } ?? lenses.first
        reconfigure()
    }

    private func reconfigure() {
        guard started, let lens else { return }
        isReady = false
        generation += 1
        let current = generation
        manual = ManualSettings()
        engine.configure(mode: mode, lens: lens, position: position) { result in
            DispatchQueue.main.async {
                guard current == self.generation else { return }
                switch result {
                case .success(let info):
                    self.info = info
                    self.aperture = info.aperture
                    self.isReady = true
                case .failure(let error):
                    self.show(error.localizedDescription)
                }
            }
        }
    }

    func focus(at point: CGPoint, lock: Bool) {
        engine.focus(at: point, lock: lock, manual: manual)
    }

    // MARK: - Deklanşör

    func shutter() {
        guard isReady else { return }
        if mode == .cinematic {
            toggleRecording()
        } else {
            takePhoto()
        }
    }

    private func takePhoto() {
        // Bellek taşmasın diye aynı anda en fazla 3 fotoğraf işlenir.
        guard pending < 3, let lens else { return }
        pending += 1
        blink = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.blink = false }

        let options = ProcessingOptions(look: look, crop: lens.crop, portrait: mode == .portrait,
                                        aperture: aperture, keepDNG: keepDNG)
        engine.capturePhoto(preferRAW: useRAW, flash: flash) { result in
            switch result {
            case .failure(let error):
                self.finishPhoto(.failure(error))
            case .success(let photo):
                self.processor.process(photo, options: options) { self.finishPhoto($0) }
            }
        }
    }

    private func finishPhoto(_ result: Result<ProcessedResult, Error>) {
        DispatchQueue.main.async {
            self.pending -= 1
            switch result {
            case .success(let processed):
                self.lastPhoto = processed.preview
                if let note = processed.note { self.show(note) }
            case .failure(let error):
                self.show(error.localizedDescription)
            }
        }
    }

    private func toggleRecording() {
        if isRecording {
            engine.stopRecording()
            return
        }
        recordingStart = Date()
        engine.startRecording { url, error in
            if let error {
                DispatchQueue.main.async {
                    self.recordingStart = nil
                    self.show(error.localizedDescription)
                }
                return
            }
            Library.saveVideo(url) { saveError in
                DispatchQueue.main.async {
                    self.show(saveError?.localizedDescription ?? "Video Fotoğraflar'a kaydedildi.")
                }
            }
            DispatchQueue.main.async { self.recordingStart = nil }
        }
    }

    private func show(_ text: String) {
        message = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) {
            if self.message == text { self.message = nil }
        }
    }
}
