import Foundation

/// Writes the budget as a real Excel workbook (.xlsx, which Numbers and Excel both open) or as CSV.
/// Built by hand from the Office Open XML parts, so it needs no library and nothing leaves the device.
enum SpreadsheetExport {
    enum Range: String, CaseIterable, Identifiable {
        case thisMonth = "This month", lastMonth = "Last month", thisYear = "This year", everything = "Everything"
        var id: String { rawValue }

        func interval(now: Date = .now, calendar cal: Calendar = .current) -> DateInterval? {
            switch self {
            case .thisMonth: return cal.dateInterval(of: .month, for: now)
            case .lastMonth: return cal.date(byAdding: .month, value: -1, to: now).flatMap { cal.dateInterval(of: .month, for: $0) }
            case .thisYear: return cal.dateInterval(of: .year, for: now)
            case .everything: return nil
            }
        }
    }

    enum Format: String, CaseIterable, Identifiable {
        case xlsx = "Excel / Numbers (.xlsx)", csv = "CSV"
        var id: String { rawValue }
        var fileExtension: String { self == .xlsx ? "xlsx" : "csv" }
    }

    struct Snapshot {
        var expenses: [Expense]
        var categories: [BudgetCategory]
        var goals: [SavingsGoal]
        var monthlyBudget: Int
        var incomes: [Income] = []
    }

    /// Writes the file to a temporary folder and returns its URL.
    static func write(_ snapshot: Snapshot, range: Range, format: Format, now: Date = .now) throws -> URL {
        let interval = range.interval(now: now)
        let expenses = snapshot.expenses
            .filter { interval?.contains($0.date) ?? true }
            .sorted { $0.date < $1.date }
        // "2026-12", "2026" or "all": built by hand, since a formatted date can hold a "/" in some
        // regions, and a "/" in a file name makes a folder that doesn't exist.
        let stamp: String = {
            let start = Calendar.current.dateComponents([.year, .month], from: interval?.start ?? now)
            let year = start.year ?? 0, month = start.month ?? 1
            switch range {
            case .thisMonth, .lastMonth: return String(format: "%04d-%02d", year, month)
            case .thisYear: return String(format: "%04d", year)
            case .everything: return "all"
            }
        }()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("Budget spending \(stamp).\(format.fileExtension)")
        switch format {
        case .csv:
            try csv(expenses).data(using: .utf8)!.write(to: url)
        case .xlsx:
            let incomes = snapshot.incomes
                .filter { interval?.contains($0.date) ?? true }
                .sorted { $0.date < $1.date }
            try workbook(snapshot, expenses: expenses, incomes: incomes, now: now).write(to: url)
        }
        return url
    }

    // MARK: CSV

