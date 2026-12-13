import SwiftUI

/// Dump ve karusel düzenleyicisi: tuval yatay kayar; öğeye dokun, sürükle, iki parmakla büyüt/döndür.
struct CollageEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var project: CollageProject
    @State private var photos: [CollagePhoto]
    @State private var selection: UUID?
    @State private var template: DumpTemplate = .flow
    @State private var theme: CarouselTheme = .editorial
    @State private var seed: UInt64 = 7
    @State private var tab: EditorTab = .layout
    @State private var studioStyle: StudioStyle?
    @State private var styleThumbs: [String: UIImage] = [:]
    @State private var styling = false
    @State private var saving = false
    @State private var status: String?
    @State private var editingText = false
    @State private var draftText = ""
    @State private var scrollX: CGFloat = 0
    @State private var slideWidth: CGFloat = 300

    enum EditorTab: String, CaseIterable, Identifiable {
        case layout, format, backdrop, style, text
        var id: String { rawValue }
    }

    init(kind: CollageKind, photos: [StudioPhoto]) {
        let slides = max(2, min(10, Int((Double(photos.count) / 2).rounded(.up))))
        var project = CollageProject(kind: kind, slides: slides)
        if kind == .carousel {
            project.title = "hafta sonu"
            project.subtitle = "küçük notlar"
        }
        _project = State(initialValue: project)
        _photos = State(initialValue: photos.map { CollagePhoto(source: $0, image: $0.thumbnail) })
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            canvasArea
            if selection != nil {
                itemTools
            } else {
                projectTools
            }
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(.white)
        .tint(.yellow)
        .overlay(alignment: .top) { statusView }
        .onAppear { regenerate(resetBackdrop: true) }
        .alert("Yazıyı düzenle", isPresented: $editingText) {
            TextField("Yazı", text: $draftText)
            Button("Tamam") {
                let text = draftText
                update { $0.kind = .text(text) }
            }
            Button("Vazgeç", role: .cancel) {}
        }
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
                Text(project.kind.title).font(.headline)
                Text("\(project.slides) slayt · \(project.format.rawValue) · \(photos.count) fotoğraf")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            Button {
                save()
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

    // MARK: - Tuval

    private var canvasArea: some View {
        GeometryReader { proxy in
            let ratio = project.format.ratio
            let available = max(proxy.size.height - 34, 100)
            let width = min(available * ratio, proxy.size.width * 0.8)
            let size = CGSize(width: width, height: width / ratio)
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 0) {
                        ForEach(0..<project.slides, id: \.self) { index in
                            Text("\(index + 1)")
                                .font(.caption2.bold())
                                .foregroundStyle(.white.opacity(0.5))
                                .frame(width: size.width)
                        }
                    }
                    CollageCanvas(project: $project, selection: $selection, photos: photos,
                                  slideSize: size, interactive: true)
                        .shadow(color: .black.opacity(0.6), radius: 12)
                }
                .padding(.horizontal, 20)
                .frame(minHeight: proxy.size.height)
            }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.x
            } action: { _, value in
                scrollX = value
            }
            .onAppear { slideWidth = size.width }
            .onChange(of: size.width) { _, value in slideWidth = value }
        }
    }

    /// Ekranın ortasındaki slayt.
    private var visibleSlide: Int {
        let index = Int((scrollX + slideWidth * 0.5) / max(slideWidth, 1))
        return min(max(index, 0), project.slides - 1)
    }

    // MARK: - Proje araçları

    private var projectTools: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(EditorTab.allCases) { item in
                    Button {
                        tab = item
                        if item == .style { renderStyleThumbs() }
                    } label: {
                        Text(title(of: item))
                            .font(.caption.bold())
                            .foregroundStyle(tab == item ? Color.black : Color.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(tab == item ? Color.yellow : Color.white.opacity(0.12), in: Capsule())
                    }
                }
            }
            Group {
                switch tab {
                case .layout: layoutTab
                case .format: formatTab
                case .backdrop: backdropTab
                case .style: styleTab
                case .text: textTab
                }
            }
            .frame(height: 112)
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color(white: 0.08))
    }

    private func title(of tab: EditorTab) -> String {
        switch tab {
        case .layout: return project.kind == .dump ? "Düzen" : "Tema"
        case .format: return "Format"
        case .backdrop: return "Zemin"
        case .style: return "Stil"
        case .text: return "Yazı"
        }
    }

    private var layoutTab: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                chip(icon: "shuffle", title: "Karıştır", selected: false) {
                    seed = UInt64.random(in: 1...UInt64.max)
                    regenerate(resetBackdrop: false)
                }
                if project.kind == .dump {
                    ForEach(DumpTemplate.allCases) { item in
                        chip(icon: item.icon, title: item.title, selected: template == item) {
                            template = item
                            regenerate(resetBackdrop: true)
                        }
                    }
                } else {
                    ForEach(CarouselTheme.allCases) { item in
                        chip(icon: item.icon, title: item.title, selected: theme == item) {
                            theme = item
                            regenerate(resetBackdrop: true)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var formatTab: some View {
        VStack(spacing: 14) {
            Picker("Format", selection: Binding(get: { project.format }, set: { value in
                project.format = value
                regenerate(resetBackdrop: false)
            })) {
                ForEach(SlideFormat.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            if project.kind == .dump {
                Stepper(value: Binding(get: { project.slides }, set: { value in
                    project.slides = value
                    regenerate(resetBackdrop: false)
                }), in: 1...10) {
                    Text("Slayt sayısı: \(project.slides)").font(.subheadline)
                }
            } else {
                Text("Karuselde slayt sayısı fotoğraf sayısına göre ayarlanır.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(.horizontal, 20)
    }

    private var backdropTab: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(Backdrop.allCases) { item in
                    Button {
                        project.backdrop = item
                    } label: {
                        BackdropView(backdrop: item, slides: 1, slideSize: CGSize(width: 50, height: 62))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(project.backdrop == item ? Color.yellow : Color.white.opacity(0.25),
                                            lineWidth: project.backdrop == item ? 3 : 1)
                            }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    private var styleTab: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                styleCard(title: "Orijinal", image: photos.first?.source.thumbnail, selected: studioStyle == nil) {
                    applyStyle(nil)
                }
                ForEach(StudioStyle.all) { item in
                    styleCard(title: item.name, image: styleThumbs[item.id], selected: studioStyle == item) {
                        applyStyle(item)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .overlay(alignment: .topTrailing) {
            if styling { ProgressView().tint(.yellow).padding(.trailing, 20) }
        }
    }

    private var textTab: some View {
        VStack(spacing: 10) {
            HStack {
                TextField("Başlık", text: $project.title)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(.black)
                if project.kind == .carousel {
                    TextField("Alt başlık", text: $project.subtitle)
                        .textFieldStyle(.roundedBorder)
                        .foregroundStyle(.black)
                }
            }
            HStack(spacing: 10) {
                chip(icon: "arrow.clockwise", title: "Başlığı uygula", selected: false) {
                    regenerate(resetBackdrop: false)
                }
                chip(icon: "textformat", title: "Yazı ekle", selected: false) {
                    let item = CollageItem(kind: .text("yeni yazı"),
                                           center: CGPoint(x: CGFloat(visibleSlide) + 0.5, y: 0.5),
                                           width: 0.08, font: .serif)
                    project.items.append(item)
                    selection = item.id
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private func chip(icon: String, title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3).frame(height: 24)
                Text(title).font(.caption2.bold()).lineLimit(1)
            }
            .foregroundStyle(selected ? Color.black : Color.white)
            .frame(minWidth: 70, minHeight: 64)
            .padding(.horizontal, 6)
            .background(selected ? Color.yellow : Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private func styleCard(title: String, image: UIImage?, selected: Bool,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.1))
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        ProgressView().tint(.white)
                    }
                }
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(selected ? Color.yellow : Color.clear, lineWidth: 3)
                }
                Text(title)
                    .font(.caption2.bold())
                    .foregroundStyle(selected ? Color.yellow : Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 70)
            }
        }
    }

    // MARK: - Öğe araçları

    private var selectedItem: CollageItem? {
        guard let selection else { return nil }
        return project.items.first { $0.id == selection }
    }

    private var itemTools: some View {
        let item = selectedItem
        let isText: Bool = {
            if case .text = item?.kind { return true }
            return false
        }()
        return VStack(spacing: 12) {
            HStack {
                Text(isText ? "Yazı" : "Fotoğraf").font(.headline)
                Spacer()
                Text("Sürükle · iki parmakla büyüt/döndür")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.55))
                Button("Bitti") { selection = nil }
                    .font(.subheadline.bold())
                    .padding(.leading, 8)
            }
            .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    chip(icon: "minus.magnifyingglass", title: "Küçült", selected: false) {
                        update { $0.width = max($0.width * 0.9, 0.03) }
                    }
                    chip(icon: "plus.magnifyingglass", title: "Büyüt", selected: false) {
                        update { $0.width = min($0.width * 1.1, 2.5) }
                    }
                    chip(icon: "rotate.left", title: "Sola", selected: false) {
                        update { $0.rotation -= 5 }
                    }
                    chip(icon: "rotate.right", title: "Sağa", selected: false) {
                        update { $0.rotation += 5 }
                    }
                    if isText {
                        chip(icon: "pencil", title: "Düzenle", selected: false) {
                            if case .text(let text) = item?.kind { draftText = text }
                            editingText = true
                        }
                        chip(icon: "textformat", title: "Yazı tipi", selected: false) {
                            update { $0.font = next($0.font, in: TextFont.allCases) }
                        }
                        chip(icon: "paintpalette.fill", title: "Renk", selected: false) {
                            update { $0.tone = next($0.tone, in: TextTone.allCases) }
                        }
                    } else {
                        chip(icon: "square.dashed", title: item?.frame.title ?? "Çerçeve", selected: false) {
                            update { $0.frame = next($0.frame, in: FrameStyle.allCases) }
                        }
                        chip(icon: "aspectratio", title: "Kırpım", selected: false) {
                            update { $0.aspect = next(rounded($0.aspect), in: [1, 0.8, 0.75, 1.5, 0.5625]) }
                        }
                    }
                    chip(icon: "square.3.layers.3d.top.filled", title: "Öne", selected: false) {
                        guard let id = selection, let i = project.items.firstIndex(where: { $0.id == id }) else { return }
                        let moved = project.items.remove(at: i)
                        project.items.append(moved)
                    }
                    chip(icon: "plus.square.on.square", title: "Kopyala", selected: false) {
                        guard var copy = selectedItem else { return }
                        copy.id = UUID()
                        copy.center.x += 0.06
                        copy.center.y += 0.04
                        project.items.append(copy)
                        selection = copy.id
                    }
                    chip(icon: "trash", title: "Sil", selected: false) {
                        project.items.removeAll { $0.id == selection }
                        selection = nil
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(height: 176, alignment: .top)
        .background(Color(white: 0.08))
    }

    private func update(_ change: (inout CollageItem) -> Void) {
        guard let id = selection, let i = project.items.firstIndex(where: { $0.id == id }) else { return }
        change(&project.items[i])
    }

    private func next<T: Equatable>(_ value: T, in list: [T]) -> T {
        guard let index = list.firstIndex(of: value) else { return list.first ?? value }
        return list[(index + 1) % list.count]
    }

    private func rounded(_ value: CGFloat) -> CGFloat {
        let options: [CGFloat] = [1, 0.8, 0.75, 1.5, 0.5625]
        return options.min { abs($0 - value) < abs($1 - value) } ?? 1
    }

    // MARK: - Durum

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

    // MARK: - İşlemler

    private func regenerate(resetBackdrop: Bool) {
        selection = nil
        switch project.kind {
        case .dump:
            if resetBackdrop { project.backdrop = template.backdrop }
            project.items = CollageLayout.dump(template, photos: photos, slides: project.slides,
                                               format: project.format, title: project.title, seed: seed)
        case .carousel:
            if resetBackdrop { project.backdrop = theme.backdrop }
            let result = CollageLayout.carousel(theme, photos: photos, format: project.format,
                                                title: project.title, subtitle: project.subtitle, seed: seed)
            project.slides = result.slides
            project.items = result.items
        }
    }

    private func renderStyleThumbs() {
        guard styleThumbs.isEmpty, let sample = photos.first?.source else { return }
        Task {
            let thumbs = await Task.detached(priority: .userInitiated) { () -> [String: UIImage] in
                let scale = min(1, 180 / max(sample.preview.extent.width, sample.preview.extent.height))
                let small = sample.preview.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                var result: [String: UIImage] = [:]
                for style in StudioStyle.all {
                    autoreleasepool {
                        result[style.id] = StudioEngine.uiImage(StudioEngine.apply(style, to: small,
                                                                                   average: sample.average))
                    }
                }
                return result
            }.value
            styleThumbs = thumbs
        }
    }

    /// Bütün fotoğraflara aynı stil: dump tek bir makineyle çekilmiş gibi görünür.
    private func applyStyle(_ style: StudioStyle?) {
        studioStyle = style
        styling = true
        let sources = photos.map(\.source)
        Task {
            let images = await Task.detached(priority: .userInitiated) { () -> [UIImage] in
                sources.map { source in
                    autoreleasepool { () -> UIImage in
                        guard let style else { return source.thumbnail }
                        let output = StudioEngine.apply(style, to: source.preview, average: source.average)
                        return StudioEngine.uiImage(output) ?? source.thumbnail
                    }
                }
            }.value
            // Bu arada başka bir stil seçildiyse eski sonucu yazma.
            guard studioStyle == style else { return }
            for index in photos.indices where index < images.count {
                photos[index].image = images[index]
            }
            styling = false
        }
    }

    private func save() {
        selection = nil
        saving = true
        Task {
            let images = CollageExporter.slides(of: project, photos: photos)
            let data = images.compactMap { $0.jpegData(compressionQuality: 0.95) }
            let error: Error? = await withCheckedContinuation { continuation in
                StudioEngine.saveInOrder(data) { continuation.resume(returning: $0) }
            }
            saving = false
            if let error {
                status = error.localizedDescription
            } else {
                status = "\(data.count) slayt sırayla Fotoğraflar'a kaydedildi"
            }
        }
    }
}
