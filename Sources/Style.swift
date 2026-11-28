import Foundation

/// Kullanıcının sürgülerle yaptığı ayarlar.
struct Adjustments: Equatable, Codable {
    var intensity: Float = 1
    var exposure: Float = 0
    var contrast: Float = 0
    var saturation: Float = 0
    var warmth: Float = 0
    var highlights: Float = 0
    var shadows: Float = 0
    var sharpness: Float = 0.3
    var clarity: Float = 0.15
    var denoise: Float = 0
    var grain: Float = 0
    var vignette: Float = 0

    /// Hiçbir işlem yapmayan ayar.
    static var neutral: Adjustments {
        Adjustments(intensity: 0, sharpness: 0, clarity: 0)
    }
}

enum Effect: String, CaseIterable, Identifiable, Codable {
    case off, mist, dream, leak, miniature, fringe, date, bars
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .off: return "circle.slash"
        case .mist: return "cloud.fog.fill"
        case .dream: return "sparkles"
        case .leak: return "sun.max.fill"
        case .miniature: return "building.2.fill"
        case .fringe: return "camera.filters"
        case .date: return "calendar"
        case .bars: return "film"
        }
    }

    var title: String {
        switch self {
        case .off: return "Efektsiz"
        case .mist: return "Sis filtresi"
        case .dream: return "Rüya"
        case .leak: return "Işık sızıntısı"
        case .miniature: return "Minyatür"
        case .fringe: return "Retro lens"
        case .date: return "Tarih damgası"
        case .bars: return "Sinema bandı"
        }
    }
}

enum Aspect: String, CaseIterable, Identifiable {
    case fourThree = "4:3"
    case threeTwo = "3:2"
    case wide = "16:9"
    case square = "1:1"
    var id: String { rawValue }

    /// Uzun kenar / kısa kenar.
    var ratio: CGFloat {
        switch self {
        case .fourThree: return 4.0 / 3.0
        case .threeTwo: return 3.0 / 2.0
        case .wide: return 16.0 / 9.0
        case .square: return 1
        }
    }
}

enum Bokeh: String, CaseIterable, Identifiable, Codable {
    case soft = "Yumuşak"
    case lens = "Mercek"
    var id: String { rawValue }
}

/// Vizör, fotoğraf ve videoda ortak ayarlar.
struct Style {
    var look: Look = .natural
    var adjust = Adjustments()
    var effect: Effect = .off
    var crop: CGFloat = 1
    /// `nil`: görüntünün kendi oranı korunur (video).
    var aspect: Aspect?
    var blurBackground = false
    var aperture: Float = 2.0
    var bokeh: Bokeh = .soft
    var backgroundDim: Float = 0
}
