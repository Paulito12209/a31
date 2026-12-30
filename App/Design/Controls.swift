import A31Core
import SwiftUI

// Bedienelemente in den Farben der App. Die Vorlagen von iOS sind im Dunkeln grau.

/// Umschalter mit zwei oder drei Möglichkeiten nebeneinander.
struct SegmentPicker<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, label: String)]
    @Namespace private var space

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button {
                    guard !selected else { return }
                    UISelectionFeedbackGenerator().selectionChanged()
                    withAnimation(.snappy(duration: 0.25)) { selection = option.value }
                } label: {
                    Text(option.label)
                        .font(.app(15, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(selected ? Theme.onPrimary : Theme.text)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background { if selected { Capsule().fill(Theme.primary).matchedGeometryEffect(id: "auswahl", in: space) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.soft, in: Capsule())
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

/// Wenige Möglichkeiten untereinander für ein `bottomPanel`, die gewählte mit Haken.
struct ChoiceList<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, label: String)]
    let done: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button {
                    if !selected { UISelectionFeedbackGenerator().selectionChanged() }
                    withAnimation(.snappy) { selection = option.value }
                    done()
                } label: {
                    HStack {
                        Text(option.label).font(.app(16, selected ? .semibold : .regular))
                        Spacer(minLength: 12)
                        if selected { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)) }
                    }
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 20).frame(minHeight: 54)
                    .background(Theme.surface, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableCard())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

/// Farbe zur Auswahl, als Kreis gezeigt. Zwei Töne teilen ihn schräg.
struct Swatch<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    let light: Color
    let dark: Color
    var id: Value { value }
}

/// Zeile mit Farbkreis und Name rechts, sieht aus wie `MenuRow` und öffnet ein `bottomPanel` mit `SwatchGrid`.
struct SwatchRow<Value: Hashable>: View {
    let title: String
    let current: Swatch<Value>
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).foregroundStyle(Theme.text)
                Spacer(minLength: 12)
                SwatchDot(swatch: current, size: 20)
                Text(current.label).foregroundStyle(Theme.muted)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
            }
            .font(.app(16))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityValue(current.label)
    }
}

/// Alle Farben für ein `bottomPanel`. Bleibt nach der Wahl offen, damit man vergleichen kann.
struct SwatchGrid<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Swatch<Value>]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 20) { ForEach(options) { button($0) } }
    }

    private func button(_ swatch: Swatch<Value>) -> some View {
        let selected = swatch.value == selection
        return Button {
            guard !selected else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            selection = swatch.value
        } label: {
            VStack(spacing: 6) {
                SwatchDot(swatch: swatch, size: 50)
                    .padding(5)
                    .overlay { if selected { Circle().strokeBorder(Theme.primary, lineWidth: 2.5) } }
                Text(swatch.label).font(.app(14, selected ? .semibold : .regular, relativeTo: .footnote)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(selected ? Theme.text : Theme.muted)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableCard())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel(swatch.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct SwatchDot<Value: Hashable>: View {
    let swatch: Swatch<Value>
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(LinearGradient(stops: [.init(color: swatch.light, location: 0.5), .init(color: swatch.dark, location: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay { Circle().strokeBorder(Theme.border, lineWidth: 1) }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

extension BearColor {
    var swatch: Swatch<BearColor> { Swatch(value: self, label: label, light: Theme.fur(self), dark: Theme.fur(self)) }
}

extension AppTheme {
    var swatch: Swatch<AppTheme> {
        let sample = Theme.sample(self)
        return Swatch(value: self, label: label, light: sample.pastel, dark: sample.ink)
    }

    var label: String {
        switch self {
        case .blue: "Blau"
        case .violet: "Violett"
        case .red: "Rot"
        case .orange: "Orange"
        case .yellow: "Gelb"
        case .green: "Grün"
        case .beige: "Beige"
        case .gray: "Grau"
        }
    }
}

/// Zeile mit Titel links und Auswahl rechts, öffnet ein Menü.
struct MenuRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, label: String)]

    private var current: String { options.first { $0.value == selection }?.label ?? "" }

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(title).foregroundStyle(Theme.text)
                Spacer(minLength: 12)
                Text(current).foregroundStyle(Theme.muted)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
            }
            .font(.app(16)).multilineTextAlignment(.leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityValue(current)
    }
}

/// Minus und Plus. Gedrückt halten zählt weiter.
struct StepField<Label: View>: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    /// für VoiceOver, z. B. „30 min“
    let spoken: String
    @ViewBuilder let label: Label

    var body: some View {
        HStack(spacing: 12) {
            label.frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                button("minus", -step)
                Rectangle().fill(Theme.border).frame(width: 1, height: 18)
                button("plus", step)
            }
            .background(Theme.soft, in: Capsule())
            .accessibilityHidden(true) // VoiceOver stellt die Zeile durch Wischen
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: change(step)
            case .decrement: change(-step)
            @unknown default: break
            }
        }
    }

    private func change(_ delta: Int) { value = min(max(value + delta, range.lowerBound), range.upperBound) }

    private func button(_ icon: String, _ delta: Int) -> some View {
        Button { change(delta) } label: {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                .frame(width: 46, height: 36).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .buttonRepeatBehavior(.enabled)
        .disabled(delta < 0 ? value <= range.lowerBound : value >= range.upperBound)
        .opacity((delta < 0 ? value <= range.lowerBound : value >= range.upperBound) ? 0.4 : 1)
    }
}

/// Zeile mit Titel und Wert, klappt beim Antippen auf. Grundlage für Uhrzeit und Datum.
struct ExpandingRow<Content: View>: View {
    let title: String
    let value: String
    /// Schriftgröße und Rand des Werts
    let size: CGFloat
    let inset: CGFloat
    /// für VoiceOver
    let spoken: String
    let opens: String
    @Binding var open: Bool
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.snappy) { open.toggle() }
            } label: {
                HStack {
                    Text(title).font(.app(16, .medium)).foregroundStyle(Theme.text)
                    Spacer()
                    Text(value)
                        .font(.app(size, .bold)).monospacedDigit()
                        .foregroundStyle(open ? Theme.onPrimary : Theme.text)
                        .padding(.horizontal, 14).padding(.vertical, inset)
                        .background(open ? Theme.primary : Theme.soft, in: Capsule())
                }
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title), \(spoken)")
            .accessibilityHint("\(open ? "Schließt" : "Öffnet") \(opens)")

            if open { content.transition(.opacity) }
        }
    }
}

