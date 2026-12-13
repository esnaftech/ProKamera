import SwiftUI

/// Kaydırmalı dump düzenleri. Fotoğraflar slayt sınırlarının üstüne taşar; kaydırınca tek parça panorama gibi akar.
enum DumpTemplate: String, CaseIterable, Identifiable {
    case flow, scatter, tape, hero, filmstrip, mosaic, stairs
    var id: String { rawValue }

    var title: String {
        switch self {
        case .flow: return "Akış"
        case .scatter: return "Dağınık"
        case .tape: return "Bantlı"
        case .hero: return "Kahraman"
        case .filmstrip: return "Film Şeridi"
        case .mosaic: return "Mozaik"
        case .stairs: return "Merdiven"
        }
    }

    var icon: String {
        switch self {
        case .flow: return "water.waves"
        case .scatter: return "square.on.square.dashed"
        case .tape: return "bandage.fill"
        case .hero: return "star.square.fill"
        case .filmstrip: return "film"
        case .mosaic: return "square.grid.3x2.fill"
        case .stairs: return "stairs"
        }
    }

    var backdrop: Backdrop {
        switch self {
        case .flow: return .white
        case .scatter: return .cream
        case .tape: return .grid
        case .hero: return .blush
        case .filmstrip: return .film
        case .mosaic: return .black
        case .stairs: return .sage
        }
    }
}

/// Karusel temaları: her slayt ayrı bir sayfa, kapak ve kapanış dahil.
enum CarouselTheme: String, CaseIterable, Identifiable {
    case editorial, minimal, magazine, film, scrapbook, bold
    var id: String { rawValue }

    var title: String {
        switch self {
        case .editorial: return "Editoryal"
        case .minimal: return "Minimal"
        case .magazine: return "Dergi"
        case .film: return "Film"
        case .scrapbook: return "Defter"
        case .bold: return "Cesur"
        }
    }

    var icon: String {
        switch self {
        case .editorial: return "text.quote"
        case .minimal: return "square"
        case .magazine: return "newspaper.fill"
        case .film: return "film.stack"
        case .scrapbook: return "scribble.variable"
        case .bold: return "bolt.fill"
        }
    }

    var backdrop: Backdrop {
        switch self {
        case .editorial: return .cream
        case .minimal: return .white
        case .magazine: return .black
        case .film: return .film
        case .scrapbook: return .grid
        case .bold: return .sunset
        }
    }

    var titleFont: TextFont {
        switch self {
        case .editorial: return .italic
        case .minimal: return .sans
        case .magazine: return .condensed
        case .film: return .mono
        case .scrapbook: return .script
        case .bold: return .condensed
        }
    }

    var bodyFont: TextFont {
        switch self {
        case .scrapbook: return .script
        case .magazine: return .serif
        case .bold: return .sans
        default: return .mono
        }
    }

    var frame: FrameStyle {
        switch self {
        case .editorial, .magazine: return .none
        case .minimal: return .shadow
        case .film: return .film
        case .scrapbook: return .tape
        case .bold: return .border
        }
    }

    /// Kapak fotoğrafı slaytı baştan sona kaplasın mı?
    var fullBleedCover: Bool { self == .magazine || self == .bold }
}

enum CollageLayout {
    // MARK: Yardımcılar

    /// Genişliği slayt-genişliği biriminde olan fotoğrafın yüksekliği (slayt-yüksekliği biriminde).
    private static func height(_ width: CGFloat, aspect: CGFloat, ratio: CGFloat) -> CGFloat {
        width * ratio / max(aspect, 0.1)
    }

    /// Yükseklik sınırı aşılıyorsa genişliği küçültür.
    private static func fit(_ width: CGFloat, aspect: CGFloat, ratio: CGFloat, maxHeight: CGFloat) -> CGFloat {
        let h = height(width, aspect: aspect, ratio: ratio)
        return h > maxHeight ? maxHeight * aspect / ratio : width
    }

