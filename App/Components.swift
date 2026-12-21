import SwiftUI
import UIKit

enum DailyPalette {
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.48, green: 0.83, blue: 0.75, alpha: 1)
            : UIColor(red: 0.08, green: 0.38, blue: 0.33, alpha: 1)
    })
    static let onAccent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? .black : .white
    })
}

struct DailyPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color(.systemBackground))
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(Color.primary.opacity(configuration.isPressed ? 0.76 : 1), in: RoundedRectangle(cornerRadius: 16))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.smooth(duration: 0.18), value: configuration.isPressed)
    }
}

/// Картка: спокійна площина з тонкою межею, як у Reminders і Fitness.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.title3.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
    }
}

/// Кружок зі значком категорії; стан видно з форми, а не з кольору.
struct BlockGlyph: View {
    let symbol: String
    let state: String
    var size: CGFloat = 30
    var body: some View {
        ZStack {
            Circle().fill(state == "now" ? Color.primary : Color(.tertiarySystemFill))
            Image(systemName: state == "done" ? "checkmark" : state == "skipped" ? "forward.end" : symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(state == "now" ? Color(.systemBackground) : state == "done" || state == "past" ? Color.secondary : Color.primary)
        }
        .frame(width: size, height: size)
    }
}

struct StatusText: View {
    let st: String
    var body: some View {
        let t: String = ["done": "Виконано", "skipped": "Пропущено", "overdue": "Не відмічено", "past": "Не відмічено", "moved": "Перенесено", "cancelled": "Скасовано", "now": "Зараз", "ask": "Уточнити"][st] ?? ""
        if !t.isEmpty {
            Text(t).font(.caption.weight(st == "now" ? .semibold : .regular)).foregroundStyle(st == "now" ? .primary : .secondary)
        }
    }
}

/// Кругова шкала прогресу дня.
struct ProgressRing: View {
    let value: Double
    var line: CGFloat = 6
    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: line)
            Circle().trim(from: 0, to: max(0.001, min(1, value)))
                .stroke(DailyPalette.accent, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(.smooth, value: value)
    }
}

struct Pill: View {
    let text: String
    var symbol: String? = nil
    var body: some View {
        HStack(spacing: 4) {
            if let s = symbol { Image(systemName: s).font(.caption2.weight(.semibold)) }
            Text(text).font(.caption.weight(.medium))
        }
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background(Color(.tertiarySystemFill), in: Capsule())
    }
}

struct EmptyNote: View {
    let symbol: String
    let text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(.secondary)
            Text(text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40)
    }
}

/// Час у хвилинах ↔ Date для DatePicker.
func timeBinding(_ get: @escaping () -> String, _ set: @escaping (String) -> Void) -> Binding<Date> {
    Binding(
        get: { DailyFormat.date(DailyFormat.key(Date()), minute: DailyFormat.minutes(get())) },
        set: { d in
            var c = Calendar(identifier: .gregorian); c.timeZone = DailyFormat.tz
            let x = c.dateComponents([.hour, .minute], from: d)
            set(String(format: "%02d:%02d", x.hour ?? 0, x.minute ?? 0))
        })
}