/// Zeile mit Datum, zeigt aufgeklappt einen Kalender.
struct DateField: View {
    let title: String
    @Binding var date: Date
    let range: PartialRangeThrough<Date>
    @State private var open = false

    private var text: String { date.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "de_DE"))) }

    var body: some View {
        ExpandingRow(title: title, value: text, size: 17, inset: 8, spoken: text, opens: "den Kalender", open: $open) {
            DatePicker(title, selection: $date, in: range, displayedComponents: .date).datePickerStyle(.graphical).labelsHidden()
        }
        .onChange(of: date) { withAnimation(.snappy) { open = false } }
    }
}

/// Seitlich blättern, immer eine ganze Seite weiter.
struct Pager<Item: Hashable, Page: View>: View {
    let items: [Item]
    @Binding var current: Item?
    var axes: Axis.Set = .horizontal
    @ViewBuilder let page: (Item) -> Page

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(items, id: \.self) { page($0).containerRelativeFrame(axes) }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $current)
        .scrollIndicators(.hidden)
    }
}

/// Zahnrad oben rechts, öffnet die Einstellungen. Beim Ziehen dreht und füllt es sich.
struct SettingsButton: View {
    @Environment(TabBarState.self) private var bar
    var progress: PullProgress?

    var body: some View {
        let done = progress?.value ?? 0
        Button { bar.openSettings() } label: {
            icon("gearshape", turned: done)
                .overlay {
                    icon("gearshape.fill", turned: done).foregroundStyle(Theme.highlight)
                        .mask(alignment: .bottom) { Rectangle().scaleEffect(y: done, anchor: .bottom) }
                }
                .scaleEffect(1 + 0.25 * done)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Einstellungen")
    }

    private func icon(_ name: String, turned: Double) -> some View {
        Image(systemName: name).font(.system(size: 22, weight: .medium)).frame(width: 28, height: 28).rotationEffect(.degrees(180 * turned))
    }
}

/// Rote Zeile unter einem Formular.
struct ErrorText: View {
    let text: String

    var body: some View {
        Text(text).font(.app(15, .medium)).foregroundStyle(Theme.danger).frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension Binding {
    /// Wahr, solange etwas gesetzt ist. Beim Schließen wird es geleert.
    func isSet<T>() -> Binding<Bool> where Value == T? {
        Binding<Bool>(get: { wrappedValue != nil }, set: { if !$0 { wrappedValue = nil } })
    }
}

extension View {
    /// Zeilen einer `Form`: um alle Abschnitte legen, nicht um die `Form` selbst.
    func themedRows() -> some View {
        listRowBackground(Theme.surface).listRowSeparatorTint(Theme.border)
    }

    /// Rückfrage vor dem Löschen, solange `item` gesetzt ist.
    func deleteAlert<T>(_ title: String, item: Binding<T?>, message: @escaping (T) -> String? = { _ in nil }, delete: @escaping (T) -> Void) -> some View {
        alert(title, isPresented: item.isSet(), presenting: item.wrappedValue) { value in
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) { withAnimation { delete(value) } }
        } message: { value in
            if let text = message(value) { Text(text) }
        }
    }
}
