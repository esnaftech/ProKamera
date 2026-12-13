import SwiftUI

// MARK: - Model

enum CollageKind {
    case dump, carousel

    var title: String {
        switch self {
        case .dump: return "Dump Oluştur"
        case .carousel: return "Karusel Oluştur"
        }
    }
}

/// Instagram'ın kaydırmalı gönderi oranları.
enum SlideFormat: String, CaseIterable, Identifiable {
    case portrait = "4:5"
    case square = "1:1"
    case story = "9:16"
    var id: String { rawValue }

    /// Genişlik / yükseklik.
    var ratio: CGFloat {
        switch self {
        case .portrait: return 4.0 / 5.0
        case .square: return 1
        case .story: return 9.0 / 16.0
        }
    }
}

/// Fotoğraf çerçevesi.
enum FrameStyle: String, CaseIterable, Identifiable {
    case none, border, polaroid, shadow, rounded, tape, film
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "Çerçevesiz"
        case .border: return "Beyaz kenar"
        case .polaroid: return "Polaroid"
        case .shadow: return "Gölge"
        case .rounded: return "Yuvarlak"
        case .tape: return "Bant"
        case .film: return "Film"
        }
    }
}

enum TextFont: String, CaseIterable, Identifiable {
    case serif, italic, sans, condensed, mono, script
    var id: String { rawValue }

    func font(size: CGFloat) -> Font {
        switch self {
        case .serif: return .system(size: size, weight: .bold, design: .serif)
        case .italic: return .system(size: size, weight: .regular, design: .serif).italic()
        case .sans: return .system(size: size, weight: .heavy)
        case .condensed: return .system(size: size, weight: .black).width(.condensed)
        case .mono: return .system(size: size, weight: .medium, design: .monospaced)
        case .script: return .custom("SnellRoundhand-Bold", size: size)
        }
    }
}

enum TextTone: CaseIterable {
    case ink, light, accent
}

/// Arka plan: tek renk, desen ya da bütün slaytlara yayılan kesintisiz geçiş.
enum Backdrop: String, CaseIterable, Identifiable {
    case cream, white, black, sand, sage, blush, navy, film, grid, sunset, ocean
    var id: String { rawValue }

    var swatch: Color {
        switch self {
        case .cream: return Color(red: 0.96, green: 0.93, blue: 0.86)
        case .white: return .white
        case .black: return Color(white: 0.06)
        case .sand: return Color(red: 0.86, green: 0.78, blue: 0.66)
        case .sage: return Color(red: 0.70, green: 0.76, blue: 0.66)
        case .blush: return Color(red: 0.95, green: 0.82, blue: 0.80)
        case .navy: return Color(red: 0.09, green: 0.13, blue: 0.24)
        case .film: return Color(white: 0.09)
        case .grid: return Color(red: 0.98, green: 0.97, blue: 0.94)
        case .sunset: return Color(red: 0.98, green: 0.62, blue: 0.45)
        case .ocean: return Color(red: 0.25, green: 0.52, blue: 0.70)
        }
    }

    var isDark: Bool {
        switch self {
        case .black, .navy, .film, .ocean: return true
        default: return false
        }
    }

    var ink: Color { isDark ? .white : Color(white: 0.1) }

    var accent: Color {
        switch self {
        case .film: return Color(red: 1, green: 0.62, blue: 0.18)
        case .navy, .black: return Color(red: 0.98, green: 0.80, blue: 0.35)
        case .sunset: return .white
        default: return Color(red: 0.80, green: 0.25, blue: 0.20)
        }
    }

    func tone(_ tone: TextTone) -> Color {
        switch tone {
        case .ink: return ink
        case .light: return .white
        case .accent: return accent
        }
    }
}

enum ItemKind: Equatable {
    case photo(Int)
    case text(String)
}

/// Tuvaldeki bir öğe. Konumlar slayt birimindedir: x = slayt genişliği, y = slayt yüksekliği (0...1).
struct CollageItem: Identifiable, Equatable {
    var id = UUID()
    var kind: ItemKind
    var center: CGPoint
    /// Fotoğrafta genişlik, yazıda yazı boyu (slayt genişliği cinsinden).
    var width: CGFloat
    /// Fotoğrafın kırpım oranı (genişlik / yükseklik).
    var aspect: CGFloat = 1
    var rotation: Double = 0
    var frame: FrameStyle = .none
    var font: TextFont = .serif
    var tone: TextTone = .ink
}

struct CollageProject {
    var kind: CollageKind
    var slides: Int
    var format: SlideFormat = .portrait
    var backdrop: Backdrop = .cream
    var items: [CollageItem] = []
    var title = "photo dump"
    var subtitle = "aralık '26"
}

/// Kolajda kullanılan fotoğraf.
struct CollagePhoto: Identifiable {
    let id = UUID()
    let source: StudioPhoto
    var image: UIImage
    var aspect: CGFloat { source.aspect }
}

// MARK: - Tuval