    private static func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        min(max(value, lower), upper)
    }

    private static func photo(_ index: Int, x: CGFloat, y: CGFloat, width: CGFloat, aspect: CGFloat,
                              rotation: CGFloat = 0, frame: FrameStyle = .none) -> CollageItem {
        CollageItem(kind: .photo(index), center: CGPoint(x: x, y: y), width: width, aspect: aspect,
                    rotation: Double(rotation), frame: frame)
    }

    private static func text(_ string: String, x: CGFloat, y: CGFloat, size: CGFloat, font: TextFont,
                             tone: TextTone = .ink, rotation: CGFloat = 0) -> CollageItem {
        CollageItem(kind: .text(string), center: CGPoint(x: x, y: y), width: size,
                    rotation: Double(rotation), font: font, tone: tone)
    }

    // MARK: Dump

    static func dump(_ template: DumpTemplate, photos: [CollagePhoto], slides: Int, format: SlideFormat,
                     title: String, seed: UInt64) -> [CollageItem] {
        var rng = SeededRandom(state: seed)
        let n = photos.count
        guard n > 0 else { return [] }
        let total = CGFloat(slides)
        let ratio = format.ratio
        // Slayt başına çok fotoğraf varsa hepsi biraz küçülür.
        let density = CGFloat(n) / total
        let crowd: CGFloat = density > 2.2 ? 2.2 / density : 1
        var items: [CollageItem] = []

        switch template {
        case .scatter:
            for i in 0..<n {
                let aspect: CGFloat = 0.92
                let w = fit(rng.range(0.46, 0.6) * crowd, aspect: aspect, ratio: ratio, maxHeight: 0.56)
                let x = (CGFloat(i) + 0.5) * total / CGFloat(n) + rng.range(-0.1, 0.1)
                items.append(photo(i, x: x, y: 0.5 + rng.range(-0.15, 0.15), width: w, aspect: aspect,
                                   rotation: rng.range(-11, 11), frame: .polaroid))
            }
            items.append(text(title, x: 0.5, y: 0.08, size: 0.08, font: .script, rotation: -4))

        case .flow:
            // Büyük bir kare, ardından üst üste iki küçük: SCRL tarzı ritim.
            var columns: [[Int]] = []
            var i = 0
            while i < n {
                if i % 3 == 0 {
                    columns.append([i])
                    i += 1
                } else {
                    columns.append(i + 1 < n ? [i, i + 1] : [i])
                    i += 2
                }
            }
            var widths: [CGFloat] = []
            var aspects: [Int: CGFloat] = [:]
            for column in columns {
                if column.count == 1, column[0] % 3 == 0 {
                    let a = clamp(photos[column[0]].aspect, 0.7, 1.45)
                    aspects[column[0]] = a
                    widths.append(fit(0.8, aspect: a, ratio: ratio, maxHeight: 0.84))
                } else {
                    var w: CGFloat = 0.42
                    for index in column {
                        let a = clamp(photos[index].aspect, 0.8, 1.3)
                        aspects[index] = a
                        w = min(w, fit(0.42, aspect: a, ratio: ratio, maxHeight: column.count == 2 ? 0.4 : 0.6))
                    }
                    widths.append(w)
                }
            }
            var gap: CGFloat = 0.06
            let sum = widths.reduce(0, +)
            let gaps = gap * CGFloat(columns.count + 1)
            if sum + gaps > total {
                let factor = (total - gaps) / sum
                widths = widths.map { $0 * factor }
            } else {
                gap = (total - sum) / CGFloat(columns.count + 1)
            }
            var cursor = gap
            for (c, column) in columns.enumerated() {
                let w = widths[c]
                let x = cursor + w / 2
                if column.count == 2 {
                    items.append(photo(column[0], x: x, y: 0.27, width: w, aspect: aspects[column[0]] ?? 1))
                    items.append(photo(column[1], x: x, y: 0.73, width: w, aspect: aspects[column[1]] ?? 1))
                } else {
                    let big = column[0] % 3 == 0
                    let y = big ? 0.5 : (c % 2 == 0 ? 0.33 : 0.67)
                    items.append(photo(column[0], x: x, y: y, width: w, aspect: aspects[column[0]] ?? 1))
                }
                cursor += w + gap
            }

        case .mosaic:
            let rows = n <= slides ? 1 : (n <= slides * 4 ? 2 : 3)
            let cols = Int((Double(n) / Double(rows)).rounded(.up))
            let margin: CGFloat = 0.06
            let gap: CGFloat = 0.035
            let gapY = gap * ratio
            let marginY: CGFloat = 0.08
            let cellW = (total - 2 * margin - gap * CGFloat(cols - 1)) / CGFloat(cols)
            let cellH = (1 - 2 * marginY - gapY * CGFloat(rows - 1)) / CGFloat(rows)
            let aspect = cellW / cellH * ratio
            for i in 0..<n {
                let r = i / cols
                let c = i % cols
                let inRow = min(cols, n - r * cols)
                let shift = CGFloat(cols - inRow) * (cellW + gap) / 2
                items.append(photo(i, x: margin + shift + CGFloat(c) * (cellW + gap) + cellW / 2,
                                   y: marginY + CGFloat(r) * (cellH + gapY) + cellH / 2,
                                   width: cellW, aspect: aspect, frame: .rounded))
            }

        case .filmstrip:
            let aspect: CGFloat = 1.5
            var w = 0.5 * aspect / ratio
            var gap: CGFloat = 0.04
            if CGFloat(n) * w + gap * CGFloat(n + 1) > total {
                w = (total - gap * CGFloat(n + 1)) / CGFloat(n)
            } else {
                gap = (total - CGFloat(n) * w) / CGFloat(n + 1)
            }
            for i in 0..<n {
                let x = gap + CGFloat(i) * (w + gap) + w / 2
                items.append(photo(i, x: x, y: 0.5, width: w, aspect: aspect))
                items.append(text("▸ \(i + 1)A", x: x, y: 0.105, size: 0.03, font: .mono, tone: .accent))
            }
            for s in 0..<slides {
                items.append(text("PROKAMERA 400  ·  \(s * 6 + 12)", x: CGFloat(s) + 0.5, y: 0.915,
                                  size: 0.026, font: .mono, tone: .accent))
            }

        case .stairs:
            let steps: [CGFloat] = [0.3, 0.5, 0.7]
            for i in 0..<n {
                let aspect = clamp(photos[i].aspect, 0.75, 1.0)
                let w = fit(0.5 * crowd, aspect: aspect, ratio: ratio, maxHeight: 0.42)
                items.append(photo(i, x: (CGFloat(i) + 0.5) * total / CGFloat(n), y: steps[i % 3],
                                   width: w, aspect: aspect, frame: .border))
            }

        case .tape:
            for i in 0..<n {
                let aspect = clamp(photos[i].aspect, 0.75, 1.33)
                let w = fit(rng.range(0.42, 0.55) * crowd, aspect: aspect, ratio: ratio, maxHeight: 0.4)
                let y = (i % 2 == 0 ? 0.34 : 0.68) + rng.range(-0.04, 0.04)
                items.append(photo(i, x: (CGFloat(i) + 0.5) * total / CGFloat(n) + rng.range(-0.06, 0.06),
                                   y: y, width: w, aspect: aspect, rotation: rng.range(-6, 6), frame: .tape))
            }
            items.append(text(title, x: 0.42, y: 0.09, size: 0.1, font: .script, tone: .accent, rotation: -5))

        case .hero:
            let heroAspect = clamp(photos[0].aspect, 0.8, 1.6)
            let wide = slides >= 2
            let heroW = fit(wide ? 1.25 : 0.8, aspect: heroAspect, ratio: ratio, maxHeight: 0.78)
            items.append(photo(0, x: wide ? 1.0 : 0.5, y: 0.53, width: heroW, aspect: heroAspect, frame: .shadow))
            let rest = n - 1
            if rest > 0 {
                let start: CGFloat = wide ? 1.0 + heroW / 2 + 0.05 : 0
                let span = max(total - start, 0.5)
                for k in 0..<rest {
                    let index = k + 1
                    let aspect = clamp(photos[index].aspect, 0.75, 1.25)
                    let w = fit(0.4 * crowd, aspect: aspect, ratio: ratio, maxHeight: 0.38)
                    let x = start + (CGFloat(k) + 0.5) * span / CGFloat(rest)
                    items.append(photo(index, x: min(x, total - 0.1), y: k % 2 == 0 ? 0.3 : 0.7,
                                       width: w, aspect: aspect, rotation: rng.range(-4, 4), frame: .border))
                }
            }
            items.append(text(title, x: 0.36, y: 0.07, size: 0.09, font: .serif))
        }
        return items
    }

    // MARK: Karusel

    static func carousel(_ theme: CarouselTheme, photos: [CollagePhoto], format: SlideFormat,
                         title: String, subtitle: String, seed: UInt64) -> (slides: Int, items: [CollageItem]) {
        var rng = SeededRandom(state: seed)
        let n = photos.count
        guard n > 0 else { return (1, []) }
        let ratio = format.ratio
        var items: [CollageItem] = []

        // Fotoğrafları slaytlara böl: 1, 2, 1, 3 ritmi (karıştırınca kayar).
        let pattern = [1, 2, 1, 3]
        var offset = Int(rng.next() % 4)
        var groups: [[Int]] = []
        var cursor = 1
        while cursor < n, groups.count < 17 {
            let size = min(pattern[offset % pattern.count], n - cursor)
            groups.append(Array(cursor..<(cursor + size)))
            cursor += size
            offset += 1
        }
        let slides = groups.count + 2

        // Kapak.
        if theme.fullBleedCover {
            items.append(photo(0, x: 0.5, y: 0.5, width: 1.0, aspect: ratio))
            items.append(text(title.uppercased(), x: 0.5, y: 0.17, size: 0.15, font: theme.titleFont, tone: .light))
            items.append(text(subtitle, x: 0.5, y: 0.88, size: 0.042, font: theme.bodyFont, tone: .light))
            items.append(text("kaydır →", x: 0.84, y: 0.96, size: 0.03, font: .mono, tone: .light))
        } else {
            let aspect = clamp(photos[0].aspect, 0.75, 1.1)
            let w = fit(0.78, aspect: aspect, ratio: ratio, maxHeight: 0.6)
            items.append(photo(0, x: 0.5, y: 0.43, width: w, aspect: aspect, frame: theme.frame))
            items.append(text(title, x: 0.5, y: 0.84, size: 0.1, font: theme.titleFont))
            items.append(text("01 — \(subtitle)", x: 0.5, y: 0.06, size: 0.032, font: theme.bodyFont))
            items.append(text("kaydır →", x: 0.84, y: 0.95, size: 0.03, font: .mono, tone: .accent))
        }

        // İçerik slaytları.
        for (g, group) in groups.enumerated() {
            let base = CGFloat(g + 1)
            let variant = Int(rng.next() % 2)
            switch group.count {
            case 1:
                let index = group[0]
                let aspect = clamp(photos[index].aspect, 0.7, 1.4)
                if variant == 0 {
                    let w = fit(0.82, aspect: aspect, ratio: ratio, maxHeight: 0.72)
                    items.append(photo(index, x: base + 0.5, y: 0.47, width: w, aspect: aspect, frame: theme.frame))
                } else {
                    let w = fit(0.66, aspect: aspect, ratio: ratio, maxHeight: 0.62)
                    items.append(photo(index, x: base + 0.42, y: 0.44, width: w, aspect: aspect,
                                       rotation: theme == .scrapbook ? rng.range(-5, 5) : 0, frame: theme.frame))
                    items.append(text("✦", x: base + 0.8, y: 0.86, size: 0.09, font: theme.titleFont,
                                      tone: .accent))
                }
            case 2:
                if variant == 0 {
                    for (k, index) in group.enumerated() {
                        let aspect = clamp(photos[index].aspect, 0.75, 1.3)
                        let w = fit(0.56, aspect: aspect, ratio: ratio, maxHeight: 0.42)
                        items.append(photo(index, x: base + (k == 0 ? 0.36 : 0.64), y: k == 0 ? 0.31 : 0.69,
                                           width: w, aspect: aspect,
                                           rotation: theme == .scrapbook ? rng.range(-6, 6) : 0, frame: theme.frame))
                    }
                } else {
                    for (k, index) in group.enumerated() {
                        let aspect: CGFloat = 0.72
                        let w = fit(0.42, aspect: aspect, ratio: ratio, maxHeight: 0.66)
                        items.append(photo(index, x: base + (k == 0 ? 0.27 : 0.73), y: 0.48,
                                           width: w, aspect: aspect, frame: theme.frame))
                    }
                }
            default:
                let top = group[0]
                let wTop = fit(0.84, aspect: 1.5, ratio: ratio, maxHeight: 0.42)
                items.append(photo(top, x: base + 0.5, y: 0.29, width: wTop, aspect: 1.5, frame: theme.frame))
                for (k, index) in group.dropFirst().enumerated() {
                    let w = fit(0.4, aspect: 1, ratio: ratio, maxHeight: 0.36)
                    items.append(photo(index, x: base + (k == 0 ? 0.28 : 0.72), y: 0.71,
                                       width: w, aspect: 1, frame: theme.frame))
                }
            }
            items.append(text(String(format: "%02d / %02d", g + 2, slides), x: base + 0.5, y: 0.955,
                              size: 0.028, font: .mono))
        }

        // Kapanış.
        let last = CGFloat(slides - 1)
        items.append(text("— son —", x: last + 0.5, y: 0.42, size: 0.12, font: theme.titleFont))
        items.append(text("kaydet · paylaş · etiketle", x: last + 0.5, y: 0.54, size: 0.036, font: theme.bodyFont,
                          tone: .accent))
        return (slides, items)
    }
}
