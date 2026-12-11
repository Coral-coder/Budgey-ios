import Foundation
import UIKit
import PDFKit
import UniformTypeIdentifiers

/// One receipt read from a file (a PDF, a saved email, a screenshot or photo, or text), or one row of
/// a spreadsheet of spending. Everything is read on the device.
struct ImportedReceipt: Identifiable {
    enum Kind: String { case pdf = "PDF", email = "Email", image = "Screenshot", text = "Text", spreadsheet = "Spreadsheet" }

    let id = UUID()
    var fileName: String
    var kind: Kind
    var receipt: ScannedReceipt
    var preview: UIImage?
}

enum ReceiptImporter {
    static let emailType = UTType("com.apple.mail.email") ?? UTType(filenameExtension: "eml") ?? .data
    static let emlxType = UTType(filenameExtension: "emlx") ?? .data

    /// What the import picker and drops accept.
    static let contentTypes: [UTType] = [.pdf, .image, emailType, emlxType, .plainText, .html, .commaSeparatedText]

    enum ImportError: LocalizedError {
        case unreadable(String)
        var errorDescription: String? {
            switch self { case .unreadable(let why): return why }
        }
    }

    /// Reads a file the user picked, dropped or opened with Budget. A spreadsheet can hold many spends.
    static func read(url: URL) async throws -> [ImportedReceipt] {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let type = UTType(filenameExtension: url.pathExtension.lowercased()) ?? .data
        return try await read(data: data, type: type, name: url.lastPathComponent)
    }

    static func read(data: Data, type: UTType, name: String) async throws -> [ImportedReceipt] {
        if type.conforms(to: .commaSeparatedText) || type.conforms(to: .tabSeparatedText) {
            let rows = SpreadsheetImport.rows(fromCSV: String(decoding: data, as: UTF8.self))
            guard !rows.isEmpty else { throw ImportError.unreadable("No spends found in \(name)") }
            return rows.map { ImportedReceipt(fileName: name, kind: .spreadsheet, receipt: $0, preview: nil) }
        }
        if type.conforms(to: .pdf) {
            return [try await readPDF(data, name: name)]
        }
        if type.conforms(to: emailType) || type.conforms(to: emlxType) || name.lowercased().hasSuffix(".eml")
            || name.lowercased().hasSuffix(".emlx") {
            return [try await readEmail(data, name: name)]
        }
        if type.conforms(to: .image), let image = UIImage(data: data) {
            return [try await readImage(image, name: name)]
        }
        if type.conforms(to: .html) {
            return [try readText(EmailParser.plainText(fromHTML: String(decoding: data, as: UTF8.self)), name: name)]
        }
        if type.conforms(to: .text) {
            let text = String(decoding: data, as: UTF8.self)
            // A saved email often comes as plain text with its headers on top.
            if EmailParser.looksLikeEmail(text) { return [try await readEmail(data, name: name)] }
            return [try readText(text, name: name)]
        }
        if let image = UIImage(data: data) { return [try await readImage(image, name: name)] }
        throw ImportError.unreadable("Budget can't read \(name). Try a PDF, an email, a screenshot or a photo.")
    }

    static func readImage(_ original: UIImage, name: String) async throws -> ImportedReceipt {
        let image = original.preparedForReading()
        guard let cg = image.cgImage else { throw ImportError.unreadable("Couldn't open the picture \(name)") }
        let receipt = try await ReceiptReader.read(cg)
        guard receipt.total != nil || receipt.merchant != nil else {
            throw ImportError.unreadable("No receipt text found in \(name)")
        }
        return ImportedReceipt(fileName: name, kind: .image, receipt: receipt, preview: image)
    }

    static func readText(_ text: String, name: String, kind: ImportedReceipt.Kind = .text) throws -> ImportedReceipt {
        let rows = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let receipt = ReceiptReader.parse(rows: rows)
        guard receipt.total != nil else { throw ImportError.unreadable("No total found in \(name)") }
        return ImportedReceipt(fileName: name, kind: kind, receipt: receipt, preview: nil)
    }

