import SwiftUI
import UIKit

/// Колір категорії. Один і той самий у застосунку, віджеті та Live Activity.
/// На світлому тлі відтінок глибокий, на темному яскравий: текст і значки лишаються читабельними.
enum DailyTone: String, CaseIterable {
    case wake, care, food, road, study, gym, work, home, sleep, free, custom

    static func of(_ cat: String) -> DailyTone {
        switch cat {
        case "wake": return .wake
        case "hygiene", "face", "hair": return .care
        case "meal", "cook", "mealprep": return .food
        case "transport", "car", "walk", "pack": return .road
        case "college", "study", "spanish": return .study
        case "gym": return .gym
        case "work": return .work
        case "home", "shopping", "prep": return .home
        case "sleep": return .sleep
        case "free": return .free
        default: return .custom
        }
    }

    private var hex: (light: UInt32, dark: UInt32) {
        switch self {
        case .wake: return (0x945300, 0xFFC857)
        case .care: return (0x006C5C, 0x62DDC2)
        case .food: return (0xA94400, 0xFFA262)
        case .road: return (0x0A5AAF, 0x72B8FF)
        case .study: return (0x653AC0, 0xC1A3FF)
        case .gym: return (0xB4233E, 0xFF8593)
        case .work: return (0x00637F, 0x66D3F2)
        case .home: return (0x2A6D1F, 0x8EDF81)
        case .sleep: return (0x3F47B3, 0xA3AAFF)
        case .free: return (0x55616A, 0xB3BEC7)
        case .custom: return (0x9A2873, 0xF996D4)
        }
    }

    /// Колір значків і тексту. З «Підвищеним контрастом» в iOS — темніший на світлому тлі й світліший на темному, на картці від 8,5:1.
    var color: Color { Color(uiColor: ui) }
    var ui: UIColor {
        let h = hex
        return UIColor { t in
            let dark = t.userInterfaceStyle == .dark, base = dark ? h.dark : h.light
            return UIColor(rgb: t.accessibilityContrast == .high ? DailyTone.shifted(base, to: dark ? 255 : 0) : base)
        }
    }
    static func shifted(_ rgb: UInt32, to edge: Double) -> UInt32 {
        var out: UInt32 = 0
        for s: UInt32 in [16, 8, 0] {
            let c = Double((rgb >> s) & 0xFF)
            out |= UInt32((c + (edge - c) * 0.3).rounded()) << s
        }
        return out
    }
    /// Тихе тло картки або капсули.
    var soft: Color {
        let base = ui
        return Color(uiColor: UIColor { t in base.resolvedColor(with: t).withAlphaComponent(t.userInterfaceStyle == .dark ? 0.18 : 0.12) })
    }
    /// Тло головної картки й віджета: від кольору вгорі до майже чистої поверхні. На світлому тлі слабше, щоб кольоровий підпис мав контраст від 4,5:1.
    var wash: LinearGradient {
        let base = ui
        func shade(_ light: CGFloat, _ dark: CGFloat) -> Color { Color(uiColor: UIColor { t in base.resolvedColor(with: t).withAlphaComponent(t.userInterfaceStyle == .dark ? dark : light) }) }
        return LinearGradient(colors: [shade(0.15, 0.24), shade(0.05, 0.07)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    /// Другорядний текст у віджеті: темніший за системний.
    static let quiet = Color.primary.opacity(0.68)
    /// Текст і значок на суцільному кольорі.
    var on: Color { Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: 0x10151A) : .white }) }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

extension VBlock { var tone: DailyTone { DailyTone.of(cat) } }
extension VView {
    var tone: DailyTone { DailyTone.of(cat) }
    /// Частка справи, що вже минула, для кільця й смуги.
    func elapsed(at now: Date) -> Double {
        let all = curEnd.timeIntervalSince(curStart)
        return all > 60 ? min(1, max(0, now.timeIntervalSince(curStart) / all)) : 0
    }
}
