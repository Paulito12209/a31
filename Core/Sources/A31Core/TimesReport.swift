import Foundation

/// Bericht „Meine Zeiten“ als HTML für das PDF: nur die eigenen Zeiten, je Monat eine Tabelle.
public struct TimesReport: Equatable {
    public struct Row: Equatable {
        public var date: String
        public var start: String
        /// leer bei laufender Schicht
        public var end: String
        public var breaks: TimeInterval
        /// `nil` bei laufender Schicht (zählt nicht zur Summe)
        public var work: TimeInterval?
        public var manual: Bool
    }

    public struct Month: Equatable {
        public var title: String
        public var rows: [Row] = []
        public var work: TimeInterval = 0
        public var breaks: TimeInterval = 0
    }

    public private(set) var months: [Month] = []
    public private(set) var work: TimeInterval = 0
    public private(set) var shifts = 0
    public private(set) var range = ""

    public init(events: [TimeEvent], now: Date) {
        let sessions = TrackingState(events: events).sessions
        shifts = sessions.count
        for s in sessions {
            let p = Dates.parts(s.start)
            let title = "\(Dates.monthLong[p.month - 1]) \(p.year)"
            if months.last?.title != title { months.append(Month(title: title)) }
            let i = months.count - 1
            let pause = s.breakDuration(now)
            let worked = s.end == nil ? nil : s.workDuration(now)
            months[i].rows.append(Row(
                date: Dates.shortDay(Dates.dayKey(s.start)), start: Dates.time(s.start), end: s.end.map(Dates.time) ?? "",
                breaks: pause, work: worked, manual: s.hasManualEvents
            ))
            if let worked {
                months[i].work += worked
                months[i].breaks += pause
                work += worked
            }
        }
        if let a = sessions.first, let b = sessions.last { range = "\(Dates.longDate(a.start)) – \(Dates.longDate(b.start))" }
    }

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func html(_ r: Row) -> String {
        let mark = r.manual ? "<span class=\"mark\">*</span>" : ""
        let end = r.end.isEmpty ? "<span class=\"soft\">läuft</span>" : r.end
        let pause = r.breaks > 0 ? Dates.hm(r.breaks) : "–"
        let work = r.work.map { Dates.hm($0) } ?? "–"
        return "<tr><td>\(esc(r.date))\(mark)</td><td>\(r.start)</td><td>\(end)</td><td class=\"n\">\(pause)</td><td class=\"n\">\(work)</td></tr>"
    }

    private static func html(_ m: Month) -> String {
        """
        <section>
        <h2>\(esc(m.title))</h2>
        <table>
        <colgroup><col class="d"><col class="t"><col class="t"><col class="p"><col class="w"></colgroup>
        <thead><tr><th>Datum</th><th>Beginn</th><th>Ende</th><th class="n">Pause</th><th class="n">Arbeitszeit</th></tr></thead>
        <tbody>
        \(m.rows.map(html).joined(separator: "\n"))
        </tbody>
        <tfoot><tr><td colspan="3">Summe \(esc(m.title))</td><td class="n">\(Dates.hm(m.breaks))</td><td class="n">\(Dates.hm(m.work)) h</td></tr></tfoot>
        </table>
        </section>
        """
    }

    public func html(appName: String, exportedAt: Date) -> String {
        let manual = months.contains { $0.rows.contains(where: \.manual) } ? "* nachgetragen oder korrigiert. " : ""
        let body = months.isEmpty ? "<p class=\"empty\">Noch keine Zeiten auf diesem iPhone.</p>" : months.map(Self.html).joined(separator: "\n")
        return """
        <!DOCTYPE html>
        <html lang="de">
        <head><meta charset="utf-8"><title>Meine Zeiten</title><style>\(Self.css)</style></head>
        <body>
        <header>
        <div><h1>Meine Zeiten</h1><div class="sub">\(range.isEmpty ? "Noch keine Schichten erfasst" : Self.esc(range))</div></div>
        <div class="total"><b>\(Dates.hm(work)) h</b><span>\(shifts == 1 ? "1 Schicht" : "\(shifts) Schichten")</span></div>
        </header>
        \(body)
        <footer>\(manual)Arbeitszeit = Ende − Beginn − Pausen, in Stunden:Minuten. Zeiten in deutscher Zeit.<br>
        Private Aufzeichnung aus \(Self.esc(appName)), keine offizielle Arbeitszeiterfassung. Erstellt am \(Dates.longDate(exportedAt)), \(Dates.time(exportedAt)) Uhr.</footer>
        </body></html>
        """
    }

    private static let css = """
      * { box-sizing: border-box; }
      body { font-family: -apple-system, 'Helvetica Neue', Helvetica, Arial, sans-serif; color: #121b5c; font-size: 10.5pt; line-height: 1.4; margin: 0; }
      header { display: flex; justify-content: space-between; align-items: flex-end; border-bottom: 1.5pt solid #121b5c; padding-bottom: 10pt; margin-bottom: 14pt; }
      h1 { font-size: 22pt; margin: 0; letter-spacing: -0.3pt; }
      .sub { color: #5b628f; margin-top: 2pt; }
      .total { text-align: right; }
      .total b { display: block; font-size: 18pt; font-variant-numeric: tabular-nums; }
      .total span { color: #5b628f; font-size: 9pt; }
      section { margin-bottom: 16pt; page-break-inside: avoid; }
      h2 { font-size: 12pt; margin: 0 0 6pt; }
      table { width: 100%; border-collapse: collapse; table-layout: fixed; font-variant-numeric: tabular-nums; }
      col.d { width: 26%; } col.t { width: 15%; } col.p { width: 18%; } col.w { width: 26%; }
      th { text-align: left; font-weight: 600; font-size: 9pt; color: #5b628f; padding: 0 8pt 5pt 0; border-bottom: 0.75pt solid #c9cce0; white-space: nowrap; }
      td { padding: 4pt 8pt 4pt 0; border-bottom: 0.5pt solid #e6e8f2; white-space: nowrap; }
      tr { page-break-inside: avoid; }
      .n { text-align: right; padding-left: 12pt; }
      .n + .n { padding-right: 0; }
      td.n:not(:last-child), th.n:not(:last-child) { padding-right: 18pt; }
      tfoot td { font-weight: 700; border-bottom: none; border-top: 0.75pt solid #121b5c; padding-top: 5pt; }
      .mark { color: #5b628f; margin-left: 2pt; }
      .soft { color: #5b628f; }
      .empty { color: #5b628f; padding: 24pt 0; text-align: center; }
      footer { margin-top: 18pt; color: #5b628f; font-size: 8.5pt; }
    """
}