    /// A PDF is drawn page by page and read like a photo, because text recognition keeps each
    /// line's words together where a PDF's own text often lists the prices apart from their labels.
    /// The PDF's own text is the fallback (a long invoice, say, whose total is past page three).
    static func readPDF(_ data: Data, name: String) async throws -> ImportedReceipt {
        guard let document = PDFDocument(data: data), document.pageCount > 0 else {
            throw ImportError.unreadable("Couldn't open the PDF \(name)")
        }
        let pages = (0..<min(document.pageCount, 6)).compactMap { document.page(at: $0) }
        let preview = pages.first.map { $0.thumbnail(of: CGSize(width: 240, height: 320), for: .mediaBox) }
        var rows: [String] = []
        for page in pages.prefix(3) {
            let box = page.bounds(for: .mediaBox)
            let scale = min(4, 2400 / max(box.width, box.height, 1))
            let image = page.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .mediaBox)
            if let cg = image.cgImage, let read = try? await ReceiptReader.read(cg) { rows += read.rows }
        }
        var receipt = ReceiptReader.parse(rows: rows)
        if receipt.total == nil {
            let text = pages.compactMap(\.string).joined(separator: "\n")
            if let item = try? readText(text, name: name, kind: .pdf) {
                receipt.total = item.receipt.total
                receipt.date = receipt.date ?? item.receipt.date
                receipt.merchant = receipt.merchant ?? item.receipt.merchant
                rows = item.receipt.rows
            }
        }
        guard receipt.total != nil || receipt.merchant != nil else {
            throw ImportError.unreadable("No receipt text found in \(name)")
        }
        receipt.rows = rows
        return ImportedReceipt(fileName: name, kind: .pdf, receipt: receipt, preview: preview)
    }

    /// A saved email (.eml from Mail or Gmail, or Apple Mail's .emlx). Reads the text part (or the
    /// HTML part as text); the sender's name stands in for the shop and the email's date for the day
    /// when the body doesn't say. A PDF or picture attached to the email is read when the body has
    /// no total.
    static func readEmail(_ data: Data, name: String) async throws -> ImportedReceipt {
        let mail = EmailParser.parse(data)
        var rows = mail.bodyText.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var receipt = ReceiptReader.parse(rows: rows)
        var preview: UIImage?
        if receipt.total == nil {
            for attachment in mail.attachments {
                if let read = try? await self.read(data: attachment.data, type: attachment.type, name: attachment.name).first {
                    receipt = read.receipt
                    preview = read.preview
                    rows = read.receipt.rows
                    break
                }
            }
        }
        // In an email the sender's name is the shop far more often than the body's first lines are.
        if let sender = mail.senderName { receipt.merchant = sender }
        if receipt.date == nil, let date = mail.date, date <= .now { receipt.date = date }
        guard receipt.total != nil else {
            throw ImportError.unreadable("No total found in the email \(mail.subject ?? name)")
        }
        receipt.rows = rows
        return ImportedReceipt(fileName: mail.subject ?? name, kind: .email, receipt: receipt, preview: preview)
    }
}

// MARK: - Email

struct ParsedEmail {
    var subject: String?
    var senderName: String?
    var date: Date?
    var bodyText = ""
    var attachments: [(name: String, type: UTType, data: Data)] = []
}

enum EmailParser {
    static func looksLikeEmail(_ text: String) -> Bool {
        let head = text.prefix(2000).lowercased()
        return head.contains("\nfrom:") || head.hasPrefix("from:") || head.contains("\nsubject:") || head.contains("mime-version:")
    }