/// Bütün slaytları yan yana tek parça çizen tuval. Düzenleyicide ve dışa aktarımda aynı görünüm kullanılır.
struct CollageCanvas: View {
    @Binding var project: CollageProject
    @Binding var selection: UUID?
    let photos: [CollagePhoto]
    let slideSize: CGSize
    let interactive: Bool

    @State private var dragStart: CGPoint?
    @State private var scaleStart: CGFloat?
    @State private var rotationStart: Double?

    init(project: Binding<CollageProject>, selection: Binding<UUID?>, photos: [CollagePhoto],
         slideSize: CGSize, interactive: Bool = false) {
        _project = project
        _selection = selection
        self.photos = photos
        self.slideSize = slideSize
        self.interactive = interactive
    }

    private var totalWidth: CGFloat { slideSize.width * CGFloat(project.slides) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            BackdropView(backdrop: project.backdrop, slides: project.slides, slideSize: slideSize)
                .contentShape(Rectangle())
                .onTapGesture { if interactive { selection = nil } }
            ForEach(project.items) { item in
                itemView(item)
            }
            if interactive { guides }
        }
        .frame(width: totalWidth, height: slideSize.height, alignment: .topLeading)
        .clipped()
        .simultaneousGesture(interactive && selection != nil ? pinch : nil)
        .simultaneousGesture(interactive && selection != nil ? twist : nil)
    }

    private func itemView(_ item: CollageItem) -> some View {
        let selected = interactive && item.id == selection
        return CollageItemView(item: item, photos: photos, slideSize: slideSize, backdrop: project.backdrop)
            .overlay {
                if selected {
                    Rectangle()
                        .stroke(Color.yellow, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .padding(-6)
                }
            }
            .rotationEffect(.degrees(item.rotation))
            .contentShape(Rectangle())
            .onTapGesture { if interactive { selection = item.id } }
            .gesture(selected ? move(item.id) : nil)
            .position(x: item.center.x * slideSize.width, y: item.center.y * slideSize.height)
    }

    private var guides: some View {
        ZStack(alignment: .topLeading) {
            ForEach(1..<max(project.slides, 1), id: \.self) { index in
                Rectangle()
                    .fill(Color.yellow.opacity(0.8))
                    .frame(width: 1.5, height: slideSize.height)
                    .offset(x: slideSize.width * CGFloat(index) - 0.75)
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: Hareketler

    private func index(of id: UUID?) -> Int? {
        guard let id else { return nil }
        return project.items.firstIndex { $0.id == id }
    }

    private func move(_ id: UUID) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard let i = index(of: id) else { return }
                if dragStart == nil { dragStart = project.items[i].center }
                guard let start = dragStart else { return }
                project.items[i].center = CGPoint(
                    x: min(max(start.x + value.translation.width / slideSize.width, -0.2),
                           CGFloat(project.slides) + 0.2),
                    y: min(max(start.y + value.translation.height / slideSize.height, -0.2), 1.2))
            }
            .onEnded { _ in dragStart = nil }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                guard let i = index(of: selection) else { return }
                if scaleStart == nil { scaleStart = project.items[i].width }
                guard let start = scaleStart else { return }
                project.items[i].width = min(max(start * value.magnification, 0.03), 2.5)
            }
            .onEnded { _ in scaleStart = nil }
    }

    private var twist: some Gesture {
        RotateGesture()
            .onChanged { value in
                guard let i = index(of: selection) else { return }
                if rotationStart == nil { rotationStart = project.items[i].rotation }
                guard let start = rotationStart else { return }
                project.items[i].rotation = start + value.rotation.degrees
            }
            .onEnded { _ in rotationStart = nil }
    }
}

struct CollageItemView: View {
    let item: CollageItem
    let photos: [CollagePhoto]
    let slideSize: CGSize
    let backdrop: Backdrop

    var body: some View {
        switch item.kind {
        case .photo(let index):
            if photos.indices.contains(index) {
                framed(photo(photos[index].image))
            }
        case .text(let text):
            Text(text)
                .font(item.font.font(size: max(4, item.width * slideSize.width)))
                .foregroundStyle(backdrop.tone(item.tone))
                .multilineTextAlignment(.center)
                .lineLimit(5)
                .minimumScaleFactor(0.4)
                .frame(maxWidth: slideSize.width * 0.9)
                .fixedSize(horizontal: false, vertical: true)
                .shadow(color: item.tone == .light ? .black.opacity(0.45) : .clear, radius: 6)
        }
    }

    private var w: CGFloat { item.width * slideSize.width }
    private var h: CGFloat { w / max(item.aspect, 0.1) }

