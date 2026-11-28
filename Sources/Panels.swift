import SwiftUI

enum Panel: String, CaseIterable, Identifiable {
    case presets = "Preset"
    case filters = "Filtre"
    case effects = "Efekt"
    case adjust = "Ayar"
    case depth = "Derinlik"
    case settings = "Ayarlar"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .presets: return "wand.and.stars"
        case .filters: return "camera.filters"
        case .effects: return "sparkles"
        case .adjust: return "slider.horizontal.3"
        case .depth: return "camera.aperture"
        case .settings: return "gearshape.fill"
        }
    }

    /// Alt çubuktaki araçlar (ayarlar üst çubuktan açılır).
    static let tools: [Panel] = [.presets, .filters, .effects, .adjust, .depth]
}

/// Alt kısımda açılan araç paneli. Vizörün üstünü kapatmaz.
struct PanelView: View {
    @ObservedObject var model: CameraModel
    let panel: Panel
    let close: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            header
            content
                .frame(height: 212, alignment: .top)
        }
        .padding(.top, 10)
        .background(Color(white: 0.08))
    }

    private var header: some View {
        HStack {
            Text(panel.rawValue)
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
            // Panel açıkken de çekim yapılabilsin.
            ShutterButton(model: model, size: 52)
            Button(action: close) {
                Image(systemName: "chevron.down")
                    .font(.title3.bold())
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder private var content: some View {
        switch panel {
        case .presets: PresetPanel(model: model)
        case .filters: FilterPanel(model: model)
        case .effects: EffectPanel(model: model)
        case .adjust: AdjustPanel(model: model)
        case .depth: DepthPanel(model: model)
        case .settings: SettingsPanel(model: model)
        }
    }
}

/// Küçük resimli seçim kartı.
struct Card: View {
    let title: String
    let image: UIImage?
    let icon: String
    let selected: Bool

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.10))
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                }
                if image == nil || icon == "wand.and.stars" {
                    Image(systemName: icon)
                        .font(.title2)
                        .shadow(radius: 4)
                }
            }
            .frame(width: 76, height: 76)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(selected ? Color.yellow : Color.clear, lineWidth: 3)
            }
            Text(title)
                .font(.caption2.weight(selected ? .bold : .regular))
                .foregroundStyle(selected ? Color.yellow : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 80)
        }
    }
}

struct PresetPanel: View {
    @ObservedObject var model: CameraModel

    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(model.allPresets) { preset in
                        Button {
                            model.select(preset: preset)
                        } label: {
                            Card(title: preset.name,
                                 image: model.thumbnails["preset-\(preset.id)"],
                                 icon: preset.icon,
                                 selected: preset.id == model.activePresetID)
                        }
                        .contextMenu {
                            if model.customPresets.contains(preset) {
                                Button("Sil", role: .destructive) { model.delete(preset: preset) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 3)
            }
            Button {
                model.saveCurrentAsPreset()
            } label: {
                Label("Şu anki ayarı kaydet", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
        }
    }
}

struct FilterPanel: View {
    @ObservedObject var model: CameraModel

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(Look.allCases) { look in
                        Button {
                            model.look = look
                            if model.adjust.intensity == 0 { model.adjust.intensity = 1 }
                            model.edited()
                        } label: {
                            Card(title: look.title,
                                 image: model.thumbnails["look-\(look.rawValue)"],
                                 icon: "camera.filters",
                                 selected: look == model.look)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 3)
            }
            BigSlider(title: "Filtre gücü", value: model.binding(\.intensity), range: 0...1)
        }
    }
}

struct EffectPanel: View {
    @ObservedObject var model: CameraModel
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Effect.allCases) { effect in
                let selected = effect == model.effect
                Button {
                    model.effect = effect
                    model.edited()
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: effect.icon).font(.title2)
                        Text(effect.title)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity, minHeight: 74)
                    .foregroundStyle(selected ? Color.black : Color.white)
                    .background(selected ? Color.yellow : Color.white.opacity(0.10),
                                in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .padding(.horizontal, 16)
    }
}

/// Fotoğraflar uygulamasındaki gibi: üstte parametre seçimi, altta tek büyük sürgü.
struct AdjustPanel: View {
    struct Item: Identifiable {
        let title: String
        let icon: String
        let path: WritableKeyPath<Adjustments, Float>
        let range: ClosedRange<Float>
        var id: String { title }
    }

    static let items: [Item] = [
        Item(title: "Netlik", icon: "triangle", path: \.sharpness, range: 0...1),
        Item(title: "Detay", icon: "circle.hexagongrid", path: \.clarity, range: 0...1),
        Item(title: "Kum sil", icon: "drop", path: \.denoise, range: 0...1),
        Item(title: "Pozlama", icon: "plusminus.circle", path: \.exposure, range: -1.5...1.5),
        Item(title: "Kontrast", icon: "circle.lefthalf.filled", path: \.contrast, range: -1...1),
        Item(title: "Doygunluk", icon: "paintpalette", path: \.saturation, range: -1...1),
        Item(title: "Sıcaklık", icon: "thermometer.medium", path: \.warmth, range: -1...1),
        Item(title: "Işık kıs", icon: "sun.max", path: \.highlights, range: 0...1),
        Item(title: "Gölgeler", icon: "moon", path: \.shadows, range: -1...1),
        Item(title: "Gren", icon: "circle.dotted", path: \.grain, range: 0...1),
        Item(title: "Köşe", icon: "viewfinder", path: \.vignette, range: 0...1)
    ]

