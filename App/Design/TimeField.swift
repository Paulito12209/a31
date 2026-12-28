import A31Core
import SwiftUI

/// Zeile mit Uhrzeit. Antippen klappt zwei Räder auf, die sich beim Drehen nicht mit dem Scrollen beißen.
struct TimeField: View {
    let title: String
    @Binding var time: String
    var step = 5
    @State private var open = false

    private var hour: Int { Int(time.prefix(2)) ?? 0 }
    private var minute: Int { Int(time.suffix(2)) ?? 0 }

    /// Auch krumme Minuten (z. B. 13:07 aus der Zeiterfassung) bleiben wählbar.
    private var minutes: [Int] { Array(Set(stride(from: 0, to: 60, by: step)).union([minute])).sorted() }

    private func text(_ h: Int, _ m: Int) -> String { "\(Dates.pad(h)):\(Dates.pad(m))" }

    var body: some View {
        ExpandingRow(title: title, value: time, size: 20, inset: 7, spoken: "\(time) Uhr", opens: "die Auswahl", open: $open) {
            HStack(spacing: 0) {
                Picker("Stunde", selection: Binding(get: { hour }, set: { time = text($0, minute) })) {
                    ForEach(0..<24, id: \.self) { Text(Dates.pad($0)).tag($0) }
                }
                Text(":").font(.app(20, .bold)).foregroundStyle(Theme.muted)
                Picker("Minute", selection: Binding(get: { minute }, set: { time = text(hour, $0) })) {
                    ForEach(minutes, id: \.self) { Text(Dates.pad($0)).tag($0) }
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 150)
            .clipped()
        }
    }
}
