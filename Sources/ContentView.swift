import AVFoundation
import AVKit
import SwiftUI

struct ContentView: View {
    @StateObject private var model = CameraModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var panel: Panel?
    @State private var showReview = false
    @State private var hasSubject = true
    @State private var showStudio = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if model.permissionDenied {
                permissionView
            } else {
                VStack(spacing: 0) {
                    topBar
                    viewfinder
                    if let panel {
                        PanelView(model: model, panel: panel) { openPanel(nil) }
                    } else {
                        dock
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(.yellow)
        .foregroundStyle(.white)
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
            ReviewView(image: model.lastPhoto, original: model.lastOriginal)
        }
    }

    private func openPanel(_ newPanel: Panel?) {
        withAnimation(.easeInOut(duration: 0.2)) { panel = newPanel }
        if newPanel == .presets || newPanel == .filters { model.refreshThumbnails() }
    }

    // MARK: - Üst çubuk

    private var topBar: some View {
        HStack(spacing: 8) {
            if model.mode != .cinematic, model.info.hasFlash {
                roundButton(model.flash == .off ? "bolt.slash.fill"
                            : (model.flash == .auto ? "bolt.badge.automatic.fill" : "bolt.fill"),
                            on: model.flash != .off) {
                    model.flash = model.flash == .off ? .auto : (model.flash == .auto ? .on : .off)
                }
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
            timerButton
            Spacer(minLength: 0)
            centerBadge
            Spacer(minLength: 0)
            if model.mode != .cinematic {
                Button {
                    nextAspect()
                } label: {
                    Text(model.aspect.rawValue)
                        .font(.footnote.bold())
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.10), in: Circle())
                }
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
            roundButton("gearshape.fill", on: panel == .settings) {
                openPanel(panel == .settings ? nil : .settings)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
    }

    private var timerButton: some View {
        Button {
            model.timerSeconds = model.timerSeconds == 0 ? 3 : (model.timerSeconds == 3 ? 10 : 0)
        } label: {
            Group {
                if model.timerSeconds == 0 {
                    Image(systemName: "timer")
                } else {
                    Text("\(model.timerSeconds)s").font(.footnote.bold())
                }
            }
            .frame(width: 44, height: 44)
            .foregroundStyle(model.timerSeconds > 0 ? Color.yellow : Color.white)
            .background(Color.white.opacity(0.10), in: Circle())
        }
    }

    @ViewBuilder private var centerBadge: some View {
        if let start = model.recordingStart {
            Text(start, style: .timer)
                .font(.headline.monospacedDigit())
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.red, in: Capsule())
        } else {
            Button {
                openPanel(panel == .presets ? nil : .presets)
            } label: {
                Text(model.presetTitle)
                    .font(.footnote.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(Color.yellow)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.10), in: Capsule())
            }
        }
    }

    private func roundButton(_ icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body)
                .frame(width: 44, height: 44)
                .foregroundStyle(on ? Color.yellow : Color.white)
                .background(Color.white.opacity(0.10), in: Circle())
        }
    }

    private func nextAspect() {
        let all = Aspect.allCases
        let index = all.firstIndex(of: model.aspect) ?? 0
        model.aspect = all[(index + 1) % all.count]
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
            .overlay(alignment: .bottom) { lensBar }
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
            .stroke(Color.white.opacity(0.4), lineWidth: 0.7)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var countdownView: some View {
        if model.countdown > 0 {
            Text("\(model.countdown)")
                .font(.system(size: 120, weight: .bold, design: .rounded))
                .shadow(radius: 8)
                .allowsHitTesting(false)
        }
    }

    private var messageView: some View {
        VStack(spacing: 8) {
            if let message = model.message {
                Text(message)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .padding(12)
                    .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
                    .onTapGesture { model.dismissMessage() }
            }
            if model.blursBackground, !hasSubject {
                Text("Derinlik için bir özneye doğrult")
                    .font(.caption)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.black.opacity(0.55), in: Capsule())
            }
        }
        .padding(12)
    }

    @ViewBuilder private var lensBar: some View {
        if model.lenses.count > 1 {
            HStack(spacing: 6) {
                ForEach(model.lenses) { lens in
                    let selected = lens == model.lens
                    Button {
                        model.select(lens: lens)
                    } label: {
                        Text(selected ? "\(lens.label)×" : lens.label)
                            .font(.footnote.bold())
                            .foregroundStyle(selected ? Color.yellow : Color.white)
                            .frame(width: selected ? 44 : 36, height: selected ? 44 : 36)
                            .background(.black.opacity(0.5), in: Circle())
                    }
                }
            }
            .padding(5)
            .background(.black.opacity(0.25), in: Capsule())
            .padding(.bottom, 10)
        }
    }

    // MARK: - Alt bölüm

    private var dock: some View {
        VStack(spacing: 16) {
            HStack(spacing: 0) {
                ForEach(Panel.tools) { tool in
                    Button {
                        openPanel(tool)
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: tool.icon).font(.title3).frame(height: 24)
                            Text(tool.rawValue).font(.caption2)
                        }
                        .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .disabled(model.isRecording)
                }
                Button {
                    model.deactivate()
                    showStudio = true
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "square.stack.3d.up.fill").font(.title3).frame(height: 24)
                        Text("Stüdyo").font(.caption2.bold())
                    }
                    .foregroundStyle(Color.yellow)
                    .frame(maxWidth: .infinity, minHeight: 46)
                }
                .disabled(model.isRecording)
            }
            .padding(.horizontal, 8)
            .fullScreenCover(isPresented: $showStudio, onDismiss: { model.activate() }) {
                StudioHomeView()
            }

            HStack(spacing: 34) {
                ForEach(CaptureMode.allCases) { mode in
                    Button(mode.rawValue) { model.select(mode: mode) }
                        .font(.footnote.bold())
                        .foregroundStyle(mode == model.mode ? Color.yellow : Color.white.opacity(0.7))
                }
            }
            .disabled(model.isRecording)

            HStack {
                thumbnailButton
                Spacer()
                ShutterButton(model: model, size: 80)
                Spacer()
                Button {
                    model.flip()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera")
                        .font(.title2)
                        .frame(width: 58, height: 58)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .disabled(model.isRecording)
            }
            .padding(.horizontal, 32)
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var thumbnailButton: some View {
        Button {
            showReview = true
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.12))
                if let image = model.lastPhoto {
                    Image(uiImage: image).resizable().scaledToFill()
                }
                if model.pending > 0 { ProgressView().tint(.white) }
            }
            .frame(width: 58, height: 58)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .disabled(model.lastPhoto == nil)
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
    }
}

struct ShutterButton: View {
    @ObservedObject var model: CameraModel
    let size: CGFloat

    var body: some View {
        Button {
            model.shutter()
        } label: {
            ZStack {
                Circle().stroke(Color.white, lineWidth: size * 0.05).frame(width: size, height: size)
                if model.mode == .cinematic {
                    RoundedRectangle(cornerRadius: model.isRecording ? 8 : size * 0.4)
                        .fill(Color.red)
                        .frame(width: size * (model.isRecording ? 0.42 : 0.82),
                               height: size * (model.isRecording ? 0.42 : 0.82))
                } else {
                    Circle().fill(Color.white).frame(width: size * 0.82, height: size * 0.82)
                }
            }
        }
        .disabled(!model.isReady)
        .opacity(model.isReady ? 1 : 0.4)
    }
}
