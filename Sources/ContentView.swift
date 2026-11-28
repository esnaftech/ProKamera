import AVFoundation
import AVKit
import SwiftUI

enum ToolTab: String, CaseIterable, Identifiable {
    case filter = "Filtre"
    case effect = "Efekt"
    case adjust = "Ayar"
    case depth = "Derinlik"
    var id: String { rawValue }
}

struct ContentView: View {
    @StateObject private var model = CameraModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var tool: ToolTab = .filter
    @State private var showPanel = false
    @State private var showPro = false
    @State private var showReview = false
    @State private var hasSubject = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if model.permissionDenied {
                permissionView
            } else {
                VStack(spacing: 8) {
                    topBar
                    viewfinder
                    toolBar
                    toolStrip
                    modeBar
                    shutterBar
                }
                .padding(.bottom, 4)
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        // Kamera Denetimi düğmesi ve ses tuşları deklanşör olur.
        .onCameraCaptureEvent { event in
            if event.phase == .ended { model.shutter() }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            model.activate()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.activate() }
            if phase == .background { model.deactivate() }
        }
        .fullScreenCover(isPresented: $showReview) {
            ReviewView(image: model.lastPhoto)
        }
    }

    // MARK: - Üst çubuk

    private var topBar: some View {
        HStack(spacing: 10) {
            if model.mode != .cinematic, model.info.hasFlash {
                Button {
                    model.flash = model.flash == .off ? .auto : (model.flash == .auto ? .on : .off)
                } label: {
                    Image(systemName: model.flash == .off ? "bolt.slash.fill"
                          : (model.flash == .auto ? "bolt.badge.automatic.fill" : "bolt.fill"))
                        .foregroundStyle(model.flash == .off ? Color.white : Color.yellow)
                }
            }
            chip(model.timerSeconds == 0 ? "⏱" : "⏱ \(model.timerSeconds)", on: model.timerSeconds > 0) {
                model.timerSeconds = model.timerSeconds == 0 ? 3 : (model.timerSeconds == 3 ? 10 : 0)
            }
            chip("#", on: model.showGrid) { model.showGrid.toggle() }
            if model.mode != .cinematic {
                chip(model.aspect.rawValue, on: false) { nextAspect() }
            }
            // Yeni sürümün yüklendiğini anlamak için.
            Text("v3").font(.caption2).foregroundStyle(.secondary)
            Spacer()
            if let start = model.recordingStart {
                Text(start, style: .timer)
                    .font(.footnote.monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.red, in: Capsule())
            }
            if model.mode == .photo, model.info.hasBayerRAW {
                chip("RAW", on: model.useRAW) { model.useRAW.toggle() }
            }
            chip("PRO", on: showPro) {
                showPro.toggle()
                if showPro { showPanel = false }
            }
        }
        .font(.title3)
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(height: 34)
    }

    private func nextAspect() {
        let all = Aspect.allCases
        let index = all.firstIndex(of: model.aspect) ?? 0
        model.aspect = all[(index + 1) % all.count]
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .foregroundStyle(on ? Color.black : Color.white)
                .background(on ? Color.yellow : Color.white.opacity(0.15), in: Capsule())
        }
    }

    // MARK: - Vizör

    private var viewfinderRatio: CGFloat {
        model.mode == .cinematic ? 9.0 / 16.0 : 1 / model.aspect.ratio
    }

    private var viewfinder: some View {
        CameraPreview(engine: model.engine,
                      crop: model.lens?.crop ?? 1,
                      resetKey: "\(model.mode.rawValue)-\(model.position.rawValue)-\(model.lens?.label ?? "")",
                      onSubject: { hasSubject = $0 },
                      onFocus: { point, lock in model.focus(at: point, lock: lock) })
            .overlay { if model.showGrid { grid } }
            .overlay { if model.blink { Color.black } }
            .overlay { countdownView }
            .aspectRatio(viewfinderRatio, contentMode: .fit)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .top) { messageView }
            .overlay(alignment: .bottom) { viewfinderControls }
    }

    private var grid: some View {
        GeometryReader { proxy in
            Path { path in
                let size = proxy.size
                for i in 1...2 {
                    let x = size.width * CGFloat(i) / 3
                    let y = size.height * CGFloat(i) / 3
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                }
            }
            .stroke(Color.white.opacity(0.45), lineWidth: 0.7)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var countdownView: some View {
        if model.countdown > 0 {
            Text("\(model.countdown)")
                .font(.system(size: 110, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .shadow(radius: 8)
                .allowsHitTesting(false)
        }
    }

    private var messageView: some View {
        VStack(spacing: 6) {
            if let message = model.message {
                Text(message)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .padding(10)
                    .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 10))
                    .onTapGesture { model.dismissMessage() }
            }
            if model.blursBackground, !hasSubject {
                Text("Özne aranıyor: bir kişiye ya da yakındaki nesneye doğrult")
                    .font(.caption)
                    .padding(8)
                    .background(.black.opacity(0.6), in: Capsule())
            }
        }
        .padding(10)
    }

    private var viewfinderControls: some View {
        VStack(spacing: 8) {
            if showPro {
                proPanel
            } else if showPanel, tool == .adjust {
                adjustPanel
            } else if showPanel, tool == .depth {
                depthPanel
            }
            if model.lenses.count > 1 {
                HStack(spacing: 8) {
                    ForEach(model.lenses) { lens in
                        let selected = lens == model.lens
                        Button {
                            model.select(lens: lens)
                        } label: {
                            Text(selected ? "\(lens.label)×" : lens.label)
                                .font(.footnote.bold())
                                .foregroundStyle(selected ? Color.yellow : Color.white)
                                .frame(width: 38, height: 38)
                                .background(.black.opacity(0.5), in: Circle())
                        }
                    }
                }
            }
        }
        .padding(.bottom, 8)
    }

    // MARK: - Paneller

    private var adjustPanel: some View {
        panel {
            ScrollView {
                VStack(spacing: 2) {
                    adjustRow("Efekt gücü", $model.adjust.intensity, 0...1)
                    adjustRow("Netlik", $model.adjust.sharpness, 0...1)
                    adjustRow("Detay", $model.adjust.clarity, 0...1)
                    adjustRow("Kumlanma sil", $model.adjust.denoise, 0...1)
                    adjustRow("Pozlama", $model.adjust.exposure, -1.5...1.5)
                    adjustRow("Kontrast", $model.adjust.contrast, -1...1)
                    adjustRow("Doygunluk", $model.adjust.saturation, -1...1)
                    adjustRow("Sıcaklık", $model.adjust.warmth, -1...1)
                    adjustRow("Parlaklık kıs", $model.adjust.highlights, 0...1)
                    adjustRow("Gölgeler", $model.adjust.shadows, -1...1)
                    adjustRow("Film greni", $model.adjust.grain, 0...1)
                    adjustRow("Köşe karartma", $model.adjust.vignette, 0...1)
                    Button("Sıfırla") { model.resetAdjustments() }
                        .padding(.top, 4)
                }
            }
            .frame(height: 210)
        }
    }

    private var depthPanel: some View {
        panel {
            VStack(spacing: 6) {
                if model.mode == .photo {
                    Toggle("Fotoğrafta derinlik", isOn: $model.photoDepth)
                }
                if model.blursBackground {
                    sliderRow("Diyafram", value: String(format: "f/%.1f", model.aperture)) {
                        Slider(value: $model.aperture, in: 1.2...8)
                    }
                    adjustRow("Arka karart", $model.backgroundDim, 0...1)
                    Picker("Bulanıklık", selection: $model.bokeh) {
                        ForEach(Bokeh.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
        }
    }

    private var proPanel: some View {
        panel {
            VStack(spacing: 4) {
                sliderRow("Poz", value: String(format: "%+.1f", model.manual.ev)) {
                    Slider(value: $model.manual.ev, in: model.info.evRange)
                        .disabled(model.manual.manualExposure)
                }
                Toggle("Elle ISO / enstantane", isOn: $model.manual.manualExposure)
                if model.manual.manualExposure {
                    sliderRow("ISO", value: "\(Int(model.manual.iso))") {
                        Slider(value: $model.manual.iso, in: model.info.isoRange)
                    }
                    sliderRow("Süre", value: "1/\(model.manual.shutterDenominator)") {
                        Slider(value: $model.manual.shutterIndex,
                               in: 0...Double(ManualSettings.shutterSpeeds.count - 1), step: 1)
                    }
                }
                Toggle("Elle odak", isOn: $model.manual.manualFocus)
                if model.manual.manualFocus {
                    sliderRow("Odak", value: String(format: "%.2f", model.manual.focus)) {
                        Slider(value: $model.manual.focus, in: 0...1)
                    }
                }
                Toggle("Elle beyaz ayarı", isOn: $model.manual.manualWhiteBalance)
                if model.manual.manualWhiteBalance {
                    sliderRow("Kelvin", value: "\(Int(model.manual.kelvin))") {
                        Slider(value: $model.manual.kelvin, in: 2500...8000)
                    }
                }
                if model.mode != .cinematic {
                    Toggle("Orijinali de kaydet", isOn: $model.keepOriginal)
                    if model.useRAW, model.mode == .photo {
                        Toggle("DNG dosyasını da kaydet", isOn: $model.keepDNG)
                    }
                }
            }
        }
    }

    private func panel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .font(.caption)
            .tint(.yellow)
            .padding(12)
            .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 12)
    }

    private func adjustRow(_ title: String, _ value: Binding<Float>, _ range: ClosedRange<Float>) -> some View {
        sliderRow(title, value: String(format: "%.0f", value.wrappedValue * 100)) {
            Slider(value: value, in: range)
        }
    }

    private func sliderRow<S: View>(_ title: String, value: String, @ViewBuilder slider: () -> S) -> some View {
        HStack {
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 82, alignment: .leading)
            slider()
            Text(value).monospacedDigit().frame(width: 44, alignment: .trailing)
        }
    }

    // MARK: - Alt çubuklar

    private var toolBar: some View {
        HStack(spacing: 22) {
            ForEach(ToolTab.allCases) { item in
                Button {
                    // Aynı sekmeye ikinci dokunuş paneli kapatır.
                    showPanel = tool == item ? !showPanel : true
                    tool = item
                    showPro = false
                } label: {
                    Text(item.rawValue)
                        .font(.caption.bold())
                        .foregroundStyle(item == tool ? Color.yellow : Color.white.opacity(0.7))
                }
            }
        }
        .frame(height: 22)
    }

    private var toolStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if tool == .effect {
                    ForEach(Effect.allCases) { effect in
                        chip(effect.title, on: effect == model.effect) { model.effect = effect }
                    }
                } else {
                    ForEach(Look.allCases) { look in
                        chip(look.title, on: look == model.look) { model.look = look }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 28)
    }

    private var modeBar: some View {
        HStack(spacing: 26) {
            ForEach(CaptureMode.allCases) { mode in
                Button(mode.rawValue) { model.select(mode: mode) }
                    .font(.footnote.bold())
                    .foregroundStyle(mode == model.mode ? Color.yellow : Color.white)
            }
        }
        .disabled(model.isRecording)
    }

    private var shutterBar: some View {
        HStack {
            Button {
                showReview = true
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.12))
                    if let image = model.lastPhoto {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                    if model.pending > 0 { ProgressView().tint(.white) }
                }
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .disabled(model.lastPhoto == nil)

            Spacer()

            Button {
                model.shutter()
            } label: {
                ZStack {
                    Circle().stroke(.white, lineWidth: 4).frame(width: 74, height: 74)
                    if model.mode == .cinematic {
                        RoundedRectangle(cornerRadius: model.isRecording ? 8 : 30)
                            .fill(.red)
                            .frame(width: model.isRecording ? 32 : 60, height: model.isRecording ? 32 : 60)
                    } else {
                        Circle().fill(.white).frame(width: 60, height: 60)
                    }
                }
            }
            .disabled(!model.isReady)
            .opacity(model.isReady ? 1 : 0.4)

            Spacer()

            Button {
                model.flip()
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath.camera")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(.white.opacity(0.12), in: Circle())
            }
            .disabled(model.isRecording)
        }
        .padding(.horizontal, 28)
    }

    private var permissionView: some View {
        VStack(spacing: 14) {
            Text("Kamera izni gerekli").font(.headline)
            Button("Ayarları Aç") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .foregroundStyle(.white)
    }
}

struct ReviewView: View {
    let image: UIImage?
    @Environment(\.dismiss) private var dismiss
    @State private var zoomed = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let image {
                // Çift dokun: netliği yakından kontrol et.
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(zoomed ? 3 : 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onTapGesture(count: 2) {
                        withAnimation { zoomed.toggle() }
                    }
            }
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.white)
                    .padding()
            }
        }
    }
}