    @ObservedObject var model: CameraModel
    @State private var selected = "Netlik"

    var body: some View {
        let item = Self.items.first { $0.title == selected } ?? Self.items[0]
        VStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(Self.items) { entry in
                        parameterButton(entry)
                    }
                }
                .padding(.horizontal, 20)
            }
            BigSlider(title: item.title, value: model.binding(item.path), range: item.range)
            Button("Tüm ayarları sıfırla") {
                model.adjust = Adjustments()
                model.edited()
            }
            .font(.footnote)
        }
    }

    private func parameterButton(_ item: Item) -> some View {
        let active = item.title == selected
        let changed = model.adjust[keyPath: item.path] != 0
        return Button {
            selected = item.title
        } label: {
            VStack(spacing: 5) {
                Image(systemName: item.icon)
                    .font(.title3)
                    .frame(width: 48, height: 48)
                    .foregroundStyle(active ? Color.black : (changed ? Color.yellow : Color.white))
                    .background(active ? Color.yellow : Color.white.opacity(0.10), in: Circle())
                Text(item.title)
                    .font(.caption2)
                    .foregroundStyle(active ? Color.yellow : Color.white)
            }
            .frame(width: 62)
        }
    }
}

struct DepthPanel: View {
    @ObservedObject var model: CameraModel

    var body: some View {
        VStack(spacing: 14) {
            if model.mode == .photo {
                Toggle("Arka plan derinliği", isOn: Binding(
                    get: { model.photoDepth },
                    set: { model.photoDepth = $0; model.edited() }))
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 24)
            }
            if model.blursBackground {
                // Sağa kaydırdıkça bulanıklık artar.
                BigSlider(title: String(format: "Bulanıklık  f/%.1f", model.aperture),
                          value: Binding(get: { 9.2 - model.aperture },
                                         set: { model.aperture = 9.2 - $0; model.edited() }),
                          range: 1.2...8,
                          showsValue: false)
                BigSlider(title: "Arka planı karart",
                          value: Binding(get: { model.backgroundDim },
                                         set: { model.backgroundDim = $0; model.edited() }),
                          range: 0...1)
                Picker("Tip", selection: Binding(
                    get: { model.bokeh },
                    set: { model.bokeh = $0; model.edited() })) {
                    ForEach(Bokeh.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)
            }
        }
    }
}

struct SettingsPanel: View {
    @ObservedObject var model: CameraModel

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Toggle("En net kareyi seç (3 çekim)", isOn: $model.bestShot)
                Toggle("Izgara", isOn: $model.showGrid)
                if model.mode == .photo, model.info.hasBayerRAW {
                    Toggle("RAW çekim", isOn: $model.useRAW)
                    if model.useRAW {
                        Toggle("DNG dosyasını da kaydet", isOn: $model.keepDNG)
                    }
                }
                if model.mode != .cinematic {
                    Toggle("Efektsiz orijinali de kaydet", isOn: $model.keepOriginal)
                }
                Divider()
                manualControls
                Text("ProKamera 4.0").font(.caption2).foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
    }

    @ViewBuilder private var manualControls: some View {
        BigSlider(title: "Pozlama telafisi", value: $model.manual.ev, range: model.info.evRange, inset: 0)
        Toggle("Elle ISO / enstantane", isOn: $model.manual.manualExposure)
        if model.manual.manualExposure {
            BigSlider(title: "ISO \(Int(model.manual.iso))", value: $model.manual.iso,
                      range: model.info.isoRange, showsValue: false, inset: 0)
            VStack(alignment: .leading) {
                Text("Enstantane 1/\(model.manual.shutterDenominator)").font(.caption)
                Slider(value: $model.manual.shutterIndex,
                       in: 0...Double(ManualSettings.shutterSpeeds.count - 1), step: 1)
            }
        }
        Toggle("Elle odak", isOn: $model.manual.manualFocus)
        if model.manual.manualFocus {
            BigSlider(title: "Odak", value: $model.manual.focus, range: 0...1, inset: 0)
        }
        Toggle("Elle beyaz ayarı", isOn: $model.manual.manualWhiteBalance)
        if model.manual.manualWhiteBalance {
            BigSlider(title: "\(Int(model.manual.kelvin)) K", value: $model.manual.kelvin,
                      range: 2500...8000, showsValue: false, inset: 0)
        }
    }
}

struct BigSlider: View {
    let title: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    var showsValue = true
    var inset: CGFloat = 24

    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Text(title).font(.caption.weight(.semibold))
                Spacer()
                if showsValue {
                    Text(String(format: "%.0f", value * 100))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.yellow)
                }
            }
            Slider(value: $value, in: range)
        }
        .padding(.horizontal, inset)
    }
}

extension CameraModel {
    /// Sürgüyle yapılan değişiklik preseti devreden çıkarır.
    func binding(_ path: WritableKeyPath<Adjustments, Float>) -> Binding<Float> {
        Binding(get: { self.adjust[keyPath: path] },
                set: { newValue in
                    self.adjust[keyPath: path] = newValue
                    self.edited()
                })
    }
}
