import AVFoundation
import AVKit
import SwiftUI

struct ContentView: View {
    @StateObject private var model = CameraModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showPro = false
    @State private var showReview = false
    @State private var hasSubject = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if model.permissionDenied {
                permissionView
            } else {
                VStack(spacing: 10) {
                    topBar
                    viewfinder
                    lookStrip
                    modeBar
                    shutterBar
                }
                .padding(.bottom, 6)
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
        HStack(spacing: 14) {
            if model.mode != .cinematic, model.info.hasFlash {
                Button {
                    model.flash = model.flash == .off ? .auto : (model.flash == .auto ? .on : .off)
                } label: {
                    Image(systemName: model.flash == .off ? "bolt.slash.fill"
                          : (model.flash == .auto ? "bolt.badge.automatic.fill" : "bolt.fill"))
                        .foregroundStyle(model.flash == .off ? Color.white : Color.yellow)
                }
            }
            // Yeni sürümün yüklendiğini anlamak için.
            Text("v2").font(.caption2).foregroundStyle(.secondary)
            Spacer()
            if let start = model.recordingStart {
                Text(start, style: .timer)
                    .monospacedDigit()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Color.red, in: Capsule())
                Spacer()
            }
            if model.mode == .photo, model.info.hasBayerRAW {
                chip("RAW", on: model.useRAW) { model.useRAW.toggle() }
                if model.useRAW {
                    chip("+DNG", on: model.keepDNG) { model.keepDNG.toggle() }
                }
            }
            chip("PRO", on: showPro) { showPro.toggle() }
        }
        .font(.title3)
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .frame(height: 36)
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

    private var viewfinder: some View {
        CameraPreview(engine: model.engine,
                      crop: model.lens?.crop ?? 1,
                      resetKey: "\(model.mode.rawValue)-\(model.position.rawValue)-\(model.lens?.label ?? "")",
                      onSubject: { hasSubject = $0 },
                      onFocus: { point, lock in model.focus(at: point, lock: lock) })
            .overlay { if model.blink { Color.black } }
            .aspectRatio(model.mode == .cinematic ? 9.0 / 16.0 : 3.0 / 4.0, contentMode: .fit)
            .overlay(alignment: .top) { messageView }
            .overlay(alignment: .bottom) { viewfinderControls }
            .frame(maxHeight: .infinity)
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
            if showPro { proPanel }
            if model.blursBackground {
                HStack {
                    Text(String(format: "f/%.1f", model.aperture))
                        .font(.caption.bold().monospacedDigit())
                        .frame(width: 48, alignment: .leading)
                    Slider(value: $model.aperture, in: 1.4...8)
                        .tint(.yellow)
                }
                .padding(.horizontal, 12)
                .background(.black.opacity(0.45), in: Capsule())
                .padding(.horizontal, 20)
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
        .padding(.bottom, 10)
    }

    private var proPanel: some View {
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
        }
        .font(.caption)
        .tint(.yellow)
        .padding(12)
        .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 12)
    }

    private func sliderRow<S: View>(_ title: String, value: String, @ViewBuilder slider: () -> S) -> some View {
        HStack {
            Text(title).frame(width: 46, alignment: .leading)
            slider()
            Text(value).monospacedDigit().frame(width: 52, alignment: .trailing)
        }
    }

    // MARK: - Alt çubuklar

    private var lookStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Look.allCases) { look in
                    chip(look.title, on: look == model.look) { model.look = look }
                }
            }
            .padding(.horizontal, 16)
        }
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
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .disabled(model.lastPhoto == nil)

            Spacer()

            Button {
                model.shutter()
            } label: {
                ZStack {
                    Circle().stroke(.white, lineWidth: 4).frame(width: 78, height: 78)
                    if model.mode == .cinematic {
                        RoundedRectangle(cornerRadius: model.isRecording ? 8 : 32)
                            .fill(.red)
                            .frame(width: model.isRecording ? 34 : 64, height: model.isRecording ? 34 : 64)
                    } else {
                        Circle().fill(.white).frame(width: 64, height: 64)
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
                    .frame(width: 56, height: 56)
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