    static func parse(_ raw: Data) -> ParsedEmail {
        var data = raw
        // .emlx: a byte count on the first line, then the message, then Apple's plist.
        if let newline = data.firstIndex(of: 0x0A),
           let count = Int(String(decoding: data[data.startIndex..<newline], as: UTF8.self).trimmingCharacters(in: .whitespaces)),
           data.distance(from: newline, to: data.endIndex) > count {
            let start = data.index(after: newline)
            data = data.subdata(in: start..<data.index(start, offsetBy: count))
        }
        let part = Part(data: data)
        var mail = ParsedEmail()
        mail.subject = part.header("subject").map(decodeWords)
        mail.senderName = part.header("from").flatMap(senderName)
        mail.date = part.header("date").flatMap(parseDate)
        var plain: [String] = [], html: [String] = []
        collect(part, plain: &plain, html: &html, attachments: &mail.attachments)
        mail.bodyText = !plain.joined().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? plain.joined(separator: "\n") : html.map(plainText(fromHTML:)).joined(separator: "\n")
        return mail
    }

    private static func collect(_ part: Part, plain: inout [String], html: inout [String],
                                attachments: inout [(name: String, type: UTType, data: Data)]) {
        let type = part.contentType
        if type.hasPrefix("multipart/"), let boundary = part.parameter("boundary", in: "content-type") {
            for child in part.children(boundary: boundary) {
                collect(child, plain: &plain, html: &html, attachments: &attachments)
            }
            return
        }
        if type == "message/rfc822" {
            collect(Part(data: part.decodedBody), plain: &plain, html: &html, attachments: &attachments)
            return
        }
        let disposition = part.header("content-disposition")?.lowercased() ?? ""
        let fileName = part.parameter("filename", in: "content-disposition") ?? part.parameter("name", in: "content-type")
        if disposition.hasPrefix("attachment") || (fileName != nil && !type.hasPrefix("text/")) {
            let ext = fileName.map { ($0 as NSString).pathExtension } ?? ""
            let utType = UTType(mimeType: type) ?? UTType(filenameExtension: ext) ?? .data
            if utType.conforms(to: .pdf) || utType.conforms(to: .image) {
                attachments.append((fileName ?? "attachment", utType, part.decodedBody))
            }
            return
        }
        if type == "text/plain" || type.isEmpty { plain.append(part.decodedText) }
        else if type == "text/html" { html.append(part.decodedText) }
    }

    /// "Uber Receipts <noreply@uber.com>" → "Uber"; "orders@shop.example.com" → "Shop".
    static func senderName(_ from: String) -> String? {
        let decoded = decodeWords(from)
        var name = decoded
        if let lt = decoded.firstIndex(of: "<") { name = String(decoded[..<lt]) }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        let noise = ["receipts", "receipt", "orders", "order", "no-reply", "noreply", "do not reply", "notifications",
                     "billing", "payments", "support", "team", "via", "store", "online"]
        var words = name.split(separator: " ").map(String.init)
        while let last = words.last, noise.contains(last.lowercased()) { words.removeLast() }
        name = words.joined(separator: " ")
        if name.isEmpty || name.contains("@") {
            // Fall back to the email domain: the part before .com.
            let address = decoded.split(whereSeparator: { "<> \"".contains($0) }).first { $0.contains("@") }.map(String.init) ?? decoded
            let host = address.split(separator: "@").last.map(String.init) ?? ""
            let parts = host.split(separator: ".").filter { !["com", "net", "org", "co", "uk", "io", "us", "email", "mail", "e", "em", "info", "news", "shop"].contains($0.lowercased()) }
            name = parts.last.map { $0.capitalized } ?? ""
        }
        return name.isEmpty ? nil : name
    }

