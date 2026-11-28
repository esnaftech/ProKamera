import Foundation

extension Look: Codable {}

/// Tek dokunuşla uygulanan ayar paketi: renk, netlik, efekt ve derinlik birlikte.
struct Preset: Identifiable, Equatable, Codable {
    var id: String
    var name: String
    var icon: String
    var look: Look = .natural
    var adjust = Adjustments()
    var effect: Effect = .off
    var depth = false
    var aperture: Float = 2.0
    var bokeh: Bokeh = .soft
    var dim: Float = 0

    static let autoID = "auto"
    static let auto = Preset(id: autoID, name: "Otomatik", icon: "wand.and.stars")

    static let builtIn: [Preset] = [
        auto, crisp, portrait, landscape, night, food, street, cinema, flash, film, drama, product
    ]

    static let crisp = Preset(
        id: "crisp", name: "Doğal Net", icon: "scope",
        adjust: Adjustments(contrast: 0.08, saturation: 0.05, highlights: 0.2, shadows: 0.15,
                            sharpness: 0.5, clarity: 0.25))

    static let portrait = Preset(
        id: "portrait", name: "Portre Pro", icon: "person.crop.square",
        look: .canon,
        adjust: Adjustments(intensity: 0.55, exposure: 0.1, warmth: 0.08, highlights: 0.2, shadows: 0.2,
                            sharpness: 0.35, clarity: 0),
        depth: true, aperture: 2.0, bokeh: .lens)

    static let landscape = Preset(
        id: "landscape", name: "Manzara", icon: "mountain.2.fill",
        look: .nikon,
        adjust: Adjustments(intensity: 0.5, saturation: 0.12, highlights: 0.45, shadows: 0.25,
                            sharpness: 0.6, clarity: 0.45))

    static let night = Preset(
        id: "night", name: "Gece", icon: "moon.stars.fill",
        look: .night,
        adjust: Adjustments(intensity: 0.3, contrast: 0.08, highlights: 0.35, shadows: 0.35,
                            sharpness: 0.2, clarity: 0.1, denoise: 0.5))

    static let food = Preset(
        id: "food", name: "Yemek", icon: "fork.knife",
        look: .canon,
        adjust: Adjustments(intensity: 0.45, exposure: 0.15, saturation: 0.18, warmth: 0.2,
                            sharpness: 0.5, clarity: 0.3),
        depth: true, aperture: 3.5)

    static let street = Preset(
        id: "street", name: "Sokak", icon: "figure.walk",
        look: .lumix,
        adjust: Adjustments(intensity: 0.8, contrast: 0.25, sharpness: 0.5, clarity: 0.4, grain: 0.15))

    static let cinema = Preset(
        id: "cinema", name: "Sinema", icon: "film.fill",
        look: .cinema,
        adjust: Adjustments(intensity: 0.85, highlights: 0.2, sharpness: 0.25, clarity: 0.1, grain: 0.08),
        effect: .bars, depth: true, aperture: 2.4, bokeh: .lens)

    static let flash = Preset(
        id: "flash", name: "Retro Flaş", icon: "bolt.fill",
        look: .compact,
        adjust: Adjustments(intensity: 0.9, sharpness: 0.35, clarity: 0.1),
        effect: .date)

    static let film = Preset(
        id: "film", name: "Analog Film", icon: "camera.fill",
        look: .kodak,
        adjust: Adjustments(intensity: 0.85, sharpness: 0.2, clarity: 0, grain: 0.3),
        effect: .mist)

    static let drama = Preset(
        id: "drama", name: "Dramatik S/B", icon: "circle.lefthalf.filled",
        look: .noir,
        adjust: Adjustments(intensity: 0.9, sharpness: 0.55, clarity: 0.5))

    static let product = Preset(
        id: "product", name: "Ürün", icon: "shippingbox.fill",
        adjust: Adjustments(exposure: 0.1, saturation: 0.08, sharpness: 0.65, clarity: 0.35),
        depth: true, aperture: 2.8, dim: 0.2)
}

/// Otomatik modun tanıdığı sahneler.
enum SceneKind: Equatable {
    case general, portrait, night, landscape

    var title: String {
        switch self {
        case .general: return "Genel"
        case .portrait: return "Portre"
        case .night: return "Gece"
        case .landscape: return "Aydınlık"
        }
    }

    var preset: Preset {
        switch self {
        case .general: return .crisp
        case .portrait: return .portrait
        case .night: return .night
        case .landscape: return .landscape
        }
    }
}
