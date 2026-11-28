import AVFoundation
import CoreImage
import Photos
import SwiftUI

/// Arayüz durumu. `@Published` alanlar yalnızca ana iş parçacığında değiştirilir.
final class CameraModel: ObservableObject {
    let engine = CameraEngine()
    private let processor = PhotoProcessor()
    private var started = false
    private var generation = 0
    private var countdownID = 0

    // MARK: - Kamera durumu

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
    @Published private(set) var lastOriginal: UIImage?
    @Published private(set) var message: String?
    @Published private(set) var permissionDenied = false
    @Published private(set) var blink = false
    @Published private(set) var countdown = 0

    // MARK: - Görünüm ayarları

    @Published var look: Look = Look(rawValue: UserDefaults.standard.string(forKey: "look") ?? "") ?? .natural {
        didSet {
            UserDefaults.standard.set(look.rawValue, forKey: "look")
            pushStyle()
        }
    }
    @Published var adjust: Adjustments = CameraModel.load(Adjustments.self, "adjust") ?? Adjustments() {
        didSet {
            CameraModel.save(adjust, "adjust")
            pushStyle()
        }
    }
    @Published var effect: Effect = .off {
        didSet { pushStyle() }
    }
    @Published var aperture: Float = 2.0 {
        didSet { pushStyle() }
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
    @Published var aspect: Aspect = Aspect(rawValue: UserDefaults.standard.string(forKey: "aspect") ?? "")
        ?? .fourThree {
        didSet {
            UserDefaults.standard.set(aspect.rawValue, forKey: "aspect")
            pushStyle()
        }
    }

    // MARK: - Presetler

    @Published private(set) var activePresetID: String? =
        UserDefaults.standard.string(forKey: "preset") ?? Preset.autoID {
        didSet { UserDefaults.standard.set(activePresetID ?? "", forKey: "preset") }
    }
    @Published private(set) var customPresets: [Preset] = CameraModel.load([Preset].self, "custom") ?? [] {
        didSet { CameraModel.save(customPresets, "custom") }
    }
    @Published private(set) var scene: SceneKind?
    @Published private(set) var thumbnails: [String: UIImage] = [:]

    // MARK: - Çekim seçenekleri

    @Published var flash: AVCaptureDevice.FlashMode = .off
    @Published var timerSeconds = 0
    @Published var manual = ManualSettings() {
        didSet { if manual != oldValue { engine.apply(manual) } }
    }
    // RAW isteğe bağlı: varsayılan olarak Apple'ın yüksek çözünürlüklü çekimi kullanılır.
    @Published var useRAW: Bool = UserDefaults.standard.bool(forKey: "useRAW2") {
        didSet { UserDefaults.standard.set(useRAW, forKey: "useRAW2") }
    }
    @Published var keepDNG: Bool = UserDefaults.standard.bool(forKey: "dng") {
        didSet { UserDefaults.standard.set(keepDNG, forKey: "dng") }
    }
    @Published var keepOriginal: Bool = UserDefaults.standard.bool(forKey: "original") {
        didSet { UserDefaults.standard.set(keepOriginal, forKey: "original") }
    }
    /// Üç kare çekip en netini saklar.
    @Published var bestShot: Bool = (UserDefaults.standard.object(forKey: "best") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(bestShot, forKey: "best") }
    }
    @Published var showGrid: Bool = UserDefaults.standard.bool(forKey: "grid") {
        didSet { UserDefaults.standard.set(showGrid, forKey: "grid") }
    }

    var isRecording: Bool { recordingStart != nil }
    var blursBackground: Bool { mode != .photo || photoDepth }
    var allPresets: [Preset] { Preset.builtIn + customPresets }

    var presetTitle: String {
        if activePresetID == Preset.autoID {
            if let scene { return "Otomatik · \(scene.title)" }
            return "Otomatik"
        }
        return allPresets.first { $0.id == activePresetID }?.name ?? "Özel"
    }

    private var style: Style {
        Style(look: look, adjust: adjust, effect: effect, crop: lens?.crop ?? 1,
              aspect: mode == .cinematic ? nil : aspect, blurBackground: blursBackground,
              aperture: aperture, bokeh: bokeh, backgroundDim: backgroundDim)
    }

