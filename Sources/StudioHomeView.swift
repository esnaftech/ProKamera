import PhotosUI
import SwiftUI

enum StudioTool: String, Identifiable {
    case style, dump, carousel
    var id: String { rawValue }

    var title: String {
        switch self {
        case .style: return "Fotoğrafları Stillendir"
        case .dump: return "Dump Oluştur"
        case .carousel: return "Karusel Oluştur"
        }
    }

    var detail: String {
        switch self {
        case .style:
            return "Farklı makinelerden gelen fotoğrafları aynı ton, renk ve derinliğe getir. 21 hazır kamera stili."
        case .dump:
            return "Fotoğraflar slayt sınırlarından taşar; kaydırınca tek parça panorama gibi akar."
        case .carousel:
            return "Kapak, içerik ve kapanış slaytlarıyla temalı, yazılı kaydırmalı gönderi."
        }
    }

    var icon: String {
        switch self {
        case .style: return "camera.filters"
        case .dump: return "rectangle.split.3x1.fill"
        case .carousel: return "square.stack.3d.forward.dottedline.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .style: return [Color(red: 0.95, green: 0.55, blue: 0.25), Color(red: 0.55, green: 0.20, blue: 0.45)]
        case .dump: return [Color(red: 0.20, green: 0.55, blue: 0.75), Color(red: 0.10, green: 0.20, blue: 0.45)]
        case .carousel: return [Color(red: 0.55, green: 0.75, blue: 0.40), Color(red: 0.15, green: 0.40, blue: 0.35)]
        }
    }
}

struct StudioSession: Identifiable {
    let id = UUID()
    let tool: StudioTool
    let photos: [StudioPhoto]
}

/// Yaratıcı araçlar: stillendirme, dump ve karusel.
struct StudioHomeView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var pendingTool: StudioTool?
    @State private var showPicker = false
    @State private var loading = false
    @State private var message: String?
    @State private var session: StudioSession?

    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Stüdyo").font(.largeTitle.bold())
                    Text("Galeriden fotoğraf seç, gerisini birlikte yapalım.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
            }
            ScrollView {
                VStack(spacing: 14) {
                    ForEach([StudioTool.style, .dump, .carousel]) { tool in
                        Button {
                            pendingTool = tool
                            showPicker = true
                        } label: {
                            card(tool)
                        }
                        .disabled(loading)
                    }
                    if let message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.yellow)
                    }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(.white)
        .overlay {
            if loading {
                ZStack {
                    Color.black.opacity(0.6).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView().tint(.white).scaleEffect(1.4)
                        Text("Fotoğraflar hazırlanıyor…").font(.subheadline)
                    }
                }
            }
        }
        .photosPicker(isPresented: $showPicker, selection: $pickerItems, maxSelectionCount: 20,
                      selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .current)
        .onChange(of: pickerItems) { _, items in
            load(items)
        }
        .fullScreenCover(item: $session) { session in
            switch session.tool {
            case .style: StyleStudioView(photos: session.photos)
            case .dump: CollageEditorView(kind: .dump, photos: session.photos)
            case .carousel: CollageEditorView(kind: .carousel, photos: session.photos)
            }
        }
    }

    private func card(_ tool: StudioTool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: tool.icon)
                .font(.system(size: 30, weight: .semibold))
                .frame(width: 60, height: 60)
                .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 6) {
                Text(tool.title).font(.title3.bold())
                Text(tool.detail)
                    .font(.footnote)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                Label("Fotoğraf seç", systemImage: "photo.on.rectangle.angled")
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.2), in: Capsule())
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: tool.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 24))
    }

    private func load(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty, let tool = pendingTool else { return }
        loading = true
        message = nil
        Task {
            var datas: [Data] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    datas.append(data)
                }
            }
            let collected = datas
            let photos = await Task.detached(priority: .userInitiated) { () -> [StudioPhoto] in
                collected.compactMap { data in
                    autoreleasepool { StudioPhoto.make(from: data) }
                }
            }.value
            loading = false
            pickerItems = []
            if photos.isEmpty {
                message = "Seçilen fotoğraflar açılamadı."
            } else {
                session = StudioSession(tool: tool, photos: photos)
            }
        }
    }
}
