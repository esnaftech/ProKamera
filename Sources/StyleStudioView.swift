import SwiftUI

/// Farklı makinelerden gelen fotoğrafları tek bir stile sokar: aynı ton, aynı renk, aynı derinlik.
struct StyleStudioView: View {
    let photos: [StudioPhoto]
    @Environment(\.dismiss) private var dismiss
    @State private var preset: StudioStyle? = StudioStyle.all.first
    @State private var strength: Float = 1
    @State private var match: Float = 0.6
    @State private var depth = false
    @State private var styled: [UUID: UIImage] = [:]
    @State private var presetThumbs: [String: UIImage] = [:]
    @State private var masks: [UUID: CIImage] = [:]
    @State private var showOriginal = false
    @State private var focused: StudioPhoto?
    @State private var working = false
    @State private var saving = false
    @State private var status: String?

    init(photos: [StudioPhoto]) {
        self.photos = photos
    }

    private var renderKey: String {
        "\(preset?.id ?? "-")|\(strength)|\(match)|\(depth)"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            grid
            controls
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(.white)
        .overlay { focusView }
        .overlay(alignment: .top) { statusView }
        .task { await renderPresetThumbnails() }
        .task(id: renderKey) { await renderAll() }
    }

    // MARK: - Üst

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Fotoğrafları Stillendir").font(.headline)
                Text("\(photos.count) fotoğraf · tek bir makine gibi")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            Button {
                saveAll()
            } label: {
                Group {
                    if saving {
                        ProgressView().tint(.black)
                    } else {
                        Text("Kaydet").font(.subheadline.bold())
                    }
                }
                .foregroundStyle(.black)
                .frame(width: 84, height: 38)
                .background(Color.yellow, in: Capsule())
            }
            .disabled(saving)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: - Izgara

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                      spacing: 8) {
                ForEach(photos) { photo in
                    let image = showOriginal ? photo.thumbnail : (styled[photo.id] ?? photo.thumbnail)
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 190)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(alignment: .bottomLeading) {
                            if working, styled[photo.id] == nil {
                                ProgressView().tint(.white).padding(8)
                            }
                        }
                        .onTapGesture { focused = photo }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Kontroller

    private var controls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Text(showOriginal ? "ÖNCE" : "Basılı tut: önce")
                    .font(.caption.bold())
                    .foregroundStyle(showOriginal ? Color.black : Color.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(showOriginal ? Color.yellow : Color.white.opacity(0.14), in: Capsule())
                    .onLongPressGesture(minimumDuration: 60) {
                    } onPressingChanged: { pressing in
                        showOriginal = pressing
                    }
                Spacer()
                Button {
                    depth.toggle()
                } label: {
                    Label("Derinlik", systemImage: "camera.aperture")
                        .font(.caption.bold())
                        .foregroundStyle(depth ? Color.black : Color.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(depth ? Color.yellow : Color.white.opacity(0.14), in: Capsule())
                }
            }
            sliderRow("Stil gücü", value: $strength)
            sliderRow("Eşitleme", value: $match)
            presetStrip
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color(white: 0.08))
    }

    private func sliderRow(_ title: String, value: Binding<Float>) -> some View {
        HStack {
            Text(title).font(.caption).frame(width: 74, alignment: .leading)
            Slider(value: value, in: 0...1)
            Text("\(Int(value.wrappedValue * 100))")
                .font(.caption.monospacedDigit())
                .frame(width: 32, alignment: .trailing)
        }
        .padding(.horizontal, 16)
    }

    private var presetStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                presetCard(title: "Orijinal", detail: "Stil yok",
                           image: photos.first?.thumbnail, selected: preset == nil) {
                    preset = nil
                }
                ForEach(StudioStyle.all) { style in
                    presetCard(title: style.name, detail: style.detail,
                               image: presetThumbs[style.id], selected: preset == style) {
                        preset = style
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func presetCard(title: String, detail: String, image: UIImage?, selected: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.1))
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        ProgressView().tint(.white)
                    }
                }
                .frame(width: 78, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(selected ? Color.yellow : Color.clear, lineWidth: 3)
                }
                Text(title)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(selected ? Color.yellow : Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 84)
        }
    }

    // MARK: - Tek fotoğraf

    @ViewBuilder private var focusView: some View {
        if let photo = focused {
            ZStack {
                Color.black.ignoresSafeArea()
                Image(uiImage: showOriginal ? photo.thumbnail : (styled[photo.id] ?? photo.thumbnail))
                    .resizable()
                    .scaledToFit()
                VStack {
                    HStack {
                        Spacer()
                        Button { focused = nil } label: {
                            Image(systemName: "xmark")
                                .font(.headline)
                                .frame(width: 44, height: 44)
                                .background(Color.black.opacity(0.6), in: Circle())
                        }
                    }
                    .padding()
                    Spacer()
                    Text(showOriginal ? "ÖNCE" : "Basılı tut: önce")
                        .font(.subheadline.bold())
                        .foregroundStyle(showOriginal ? Color.black : Color.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 14)
                        .background(showOriginal ? Color.yellow : Color.white.opacity(0.18), in: Capsule())
                        .onLongPressGesture(minimumDuration: 60) {
                        } onPressingChanged: { pressing in
                            showOriginal = pressing
                        }
                        .padding(.bottom, 24)
                }
            }
            .transition(.opacity)
        }
    }

    @ViewBuilder private var statusView: some View {
        if let status {
            Text(status)
                .font(.footnote.bold())
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.85), in: Capsule())
                .padding(.top, 60)
                .onTapGesture { self.status = nil }
                .task {
                    try? await Task.sleep(for: .seconds(3))
                    self.status = nil
                }
        }
    }

    // MARK: - İşleme

    private func renderPresetThumbnails() async {
        guard let sample = photos.first else { return }
        let thumbs = await Task.detached(priority: .userInitiated) { () -> [String: UIImage] in
            let scale = min(1, 220 / max(sample.preview.extent.width, sample.preview.extent.height))
            let small = sample.preview.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            var result: [String: UIImage] = [:]
            for style in StudioStyle.all {
                autoreleasepool {
                    let image = StudioEngine.apply(style, to: small, average: sample.average)
                    result[style.id] = StudioEngine.uiImage(image)
                }
            }
            return result
        }.value
        presetThumbs = thumbs
    }

    private func renderAll() async {
        // Sürgü kaydırılırken her adımda işlem yapılmasın.
        try? await Task.sleep(for: .milliseconds(120))
        if Task.isCancelled { return }
        let preset = preset
        let strength = strength
        let match = match
        let depth = depth
        working = true
        defer { working = false }
        for photo in photos {
            if Task.isCancelled { return }
            var mask = masks[photo.id]
            if depth, mask == nil {
                let preview = photo.preview
                mask = await Task.detached(priority: .userInitiated) {
                    FrameRenderer.subjectMask(in: preview)
                }.value
                if let mask { masks[photo.id] = mask }
            }
            let usedMask = depth ? mask : nil
            let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                let scale = min(1, 1000 / max(photo.preview.extent.width, photo.preview.extent.height))
                let small = photo.preview.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                let output = StudioEngine.apply(preset, to: small, average: photo.average,
                                                strength: strength, match: match, mask: usedMask)
                return StudioEngine.uiImage(output)
            }.value
            if Task.isCancelled { return }
            if let image { styled[photo.id] = image }
        }
    }

    private func saveAll() {
        saving = true
        let photos = photos
        let preset = preset
        let strength = strength
        let match = match
        let masks = depth ? masks : [:]
        Task {
            let outputs = await Task.detached(priority: .userInitiated) { () -> [Data] in
                var result: [Data] = []
                for photo in photos {
                    autoreleasepool {
                        guard let full = StudioEngine.load(photo.data, maxSide: 4096) else { return }
                        let output = StudioEngine.apply(preset, to: full, average: photo.average,
                                                        strength: strength, match: match,
                                                        mask: masks[photo.id], highQuality: true)
                        if let data = StudioEngine.encode(output) { result.append(data) }
                    }
                }
                return result
            }.value
            let error: Error? = await withCheckedContinuation { continuation in
                StudioEngine.saveInOrder(outputs) { continuation.resume(returning: $0) }
            }
            saving = false
            if let error {
                status = error.localizedDescription
            } else {
                status = "\(outputs.count) fotoğraf Fotoğraflar'a kaydedildi"
            }
        }
    }
}
