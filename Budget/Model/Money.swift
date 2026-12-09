import Foundation

enum Money {
    static var code: String { Locale.current.currency?.identifier ?? "USD" }
    static var symbol: String { Locale.current.currencySymbol ?? "$" }

    static func string(_ cents: Int) -> String {
        (Decimal(cents) / 100).formatted(.currency(code: code))
    }

    /// Drops ".00" for whole amounts.
    static func short(_ cents: Int) -> String {
        (Decimal(cents) / 100).formatted(.currency(code: code).precision(.fractionLength(cents % 100 == 0 ? 0 : 2)))
    }

    /// For text fields: "400" or "12.50", no symbol.
    static func plain(_ cents: Int) -> String {
        cents % 100 == 0 ? String(cents / 100) : String(format: "%.2f", Double(cents) / 100)
    }

    static func parse(_ text: String) -> Int {
        let cleaned = text.replacingOccurrences(of: ",", with: ".").filter { "0123456789.".contains($0) }
        return Int(((Double(cleaned) ?? 0) * 100).rounded())
    }
}

/// What the on-screen keypad has typed so far.
struct AmountEntry {
    var text = ""

    mutating func press(_ key: String) {
        switch key {
        case "⌫":
            if !text.isEmpty { text.removeLast() }
        case ".":
            if !text.contains(".") { text += text.isEmpty ? "0." : "." }
        default:
            if let dot = text.firstIndex(of: ".") {
                if text.distance(from: dot, to: text.endIndex) > 2 { return }
            } else if text.count >= 7 {
                return
            }
            text = (text == "0") ? key : text + key
        }
    }

    var cents: Int {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let whole = Int(parts.first.map(String.init) ?? "") ?? 0
        var fraction = 0
        if parts.count > 1 {
            var f = String(parts[1])
            while f.count < 2 { f += "0" }
            fraction = Int(f.prefix(2)) ?? 0
        }
        return whole * 100 + fraction
    }

    var display: String { text.isEmpty ? "0" : text }
}