    private func pushStyle() {
        engine.setStyle(style)
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    // MARK: - Preset işlemleri

    func select(preset: Preset) {
        activePresetID = preset.id
        if preset.id == Preset.autoID {
            scene = nil
            apply(.crisp)
            engine.resetScene()
        } else {
            apply(preset)
        }
    }

    private func apply(_ preset: Preset) {
        look = preset.look
        adjust = preset.adjust
        effect = preset.effect
        photoDepth = preset.depth
        aperture = preset.aperture
        bokeh = preset.bokeh
        backgroundDim = preset.dim
    }

    /// Kullanıcı elle bir şey değiştirdi: preset (ve otomatik mod) devreden çıkar.
    func edited() {
        if activePresetID != nil { activePresetID = nil }
    }

    func saveCurrentAsPreset() {
        let number = customPresets.count + 1
        let preset = Preset(id: UUID().uuidString, name: "Benim \(number)", icon: "star.fill",
                            look: look, adjust: adjust, effect: effect, depth: photoDepth,
                            aperture: aperture, bokeh: bokeh, dim: backgroundDim)
        customPresets.append(preset)
        activePresetID = preset.id
        show("\(preset.name) kaydedildi. Silmek için karta uzun bas.")
        refreshThumbnails()
    }

    func delete(preset: Preset) {
        customPresets.removeAll { $0.id == preset.id }
        if activePresetID == preset.id { activePresetID = nil }
    }

    private func sceneChanged(_ newScene: SceneKind) {
        guard activePresetID == Preset.autoID, !isRecording, countdown == 0 else { return }
        scene = newScene
        apply(newScene.preset)
    }

    func refreshThumbnails() {
        let presets = allPresets
        engine.snapshot { sample in
            var styles: [String: Style] = [:]
            for look in Look.allCases {
                var style = Style()
                style.look = look
                style.aspect = .square
                styles["look-\(look.rawValue)"] = style
            }
            for preset in presets {
                styles["preset-\(preset.id)"] = Style(look: preset.look, adjust: preset.adjust,
                                                      effect: preset.effect, aspect: .square)
            }
            self.processor.thumbnails(of: sample, styles: styles) { images in
                DispatchQueue.main.async { self.thumbnails = images }
            }
        }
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
                self.engine.setSceneHandler { scene in
                    DispatchQueue.main.async { self.sceneChanged(scene) }
                }
                if let preset = self.allPresets.first(where: { $0.id == self.activePresetID }) {
                    self.select(preset: preset)
                }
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
        // Bellek taşmasın diye aynı anda en fazla 2 çekim işlenir.
        guard pending < 2 else { return }
        pending += 1
        blink = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.blink = false }

        let options = ProcessingOptions(style: style, keepDNG: keepDNG, keepOriginal: keepOriginal)
        // Flaşla üç kare çekilmez.
        let count = bestShot && flash == .off ? 3 : 1
        capture(remaining: count, collected: [], preferRAW: useRAW, flash: flash, options: options)
    }

    private func capture(remaining: Int, collected: [CapturedPhoto], preferRAW: Bool,
                         flash: AVCaptureDevice.FlashMode, options: ProcessingOptions) {
        engine.capturePhoto(preferRAW: preferRAW, flash: flash) { result in
            var photos = collected
            switch result {
            case .success(let photo):
                photos.append(photo)
                if remaining > 1 {
                    self.capture(remaining: remaining - 1, collected: photos, preferRAW: preferRAW,
                                 flash: flash, options: options)
                    return
                }
            case .failure(let error):
                if photos.isEmpty {
                    self.finishPhoto(.failure(error))
                    return
                }
            }
            self.processor.process(photos, options: options) { self.finishPhoto($0) }
        }
    }

    private func finishPhoto(_ result: Result<ProcessedResult, Error>) {
        DispatchQueue.main.async {
            self.pending -= 1
            switch result {
            case .success(let processed):
                self.lastPhoto = processed.preview
                self.lastOriginal = processed.original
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
