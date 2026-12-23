import SwiftUI
import UIKit

// MARK: - Мова дизайну
// Один акцент, дві площини (тло й картка), відступи кратні 4, великі цифри однакової ширини.

enum DailyPalette {
    static let accent = Color(uiColor: UIColor { traits in
        let dark = traits.userInterfaceStyle == .dark, strong = traits.accessibilityContrast == .high
        return dark
            ? UIColor(red: strong ? 0.56 : 0.40, green: strong ? 0.95 : 0.85, blue: strong ? 0.85 : 0.73, alpha: 1)
            : UIColor(red: 0.0, green: strong ? 0.32 : 0.43, blue: strong ? 0.28 : 0.38, alpha: 1)
    })
    static let onAccent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? .black : .white
    })
    static let surface = Color(.secondarySystemGroupedBackground)
    static let back = Color(.systemGroupedBackground)
    static let soft = accent.opacity(0.13)
    static let line = Color.primary.opacity(0.10)
}

enum DailySpace {
    static let edge: CGFloat = 16
    static let gap: CGFloat = 12
    static let radius: CGFloat = 20
}

/// Головна дія екрана: на всю ширину, під великий палець.
struct DailyPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(DailyPalette.onAccent)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(minHeight: 52)
            .background(DailyPalette.accent.opacity(!enabled ? 0.4 : configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
    }
}

/// Другорядна дія поруч із головною.
struct DailySecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(.primary)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(Color.primary.opacity(configuration.isPressed ? 0.16 : 0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DailyPalette.surface, in: RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous))
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.title3.weight(.semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Рядок «підпис зліва, значення справа», який на великому тексті стає двома рядками.
struct ValueRow: View {
    let title: String
    let value: String
    var note = ""
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if type.isAccessibilitySize {
                Text(title).foregroundStyle(.secondary)
                Text(value).font(.body.weight(.semibold).monospacedDigit())
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                    Spacer(minLength: 12)
                    Text(value).font(.body.weight(.semibold).monospacedDigit()).multilineTextAlignment(.trailing)
                }
            }
            if !note.isEmpty { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct StatusText: View {
    let st: String
    static let names: [String: String] = ["done": "Виконано", "skipped": "Пропущено", "overdue": "Не відмічено", "past": "Не відмічено", "moved": "Перенесено", "cancelled": "Скасовано", "now": "Зараз", "ask": "Уточнити"]
    var body: some View {
        if let t = StatusText.names[st] { Text(t).font(.caption).foregroundStyle(.secondary) }
    }
}

/// Кругова шкала прогресу.
struct ProgressRing: View {
    let value: Double
    var line: CGFloat = 6
    var body: some View {
        ZStack {
            Circle().stroke(DailyPalette.line, lineWidth: line)
            Circle().trim(from: 0, to: max(0.001, min(1, value)))
                .stroke(DailyPalette.accent, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .accessibilityHidden(true)
    }
}

struct Pill: View {
    let text: String
    var symbol: String? = nil
    var strong = false
    var body: some View {
        HStack(spacing: 5) {
            if let s = symbol { Image(systemName: s).font(.caption2.weight(.semibold)) }
            Text(text).font(.footnote.weight(.medium))
        }
        .foregroundStyle(strong ? DailyPalette.accent : .primary)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(strong ? DailyPalette.soft : Color.primary.opacity(0.07), in: Capsule())
    }
}

struct EmptyNote: View {
    let symbol: String
    let text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40).padding(.horizontal, 24)
    }
}

/// Рядок-вхід до розділу: значок, назва, короткий живий підпис.
struct RowLabel: View {
    let title: String
    let symbol: String
    var note = ""
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 28
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(DailyPalette.accent).frame(width: iconWidth).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if !note.isEmpty { Text(note).font(.footnote.monospacedDigit()).foregroundStyle(.secondary) }
            }
        }
    }
}

/// Режим дня коротко: канікули, практика, навчання.
enum DailyModeText {
    static func symbol(_ kind: String) -> String {
        switch kind { case "vacation": return "sun.max"; case "work": return "briefcase"; case "college": return "graduationcap"; default: return "calendar" }
    }
    static func range(_ from: String, _ to: String) -> String {
        guard !from.isEmpty, !to.isEmpty else { return "" }
        let a = DailyFormat.dayMonth(DailyFormat.date(from))
        return from == to ? a : a + " – " + DailyFormat.dayMonth(DailyFormat.date(to))
    }
    static func next(_ m: VMode) -> String {
        guard !m.nextKey.isEmpty else { return "" }
        let day = DailyFormat.dayMonth(DailyFormat.date(m.nextKey)), wake = m.wake.isEmpty ? "" : ", підйом о " + m.wake
        return "З \(day): \(m.next)\(wake)"
    }
}

/// Час у хвилинах ↔ Date для DatePicker.
func timeBinding(_ get: @escaping () -> String, _ set: @escaping (String) -> Void) -> Binding<Date> {
    Binding(
        get: { DailyFormat.date(DailyFormat.key(DailyClock.now), minute: DailyFormat.minutes(get())) },
        set: { d in
            let x = DailyFormat.calendar.dateComponents([.hour, .minute], from: d)
            set(String(format: "%02d:%02d", x.hour ?? 0, x.minute ?? 0))
        })
}

func shiftKey(_ key: String, _ days: Int) -> String {
    DailyFormat.key(DailyFormat.calendar.date(byAdding: .day, value: days, to: DailyFormat.date(key)) ?? DailyFormat.date(key))
}