    private func photo(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: w, height: h)
            .clipped()
    }

    @ViewBuilder private func framed(_ content: some View) -> some View {
        switch item.frame {
        case .none:
            content
        case .border:
            content
                .padding(w * 0.035)
                .background(Color.white)
                .shadow(color: .black.opacity(0.18), radius: w * 0.02, y: w * 0.01)
        case .polaroid:
            content
                .padding([.top, .horizontal], w * 0.055)
                .padding(.bottom, w * 0.22)
                .background(Color(red: 0.99, green: 0.98, blue: 0.96))
                .shadow(color: .black.opacity(0.25), radius: w * 0.03, y: w * 0.015)
        case .shadow:
            content
                .shadow(color: .black.opacity(0.4), radius: w * 0.05, y: w * 0.03)
        case .rounded:
            content
                .clipShape(RoundedRectangle(cornerRadius: w * 0.07))
        case .tape:
            content
                .padding(w * 0.03)
                .background(Color.white)
                .shadow(color: .black.opacity(0.2), radius: w * 0.02, y: w * 0.01)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color(red: 0.95, green: 0.90, blue: 0.70).opacity(0.85))
                        .frame(width: w * 0.32, height: w * 0.09)
                        .rotationEffect(.degrees(-4))
                        .offset(y: -w * 0.04)
                }
        case .film:
            content
                .padding(.horizontal, w * 0.025)
                .padding(.vertical, w * 0.1)
                .background(Color(white: 0.07))
                .overlay(alignment: .top) { sprockets.padding(.top, w * 0.03) }
                .overlay(alignment: .bottom) { sprockets.padding(.bottom, w * 0.03) }
        }
    }

    private var sprockets: some View {
        HStack(spacing: w * 0.06) {
            ForEach(0..<9, id: \.self) { _ in
                RoundedRectangle(cornerRadius: w * 0.008)
                    .fill(Color.white.opacity(0.85))
                    .frame(width: w * 0.045, height: w * 0.035)
            }
        }
    }
}

/// Arka plan; geçişli ve desenli olanlar bütün slaytlara tek parça yayılır.
struct BackdropView: View {
    let backdrop: Backdrop
    let slides: Int
    let slideSize: CGSize

    var body: some View {
        let size = CGSize(width: slideSize.width * CGFloat(slides), height: slideSize.height)
        ZStack {
            switch backdrop {
            case .sunset:
                LinearGradient(colors: [Color(red: 0.99, green: 0.83, blue: 0.55),
                                        Color(red: 0.98, green: 0.55, blue: 0.45),
                                        Color(red: 0.62, green: 0.40, blue: 0.68)],
                               startPoint: .leading, endPoint: .trailing)
            case .ocean:
                LinearGradient(colors: [Color(red: 0.55, green: 0.82, blue: 0.85),
                                        Color(red: 0.20, green: 0.48, blue: 0.70),
                                        Color(red: 0.08, green: 0.18, blue: 0.38)],
                               startPoint: .leading, endPoint: .trailing)
            case .film:
                backdrop.swatch
                FilmStripShape(slideHeight: slideSize.height)
                    .fill(Color.white.opacity(0.85))
            case .grid:
                backdrop.swatch
                GridShape(step: slideSize.width / 14)
                    .stroke(Color(red: 0.55, green: 0.70, blue: 0.85).opacity(0.35), lineWidth: 0.6)
            default:
                backdrop.swatch
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Bütün tuval boyunca uzanan film şeridi delikleri.
struct FilmStripShape: Shape {
    let slideHeight: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let hole = CGSize(width: slideHeight * 0.035, height: slideHeight * 0.028)
        let step = hole.width * 2.2
        let rows = [rect.height * 0.17, rect.height * 0.83 - hole.height]
        var x = step / 2
        while x < rect.width {
            for y in rows {
                path.addRoundedRect(in: CGRect(origin: CGPoint(x: x, y: y), size: hole),
                                    cornerSize: CGSize(width: hole.width * 0.2, height: hole.width * 0.2))
            }
            x += step
        }
        return path
    }
}

struct GridShape: Shape {
    let step: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard step > 1 else { return path }
        var x: CGFloat = 0
        while x <= rect.width {
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: rect.height))
            x += step
        }
        var y: CGFloat = 0
        while y <= rect.height {
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: rect.width, y: y))
            y += step
        }
        return path
    }
}

// MARK: - Dışa aktarma

enum CollageExporter {
    /// Her slaytı ayrı bir görüntü olarak çizer (Instagram: 1080 piksel genişlik).
    @MainActor
    static func slides(of project: CollageProject, photos: [CollagePhoto]) -> [UIImage] {
        let slideSize = CGSize(width: 360, height: 360 / project.format.ratio)
        var output: [UIImage] = []
        for index in 0..<project.slides {
            let content = CollageCanvas(project: .constant(project), selection: .constant(nil),
                                        photos: photos, slideSize: slideSize)
                .offset(x: -slideSize.width * CGFloat(index))
                .frame(width: slideSize.width, height: slideSize.height, alignment: .topLeading)
                .clipped()
                .environment(\.colorScheme, .light)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 1080 / slideSize.width
            renderer.isOpaque = true
            if let image = renderer.uiImage { output.append(image) }
        }
        return output
    }
}

// MARK: - Rastgele (tekrar üretilebilir)

struct SeededRandom: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func range(_ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        CGFloat.random(in: lower...upper, using: &self)
    }
}