    static func csv(_ expenses: [Expense]) -> String {
        var lines = ["Date,What,Envelope,Amount,From"]
        let day = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        for e in expenses {
            let fields = [
                e.date.formatted(day),
                e.note,
                e.category.map { $0.name } ?? "",
                String(format: "%.2f", Double(e.amount) / 100),
                from(e),
            ]
            lines.append(fields.map(csvField).joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    private static func csvField(_ s: String) -> String {
        s.contains(where: { ",\"\n\r".contains($0) }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
    }

    private static func from(_ e: Expense) -> String {
        if !e.source.isEmpty { return e.source }
        return e.scanned ? "Scanned receipt" : "Typed in"
    }

    // MARK: XLSX

    enum Cell {
        case text(String)
        case number(Double, style: Int)
        case formula(String, cached: Double, style: Int)
        case empty
    }

    /// Style ids in styles.xml.
    enum Style {
        static let plain = 0, header = 1, money = 2, date = 3, percent = 4, totalLabel = 5, totalMoney = 6, month = 7
    }

    struct Sheet {
        var name: String
        var widths: [Double]
        var rows: [[Cell]]
        var autoFilter = true
    }

    static func workbook(_ s: Snapshot, expenses: [Expense], incomes: [Income] = [], now: Date) throws -> Data {
        let cal = Calendar.current
        let money = { (cents: Int) -> Cell in .number(Double(cents) / 100, style: Style.money) }

        // Spending
        var spending: [[Cell]] = [["Date", "What", "Envelope", "Amount", "From"].map { .text($0) }]
        for e in expenses {
            spending.append([
                .number(excelDate(e.date), style: Style.date),
                .text(e.note.isEmpty ? "Spend" : e.note),
                .text(e.category.map { "\($0.emoji) \($0.name)" } ?? "No envelope"),
                money(e.amount),
                .text(from(e)),
            ])
        }
        let total = expenses.reduce(0) { $0 + $1.amount }
        if !expenses.isEmpty {
            spending.append([.empty, .empty, .text("Total"),
                             .formula("SUM(D2:D\(expenses.count + 1))", cached: Double(total) / 100, style: Style.totalMoney), .empty])
        }

        // Envelopes, for the months the export covers
        var envelopes: [[Cell]] = [["Envelope", "Monthly limit", "Spent", "Spends"].map { .text($0) }]
        for c in s.categories {
            let mine = expenses.filter { $0.category == c }
            envelopes.append([.text("\(c.emoji) \(c.name)"),
                              c.monthlyLimit > 0 ? money(c.monthlyLimit) : .text("No limit"),
                              money(mine.reduce(0) { $0 + $1.amount }),
                              .number(Double(mine.count), style: Style.plain)])
        }
        let loose = expenses.filter { $0.category == nil }
        if !loose.isEmpty {
            envelopes.append([.text("No envelope"), .text(""), money(loose.reduce(0) { $0 + $1.amount }),
                              .number(Double(loose.count), style: Style.plain)])
        }

        // Income
        var income: [[Cell]] = [["Date", "What", "Pay", "Amount"].map { .text($0) }]
        for i in incomes {
            income.append([
                .number(excelDate(i.date), style: Style.date),
                .text(i.note.isEmpty ? (i.source?.name ?? "Money in") : i.note),
                .text(i.source.map { "\($0.emoji) \($0.name)" } ?? "Other"),
                money(i.amount),
            ])
        }
        let incomeTotal = incomes.reduce(0) { $0 + $1.amount }
        if !incomes.isEmpty {
            income.append([.empty, .empty, .text("Total"),
                           .formula("SUM(D2:D\(incomes.count + 1))", cached: Double(incomeTotal) / 100, style: Style.totalMoney)])
        }

        // Months: money in, spent, the budget, and what was left of each
        var months: [[Cell]] = [["Month", "Money in", "Spent", "Budget", "Under budget", "Kept"].map { .text($0) }]
        let monthOf = { (date: Date) -> Date in cal.dateInterval(of: .month, for: date)?.start ?? date }
        let spentByMonth = Dictionary(grouping: expenses) { monthOf($0.date) }
        let inByMonth = Dictionary(grouping: incomes) { monthOf($0.date) }
        for start in Set(spentByMonth.keys).union(inByMonth.keys).sorted() {
            let spent = (spentByMonth[start] ?? []).reduce(0) { $0 + $1.amount }
            let came = (inByMonth[start] ?? []).reduce(0) { $0 + $1.amount }
            let row = months.count + 1
            months.append([.number(excelDate(start), style: Style.month), money(came), money(spent), money(s.monthlyBudget),
                           .formula("D\(row)-C\(row)", cached: Double(s.monthlyBudget - spent) / 100, style: Style.money),
                           .formula("B\(row)-C\(row)", cached: Double(came - spent) / 100, style: Style.money)])
        }

        // Jars
        var jars: [[Cell]] = [["Jar", "Target", "Saved", "Progress"].map { .text($0) }]
        for g in s.goals {
            jars.append([.text("\(g.emoji) \(g.name)"), money(g.target), money(g.saved),
                         .number(g.target > 0 ? Double(g.saved) / Double(g.target) : 0, style: Style.percent)])
        }

        let sheets = [
            Sheet(name: "Spending", widths: [12, 34, 22, 12, 16], rows: spending),
            Sheet(name: "Envelopes", widths: [26, 14, 14, 10], rows: envelopes),
            Sheet(name: "Income", widths: [12, 34, 22, 12], rows: income),
            Sheet(name: "Months", widths: [12, 14, 14, 14, 14, 14], rows: months),
            Sheet(name: "Jars", widths: [26, 14, 14, 12], rows: jars),
        ]
        return xlsx(sheets)
    }

    /// Days since 1899-12-30, the way spreadsheets count dates (local calendar day, no time).
    static func excelDate(_ date: Date, calendar cal: Calendar = .current) -> Double {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let day = utc.date(from: c) ?? date
        let epoch = utc.date(from: DateComponents(year: 1899, month: 12, day: 30))!
        return (day.timeIntervalSince(epoch) / 86_400).rounded()
    }

    static func xlsx(_ sheets: [Sheet]) -> Data {
        var zip = ZipWriter()
        let overrides = sheets.indices.map {
            "<Override PartName=\"/xl/worksheets/sheet\($0 + 1).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }.joined()
        zip.add("[Content_Types].xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>\
        <Default Extension="xml" ContentType="application/xml"/>\
        <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>\
        <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>\
        <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>\
        <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>\
        \(overrides)</Types>
        """)
        zip.add("_rels/.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>\
        <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>\
        <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>\
        </Relationships>
        """)
        let created = Date.ISO8601FormatStyle().format(.now)
        zip.add("docProps/core.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" \
        xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" \
        xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"><dc:title>Budget spending</dc:title>\
        <dc:creator>Budget</dc:creator><dcterms:created xsi:type="dcterms:W3CDTF">\(created)</dcterms:created>\
        </cp:coreProperties>
        """)
        zip.add("docProps/app.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"><Application>Budget</Application></Properties>
        """)
        let sheetEntries = sheets.enumerated().map { i, sheet in
            "<sheet name=\"\(escape(sheet.name))\" sheetId=\"\(i + 1)\" r:id=\"rId\(i + 1)\"/>"
        }.joined()
        zip.add("xl/workbook.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" \
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">\
        <sheets>\(sheetEntries)</sheets><calcPr calcId="191029" fullCalcOnLoad="1"/></workbook>
        """)
        let rels = sheets.indices.map {
            "<Relationship Id=\"rId\($0 + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\($0 + 1).xml\"/>"
        }.joined() + "<Relationship Id=\"rId\(sheets.count + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
        zip.add("xl/_rels/workbook.xml.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\(rels)</Relationships>
        """)
        let symbol = escape(Money.symbol)
        zip.add("xl/styles.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">\
        <numFmts count="3"><numFmt numFmtId="164" formatCode="&quot;\(symbol)&quot;#,##0.00"/>\
        <numFmt numFmtId="165" formatCode="yyyy\\-mm\\-dd"/><numFmt numFmtId="166" formatCode="mmm yyyy"/></numFmts>\
        <fonts count="2"><font><sz val="12"/><name val="Helvetica"/></font><font><b/><sz val="12"/><name val="Helvetica"/></font></fonts>\
        <fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>\
        <fill><patternFill patternType="solid"><fgColor rgb="FFFFD6E2"/><bgColor indexed="64"/></patternFill></fill></fills>\
        <borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>\
        <border><left/><right/><top style="thin"><color rgb="FF3D334D"/></top><bottom/><diagonal/></border></borders>\
        <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>\
        <cellXfs count="8">\
        <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>\
        <xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>\
        <xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>\
        <xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>\
        <xf numFmtId="9" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>\
        <xf numFmtId="0" fontId="1" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1"/>\
        <xf numFmtId="164" fontId="1" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1"/>\
        <xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>\
        </cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>
        """)
        for (i, sheet) in sheets.enumerated() {
            zip.add("xl/worksheets/sheet\(i + 1).xml", worksheet(sheet))
        }
        return zip.finish()
    }

    static func worksheet(_ sheet: Sheet) -> String {
        var xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" \
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">\
        <sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>\
        <sheetFormatPr defaultRowHeight="16"/><cols>
        """
        for (i, w) in sheet.widths.enumerated() {
            xml += "<col min=\"\(i + 1)\" max=\"\(i + 1)\" width=\"\(w)\" customWidth=\"1\"/>"
        }
        xml += "</cols><sheetData>"
        let width = sheet.rows.map(\.count).max() ?? 0
        for (r, row) in sheet.rows.enumerated() {
            xml += "<row r=\"\(r + 1)\">"
            for (c, cell) in row.enumerated() {
                let ref = column(c) + String(r + 1)
                let headerStyle = r == 0 ? " s=\"\(Style.header)\"" : ""
                switch cell {
                case .text(let t):
                    let style = r == 0 ? headerStyle : (t == "Total" ? " s=\"\(Style.totalLabel)\"" : "")
                    xml += "<c r=\"\(ref)\" t=\"inlineStr\"\(style)><is><t xml:space=\"preserve\">\(escape(t))</t></is></c>"
                case .number(let v, let style):
                    xml += "<c r=\"\(ref)\" s=\"\(style)\"><v>\(format(v))</v></c>"
                case .formula(let f, let cached, let style):
                    xml += "<c r=\"\(ref)\" s=\"\(style)\"><f>\(escape(f))</f><v>\(format(cached))</v></c>"
                case .empty:
                    if r == 0 { xml += "<c r=\"\(ref)\"\(headerStyle)/>" }
                }
            }
            xml += "</row>"
        }
        xml += "</sheetData>"
        if sheet.autoFilter, sheet.rows.count > 1, width > 0 {
            let lastDataRow = sheet.rows.last.map { row in row.contains { if case .formula = $0 { return true }; return false } } == true
                ? sheet.rows.count - 1 : sheet.rows.count
            xml += "<autoFilter ref=\"A1:\(column(width - 1))\(lastDataRow)\"/>"
        }
        xml += "<pageMargins left=\"0.5\" right=\"0.5\" top=\"0.75\" bottom=\"0.75\" header=\"0.3\" footer=\"0.3\"/></worksheet>"
        return xml
    }

    static func column(_ index: Int) -> String {
        var n = index + 1, s = ""
        while n > 0 { let m = (n - 1) % 26; s = String(UnicodeScalar(65 + m)!) + s; n = (n - 1) / 26 }
        return s
    }

    private static func format(_ v: Double) -> String {
        v == v.rounded() && abs(v) < 1e15 ? String(Int(v)) : String(format: "%.10g", v)
    }

    static func escape(_ s: String) -> String {
        var out = ""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "\t", "\n", "\r": out.unicodeScalars.append(scalar)
            default:
                // XML 1.0 forbids most control characters.
                if scalar.value < 0x20 || (0xFFFE...0xFFFF).contains(scalar.value) { continue }
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }
}

/// A minimal ZIP writer (stored entries, no compression), which is all an .xlsx needs.
struct ZipWriter {
    private var data = Data()
    private var central = Data()
    private var count: UInt16 = 0

    mutating func add(_ name: String, _ text: String) { add(name, Data(text.utf8)) }

    mutating func add(_ name: String, _ content: Data) {
        let nameData = Data(name.utf8)
        let crc = CRC32.checksum(content)
        let offset = UInt32(data.count)
        let (time, date) = ZipWriter.dosTime(Date())
        var local = Data()
        local.le32(0x04034b50); local.le16(20); local.le16(0x0800); local.le16(0)
        local.le16(time); local.le16(date); local.le32(crc)
        local.le32(UInt32(content.count)); local.le32(UInt32(content.count))
        local.le16(UInt16(nameData.count)); local.le16(0)
        data += local + nameData + content

        var entry = Data()
        entry.le32(0x02014b50); entry.le16(20); entry.le16(20); entry.le16(0x0800); entry.le16(0)
        entry.le16(time); entry.le16(date); entry.le32(crc)
        entry.le32(UInt32(content.count)); entry.le32(UInt32(content.count))
        entry.le16(UInt16(nameData.count)); entry.le16(0); entry.le16(0); entry.le16(0); entry.le16(0)
        entry.le32(0); entry.le32(offset)
        central += entry + nameData
        count += 1
    }

    mutating func finish() -> Data {
        let start = UInt32(data.count)
        var end = Data()
        end.le32(0x06054b50); end.le16(0); end.le16(0); end.le16(count); end.le16(count)
        end.le32(UInt32(central.count)); end.le32(start); end.le16(0)
        return data + central + end
    }

    static func dosTime(_ date: Date) -> (UInt16, UInt16) {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let time = UInt16((c.hour ?? 0) << 11 | (c.minute ?? 0) << 5 | (c.second ?? 0) / 2)
        let day = UInt16(max(0, (c.year ?? 1980) - 1980) << 9 | (c.month ?? 1) << 5 | (c.day ?? 1))
        return (time, day)
    }
}

enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data { crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFFFFFF
    }
}

private extension Data {
    mutating func le16(_ v: UInt16) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
    mutating func le32(_ v: UInt32) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
}
