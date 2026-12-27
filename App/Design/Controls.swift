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

/// Zeile mit Datum, klappt wie `TimeField` auf und zeigt dann einen Kalender.
struct DateField: View {
    let title: String
    @Binding var date: Date
    let range: PartialRangeThrough<Date>
    @State private var open = false

    private var text: String { date.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "de_DE"))) }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.snappy) { open.toggle() }
            } label: {
                HStack {
                    Text(title).font(.app(16, .medium)).foregroundStyle(Theme.text)
                    Spacer()
                    Text(text)
                        .font(.app(17, .bold)).monospacedDigit()
                        .foregroundStyle(open ? Theme.onPrimary : Theme.text)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(open ? Theme.primary : Theme.soft, in: Capsule())
                }
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title), \(text)")
            .accessibilityHint(open ? "Schließt den Kalender" : "Öffnet den Kalender")

            if open {
                DatePicker(title, selection: $date, in: range, displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden()
                    .transition(.opacity)
            }
        }
        .onChange(of: date) { withAnimation(.snappy) { open = false } }
    }
}

extension View {
    /// Zeilen einer `Form`: um alle Abschnitte legen, nicht um die `Form` selbst.
    func themedRows() -> some View {
        listRowBackground(Theme.surface).listRowSeparatorTint(Theme.border)
    }
}