    static func parseDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        let cleaned = value.replacingOccurrences(of: #"\s*\([^)]*\)\s*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        for format in ["EEE, d MMM yyyy HH:mm:ss Z", "d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm Z", "EEE, d MMM yyyy HH:mm:ss zzz"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: cleaned) { return date }
        }
        return nil
    }

    /// Decodes =?utf-8?Q?...?= and =?utf-8?B?...?= words in headers.
    static func decodeWords(_ value: String) -> String {
        let pattern = try! NSRegularExpression(pattern: #"=\?([^?]+)\?([QqBb])\?([^?]*)\?="#)
        var result = value.replacingOccurrences(of: #"\?=\s+=\?"#, with: "?==?", options: .regularExpression)
        while let m = pattern.firstMatch(in: result, range: NSRange(result.startIndex..., in: result)),
              let whole = Range(m.range, in: result), let cs = Range(m.range(at: 1), in: result),
              let enc = Range(m.range(at: 2), in: result), let text = Range(m.range(at: 3), in: result) {
            let encoding = String.Encoding(ianaName: String(result[cs]))
            let raw = String(result[text])
            let bytes: Data = result[enc].uppercased() == "B"
                ? (Data(base64Encoded: raw.padded64) ?? Data())
                : quotedPrintable(raw.replacingOccurrences(of: "_", with: " "), header: true)
            result.replaceSubrange(whole, with: String(data: bytes, encoding: encoding) ?? String(decoding: bytes, as: UTF8.self))
        }
        return result
    }

    static func quotedPrintable(_ text: String, header: Bool = false) -> Data {
        var out = Data()
        let bytes = Array(text.utf8)
        var i = 0
        while i < bytes.count {
            let b = bytes[i]
            if b == UInt8(ascii: "=") {
                if i + 1 < bytes.count, bytes[i + 1] == 0x0A { i += 2; continue }            // soft break
                if i + 2 < bytes.count, bytes[i + 1] == 0x0D, bytes[i + 2] == 0x0A { i += 3; continue }
                if i + 2 < bytes.count, let v = UInt8(String(bytes: bytes[(i + 1)...(i + 2)], encoding: .ascii) ?? "", radix: 16) {
                    out.append(v); i += 3; continue
                }
            }
            out.append(b); i += 1
        }
        return out
    }

    /// Readable lines from an HTML email: block tags become line breaks, table cells get spaces.
    static func plainText(fromHTML html: String) -> String {
        var text = html
        for (pattern, replacement) in [
            (#"(?is)<(script|style|head|title)[^>]*>.*?</\1>"#, " "),
            (#"(?i)<br\s*/?>"#, "\n"),
            (#"(?i)</(p|div|tr|li|h[1-6]|table|section)>"#, "\n"),
            (#"(?i)</t[dh]>"#, "  "),
            (#"(?s)<[^>]+>"#, " "),
        ] {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'",
                        "&apos;": "'", "&#36;": "$", "&dollar;": "$", "&euro;": "€", "&pound;": "£", "&zwnj;": "", "&#8203;": ""]
        for (entity, value) in entities { text = text.replacingOccurrences(of: entity, with: value) }
        text = text.replacingOccurrences(of: #"&#(\d+);"#, with: " ", options: .regularExpression)
        return text.components(separatedBy: .newlines)
            .map { $0.replacingOccurrences(of: #"[ \t\u{00A0}]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// One MIME part: headers and body.
    struct Part {
        var headers: [(String, String)] = []
        var body = Data()

        init(data: Data) {
            // Headers end at the first blank line (CRLF CRLF or LF LF).
            let bytes = [UInt8](data)
            var split = bytes.count
            var bodyStart = bytes.count
            var i = 0
            while i < bytes.count {
                if bytes[i] == 0x0A {
                    if i + 1 < bytes.count, bytes[i + 1] == 0x0A { split = i; bodyStart = i + 2; break }
                    if i + 2 < bytes.count, bytes[i + 1] == 0x0D, bytes[i + 2] == 0x0A { split = i; bodyStart = i + 3; break }
                }
                i += 1
            }
            let headerText = String(decoding: bytes[0..<split], as: UTF8.self).replacingOccurrences(of: "\r", with: "")
            var current: (String, String)?
            for line in headerText.components(separatedBy: "\n") {
                if line.first == " " || line.first == "\t", var c = current {
                    c.1 += " " + line.trimmingCharacters(in: .whitespaces); current = c; continue
                }
                if let c = current { headers.append(c) }
                if let colon = line.firstIndex(of: ":") {
                    current = (line[..<colon].lowercased(), line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces))
                } else { current = nil }
            }
            if let c = current { headers.append(c) }
            body = bodyStart < bytes.count ? Data(bytes[bodyStart...]) : Data()
        }

        func header(_ name: String) -> String? { headers.first { $0.0 == name }?.1 }

        var contentType: String {
            (header("content-type") ?? "").split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
        }

        func parameter(_ name: String, in headerName: String) -> String? {
            guard let value = header(headerName) else { return nil }
            for piece in value.split(separator: ";").dropFirst() {
                let pair = piece.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                if pair.count == 2, pair[0].lowercased() == name || pair[0].lowercased() == name + "*" {
                    return EmailParser.decodeWords(pair[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"")))
                }
            }
            return nil
        }

        var decodedBody: Data {
            switch (header("content-transfer-encoding") ?? "").lowercased() {
            case "base64":
                let cleaned = String(decoding: body, as: UTF8.self).filter { !$0.isWhitespace }
                return Data(base64Encoded: cleaned.padded64) ?? Data()
            case "quoted-printable":
                return EmailParser.quotedPrintable(String(decoding: body, as: UTF8.self))
            default:
                return body
            }
        }

        var decodedText: String {
            let data = decodedBody
            let charset = parameter("charset", in: "content-type") ?? "utf-8"
            return String(data: data, encoding: String.Encoding(ianaName: charset))
                ?? String(data: data, encoding: .isoLatin1) ?? String(decoding: data, as: UTF8.self)
        }

        func children(boundary: String) -> [Part] {
            let text = String(decoding: body, as: UTF8.self)
            let pieces = text.components(separatedBy: "--" + boundary)
            return pieces.dropFirst().compactMap { piece -> Part? in
                if piece.hasPrefix("--") { return nil }
                var trimmed = Substring(piece)
                while trimmed.first == "\r" || trimmed.first == "\n" { trimmed = trimmed.dropFirst() }
                return Part(data: Data(trimmed.utf8))
            }
        }
    }
}

private extension String {
    var padded64: String {
        let rem = count % 4
        return rem == 0 ? self : self + String(repeating: "=", count: 4 - rem)
    }
}

extension String.Encoding {
    init(ianaName: String) {
        let cf = CFStringConvertIANACharSetNameToEncoding(ianaName as CFString)
        self = cf == kCFStringEncodingInvalidId ? .utf8 : String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
    }
}

// MARK: - Spreadsheets of spending (CSV from a bank, or Budget's own export)

enum SpreadsheetImport {
    /// Splits CSV text into rows of fields, honouring quotes.
    static func parseCSV(_ text: String) -> [[String]] {
        let delimiter: Character = text.prefix(2000).filter({ $0 == "\t" }).count > text.prefix(2000).filter({ $0 == "," }).count ? "\t" : ","
        var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
        var chars = text.makeIterator()
        var pending: Character?
        while let c = pending ?? chars.next() {
            pending = nil
            if quoted {
                if c == "\"" {
                    if let next = chars.next() {
                        if next == "\"" { field.append("\"") } else { quoted = false; pending = next }
                    } else { quoted = false }
                } else { field.append(c) }
            } else if c == "\"" { quoted = true }
            else if c == delimiter { row.append(field); field = "" }
            else if c == "\n" || c == "\r\n" || c == "\r" {
                row.append(field); field = ""
                if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
                row = []
            } else { field.append(c) }
        }
        row.append(field)
        if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
        return rows
    }

    /// Finds the date, description and amount columns by their headers and turns each money-out
    /// row into a spend. Money coming in (refunds, pay) is left out.
    static func rows(fromCSV text: String) -> [ScannedReceipt] {
        let table = parseCSV(text.replacingOccurrences(of: "\u{FEFF}", with: ""))
        guard let headerIndex = table.prefix(10).firstIndex(where: { row in
            row.contains { ["date", "transaction date", "posted date", "posting date"].contains($0.lowercased().trimmingCharacters(in: .whitespaces)) }
        }) else { return [] }
        let header = table[headerIndex].map { $0.lowercased().trimmingCharacters(in: .whitespaces) }
        func column(_ names: [String]) -> Int? {
            for name in names { if let i = header.firstIndex(of: name) { return i } }
            for name in names { if let i = header.firstIndex(where: { $0.contains(name) }) { return i } }
            return nil
        }
        guard let dateCol = column(["date", "transaction date", "posted date", "posting date"]) else { return [] }
        let nameCol = column(["merchant", "description", "payee", "name", "what", "note", "memo", "details"])
        let amountCol = column(["amount", "total"])
        let debitCol = column(["debit", "withdrawal", "money out", "spent", "paid out"])
        let categoryCol = column(["envelope", "category"])
        guard amountCol != nil || debitCol != nil else { return [] }

        // Bank exports differ: some show spending as negative, some as positive. Go with the sign
        // most rows have.
        let rawAmounts = table.dropFirst(headerIndex + 1).compactMap { row -> Double? in
            guard let a = amountCol, a < row.count else { return nil }
            return number(row[a])
        }
        let spendingIsNegative = rawAmounts.filter { $0 < 0 }.count > rawAmounts.count / 2

        var out: [ScannedReceipt] = []
        for row in table.dropFirst(headerIndex + 1) {
            func cell(_ i: Int?) -> String { i.flatMap { $0 < row.count ? row[$0].trimmingCharacters(in: .whitespaces) : nil } ?? "" }
            var cents: Int?
            if let d = debitCol, let v = number(cell(d)), v != 0 { cents = Int((abs(v) * 100).rounded()) }
            else if let a = amountCol, let v = number(cell(a)) {
                if amountCol != nil && debitCol == nil {
                    let isSpend = spendingIsNegative ? v < 0 : v > 0
                    if isSpend { cents = Int((abs(v) * 100).rounded()) }
                } else if v != 0 { cents = Int((abs(v) * 100).rounded()) }
            }
            guard let total = cents, total > 0, let date = date(cell(dateCol)) else { continue }
            var receipt = ScannedReceipt(merchant: cell(nameCol).isEmpty ? nil : cell(nameCol), total: total, date: date)
            receipt.rows = [cell(nameCol), cell(categoryCol)].filter { !$0.isEmpty }
            out.append(receipt)
        }
        return out
    }

    static func number(_ text: String) -> Double? {
        var t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return nil }
        var negative = false
        if t.hasPrefix("(") && t.hasSuffix(")") { negative = true; t = String(t.dropFirst().dropLast()) }
        if t.hasPrefix("-") || t.hasPrefix("−") { negative = true }
        let cleaned = t.filter { "0123456789.,".contains($0) }
        // "1.234,56" → 1234.56 when the comma comes last and has two digits after it.
        var normalized = cleaned
        if let comma = cleaned.lastIndex(of: ","), cleaned.distance(from: comma, to: cleaned.endIndex) == 3,
           !cleaned[comma...].contains(".") {
            normalized = cleaned.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        } else {
            normalized = cleaned.replacingOccurrences(of: ",", with: "")
        }
        guard let value = Double(normalized) else { return nil }
        return negative ? -value : value
    }

    static func date(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd", "MM/dd/yyyy", "M/d/yyyy", "MM/dd/yy", "M/d/yy", "yyyy/MM/dd", "dd.MM.yyyy",
                       "MMM d, yyyy", "d MMM yyyy", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss"] {
            formatter.dateFormat = format
            if let d = formatter.date(from: text) { return d }
        }
        return nil
    }
}
