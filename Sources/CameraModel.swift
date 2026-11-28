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
    @Published private(set) var lens: Lens? {
        didSet { pushStyle() }
    }
    @Published private(set) var info = CameraInfo()
    @Published private(set) var isReady = false
    @Published private(set) var recordingStart: Date?
    @Published private(set) var pending = 0
    @Published private(set) var lastPhoto: UIImage?
    @Published private(set) var message: String?
    @Published private(set) var permissionDenied = false
    @Published private(set) var blink = false

    @Published var look: Look = Look(rawValue: UserDefaults.standard.string(forKey: "look") ?? "") ?? .natural {
        didSet {
            UserDefaults.standard.set(look.rawValue, forKey: "look")
            pushStyle()
        }
    }
    // RAW isteğe bağlı: varsayılan olarak Apple'ın yüksek çözünürlüklü çekimi kullanılır.
    @Published var useRAW: Bool = UserDefaults.standard.bool(forKey: "useRAW2") {
        didSet { UserDefaults.standard.set(useRAW, forKey: "useRAW2") }
    }
    @Published var keepDNG: Bool = UserDefaults.standard.bool(forKey: "dng") {
        didSet { UserDefaults.standard.set(keepDNG, forKey: "dng") }
    }
    @Published var flash: AVCaptureDevice.FlashMode = .off
    @Published var aperture: Float = 2.0 {
        didSet { pushStyle() }
    }
    @Published var manual = ManualSettings() {
        didSet { if manual != oldValue { engine.apply(manual) } }
    }
    @Published var adjust: Adjustments = CameraModel.savedAdjustments() {
        didSet {
            if let data = try? JSONEncoder().encode(adjust) {
                UserDefaults.standard.set(data, forKey: "adjust")
            }
            pushStyle()
        }
    }
    @Published var effect: Effect = .off {
        didSet { pushStyle() }
    }
    @Published var aspect: Aspect = Aspect(rawValue: UserDefaults.standard.string(forKey: "aspect") ?? "")
        ?? .fourThree {
        didSet {
            UserDefaults.standard.set(aspect.rawValue, forKey: "aspect")
            pushStyle()
        }
    }
    @Published var bokeh: Bokeh = .soft {
        didSet { pushStyle() }
    }
    @Published var backgroundDim: Float = 0 {
        didSet { pushStyle() }
    }
    /// FOTO modunda da arka plan derinliği.
    @Published var photoDepth = false {
        didSet { pushStyle() }
    }
    @Published var timerSeconds = 0
    @Published private(set) var countdown = 0
    private var countdownID = 0
    @Published var showGrid: Bool = UserDefaults.standard.bool(forKey: "grid") {
        didSet { UserDefaults.standard.set(showGrid, forKey: "grid") }
    }
    @Published var keepOriginal: Bool = UserDefaults.standard.bool(forKey: "original") {
        didSet { UserDefaults.standard.set(keepOriginal, forKey: "original") }
    }

    var isRecording: Bool { recordingStart != nil }
    var blursBackground: Bool { mode != .photo || photoDepth }

    private var style: Style {
        Style(look: look, adjust: adjust, effect: effect, crop: lens?.crop ?? 1,
              aspect: mode == .cinematic ? nil : aspect, blurBackground: blursBackground,
              aperture: aperture, bokeh: bokeh, backgroundDim: backgroundDim)
    }

    private static func savedAdjustments() -> Adjustments {
        guard let data = UserDefaults.standard.data(forKey: "adjust"),
              let saved = try? JSONDecoder().decode(Adjustments.self, from: data) else {
            return Adjustments()
        }
        return saved
    }

    func resetAdjustments() {
        adjust = Adjustments()
    }

    private func pushStyle() {
        engine.setStyle(style)
    }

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
        cancelCountdown()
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
        let sameHardware = newLens.deviceType == lens?.deviceType
        lens = newLens
        if !sameHardware { reconfigure() }
    }

    private func reloadLenses() {
        lenses = CameraEngine.lenses(position: position, mode: mode)
        lens = lenses.first { $0.label == "1" } ?? lenses.first
        reconfigure()
    }

    private func reconfigure() {
        guard started, let lens else { return }
        cancelCountdown()
        isReady = false
        message = nil
        generation += 1
        let current = generation
        manual = ManualSettings()
        pushStyle()
        engine.configure(mode: mode, lens: lens, position: position) { result in
            DispatchQueue.main.async {
                guard current == self.generation else { return }
                switch result {
                case .success(let info):
                    self.info = info
                    self.isReady = true
                case .failure(let error):
                    // Kurulum hatası ekranda kalır: ne olduğu görülebilsin.
                    self.message = "Hata: \(error.localizedDescription)"
                }
            }
        }
    }

    func focus(at point: CGPoint, lock: Bool) {
        engine.focus(at: point, lock: lock, manual: manual)
    }

    func dismissMessage() {
        message = nil
    }

    // MARK: - Deklanşör

    func shutter() {
        guard isReady else { return }
        if countdown > 0 {
            cancelCountdown()
        } else if timerSeconds > 0, !isRecording {
            countdownID += 1
            countdown = timerSeconds
            tick(countdownID)
        } else {
            fire()
        }
    }

    private func fire() {
        if mode == .cinematic {
            toggleRecording()
        } else {
            takePhoto()
        }
    }

    private func tick(_ id: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard id == self.countdownID else { return }
            self.countdown -= 1
            if self.countdown > 0 {
                self.tick(id)
            } else if self.isReady {
                self.fire()
            }
        }
    }

    private func cancelCountdown() {
        countdownID += 1
        countdown = 0
    }

    private func takePhoto() {
        // Bellek taşmasın diye aynı anda en fazla 3 fotoğraf işlenir.
        guard pending < 3 else { return }
        pending += 1
        blink = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.blink = false }

        let options = ProcessingOptions(style: style, keepDNG: keepDNG, keepOriginal: keepOriginal)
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
                self.message = "Hata: \(error.localizedDescription)"
            }
        }
    }

    private func toggleRecording() {
        if isRecording {
            engine.stopRecording()
            return
        }
        recordingStart = Date()
        engine.startRecording { result in
            DispatchQueue.main.async { self.recordingStart = nil }
            switch result {
            case .failure(let error):
                DispatchQueue.main.async { self.message = "Hata: \(error.localizedDescription)" }
            case .success(let url):
                Library.saveVideo(url) { error in
                    DispatchQueue.main.async {
                        if let error {
                            self.message = "Hata: \(error.localizedDescription)"
                        } else {
                            self.show("Video Fotoğraflar'a kaydedildi.")
                        }
                    }
                }
            }
        }
    }

    private func show(_ text: String) {
        message = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) {
            if self.message == text { self.message = nil }
        }
    }
}
