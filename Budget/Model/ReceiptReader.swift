import Foundation
import Vision
import CoreGraphics

/// What Budgey could read off a receipt. Every field is optional because receipts vary a lot.
struct ScannedReceipt: Equatable {
    var merchant: String?
    var total: Int?          // cents
    var date: Date?
    var rows: [String] = []
}

/// Reads receipts on the device with Vision's text recognition. Nothing leaves the phone.
enum ReceiptReader {
    static func read(_ image: CGImage) async throws -> ScannedReceipt {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            return parse(rows: rows(from: request.results ?? []))
        }.value
    }

    /// Joins text boxes that sit on the same line, top to bottom, left to right.
    static func rows(from observations: [VNRecognizedTextObservation]) -> [String] {
        let items = observations.compactMap { obs -> (CGRect, String)? in
            guard let text = obs.topCandidates(1).first?.string else { return nil }
            return (obs.boundingBox, text)
        }
        .sorted { $0.0.midY > $1.0.midY }

        var rows: [[(CGRect, String)]] = []
        for item in items {
            if let last = rows.last, let ref = last.first,
               abs(ref.0.midY - item.0.midY) < max(ref.0.height, item.0.height) * 0.75 {
                rows[rows.count - 1].append(item)
            } else {
                rows.append([item])
            }
        }
        return rows.map { row in
            row.sorted { $0.0.minX < $1.0.minX }.map(\.1).joined(separator: " ")
        }
    }

    // MARK: - Parsing

    private static let amountPattern = try! NSRegularExpression(
        pattern: #"(?<![\d.,])\$?\s?(\d{1,3}(?:[,]\d{3})*|\d+)[.,](\d{2})(?!\d)"#)

    static func amounts(in text: String) -> [Int] {
        let range = NSRange(text.startIndex..., in: text)
        return amountPattern.matches(in: text, range: range).compactMap { m in
            guard let w = Range(m.range(at: 1), in: text), let f = Range(m.range(at: 2), in: text) else { return nil }
            let whole = Int(text[w].replacingOccurrences(of: ",", with: "")) ?? 0
            let frac = Int(text[f]) ?? 0
            return whole * 100 + frac
        }
    }

    static func parse(rows: [String], now: Date = .now) -> ScannedReceipt {
        var receipt = ScannedReceipt(rows: rows)
        receipt.total = total(in: rows)
        receipt.date = rows.lazy.compactMap { date(in: $0, now: now) }.first
        receipt.merchant = merchant(in: rows)
        return receipt
    }

    static func total(in rows: [String]) -> Int? {
        let lower = rows.map { $0.lowercased() }
        let strong = ["grand total", "amount due", "balance due", "total due", "total amount", "amount paid"]
        let skip = ["subtotal", "sub total", "sub-total", "savings", "saved", "discount", "tax", "items", "qty", "points"]
        for (i, row) in lower.enumerated() where strong.contains(where: row.contains) {
            if let value = amounts(in: rows[i]).last { return value }
        }
        // The last plain "total" line is usually the one to pay.
        for (i, row) in lower.enumerated().reversed()
        where row.contains("total") && !skip.contains(where: row.contains) {
            if let value = amounts(in: rows[i]).last { return value }
            // Some receipts print the number on the next line.
            if i + 1 < rows.count, let value = amounts(in: rows[i + 1]).first { return value }
        }
        let noise = ["change", "cash", "tend", "subtotal", "sub total", "savings", "tax"]
        let candidates = rows.enumerated()
            .filter { !noise.contains(where: lower[$0.offset].contains) }
            .flatMap { amounts(in: $0.element) }
        return candidates.max()
    }

    private static let numericDate = try! NSRegularExpression(
        pattern: #"\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})\b"#)
    private static let isoDate = try! NSRegularExpression(pattern: #"\b(\d{4})-(\d{2})-(\d{2})\b"#)
    private static let wordDate = try! NSRegularExpression(
        pattern: #"\b(jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*\.?\s+(\d{1,2}),?\s+(\d{4})\b"#,
        options: .caseInsensitive)

    static func date(in text: String, now: Date = .now) -> Date? {
        let range = NSRange(text.startIndex..., in: text)
        func group(_ m: NSTextCheckingResult, _ i: Int) -> String {
            Range(m.range(at: i), in: text).map { String(text[$0]) } ?? ""
        }
        var parts: (y: Int, m: Int, d: Int)?
        if let m = isoDate.firstMatch(in: text, range: range) {
            parts = (Int(group(m, 1)) ?? 0, Int(group(m, 2)) ?? 0, Int(group(m, 3)) ?? 0)
        } else if let m = numericDate.firstMatch(in: text, range: range) {
            var y = Int(group(m, 3)) ?? 0
            if y < 100 { y += 2000 }
            parts = (y, Int(group(m, 1)) ?? 0, Int(group(m, 2)) ?? 0)
        } else if let m = wordDate.firstMatch(in: text, range: range) {
            let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
            let month = (months.firstIndex(of: String(group(m, 1).lowercased().prefix(3))) ?? -1) + 1
            parts = (Int(group(m, 3)) ?? 0, month, Int(group(m, 2)) ?? 0)
        }
        guard let p = parts, (1...12).contains(p.m), (1...31).contains(p.d) else { return nil }
        let cal = Calendar.current
        guard let date = cal.date(from: DateComponents(year: p.y, month: p.m, day: p.d)) else { return nil }
        // Ignore dates in the future or more than a year back; those are usually misreads.
        guard date <= cal.startOfDay(for: now).addingTimeInterval(86_400),
              date > cal.date(byAdding: .year, value: -1, to: now) ?? now else { return nil }
        return date
    }

    static func merchant(in rows: [String]) -> String? {
        let skipWords = ["receipt", "welcome", "thank", "store #", "store#", "tel", "phone", "www", ".com",
                         "order", "invoice", "cashier", "register", "transaction", "date", "time"]
        for row in rows.prefix(6) {
            let trimmed = row.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = trimmed.lowercased()
            let letters = trimmed.filter(\.isLetter).count
            let digits = trimmed.filter(\.isNumber).count
            guard letters >= 3, digits <= letters / 3, trimmed.count <= 40,
                  !skipWords.contains(where: lower.contains),
                  amounts(in: trimmed).isEmpty, date(in: trimmed) == nil else { continue }
            let isShouting = trimmed == trimmed.uppercased()
            return isShouting ? trimmed.capitalized : trimmed
        }
        return nil
    }
}

/// Picks an envelope for a receipt: the envelope used last time at this shop, else a keyword match.
enum CategoryGuesser {
    enum Kind: CaseIterable {
        case groceries, dining, coffee, transport, shopping, bills, fun, pets, health, gifts
    }

    /// Words in an envelope's own name that say what it's for.
    private static let envelopeWords: [Kind: [String]] = [
        .groceries: ["grocer", "supermarket", "food shop"],
        .dining: ["eating", "restaurant", "dining", "takeout", "take out", "lunch", "dinner"],
        .coffee: ["coffee", "café", "cafe"],
        .transport: ["transport", "gas", "fuel", "car", "commute", "travel", "ride"],
        .shopping: ["shop", "clothes", "clothing"],
        .bills: ["bill", "utilit", "rent", "phone"],
        .fun: ["fun", "entertain", "game", "hobby", "movie"],
        .pets: ["pet", "dog", "cat"],
        .health: ["health", "pharm", "medic", "doctor", "gym", "fitness"],
        .gifts: ["gift", "present"],
    ]
    private static let envelopeEmoji: [Kind: [String]] = [
        .groceries: ["🛒"], .dining: ["🍜", "🍔", "🍕", "🍷"], .coffee: ["☕"], .transport: ["🚗", "⛽", "🚌"],
        .shopping: ["🛍️"], .bills: ["💡", "🏠", "📱"], .fun: ["🎮", "🎬"], .pets: ["🐾"],
        .health: ["💊", "🏋️"], .gifts: ["🎁"],
    ]

    /// Words on a receipt that point to a kind of spending.
    private static let receiptWords: [Kind: [String]] = [
        .groceries: ["grocery", "supermarket", "market", "publix", "kroger", "aldi", "whole foods", "trader joe",
                     "safeway", "wegmans", "costco", "sprouts", "winn-dixie", "winn dixie", "food lion", "meijer",
                     "h-e-b", "walmart", "sam's club", "produce", "dairy", "bakery", "deli"],
        .dining: ["restaurant", "grill", "pizza", "taco", "burger", "sushi", "ramen", "kitchen", "diner", "bbq",
                  "mcdonald", "chipotle", "wendy", "chick-fil-a", "subway", "panera", "gratuity", "server", "table",
                  "tip", "bistro", "noodle", "pho", "wings"],
        .coffee: ["starbucks", "dunkin", "coffee", "espresso", "latte", "cappuccino", "roasters", "café", "cafe"],
        .transport: ["shell", "exxon", "chevron", "wawa", "sunoco", "circle k", "racetrac", "marathon", "fuel",
                     "gallon", "unleaded", "pump", "parking", "toll", "uber", "lyft", "transit", "bus"],
        .shopping: ["target", "amazon", "best buy", "tj maxx", "marshalls", "ross", "kohl", "macy", "ulta",
                    "sephora", "apparel", "clothing", "outlet", "home depot", "lowe's", "ikea"],
        .bills: ["electric", "utility", "water bill", "internet", "comcast", "xfinity", "spectrum", "verizon",
                 "t-mobile", "at&t", "insurance", "statement"],
        .fun: ["cinema", "theater", "theatre", "amc", "regal", "gamestop", "steam", "nintendo", "arcade",
               "bowling", "museum", "ticket", "admission", "concert"],
        .pets: ["petco", "petsmart", "chewy", "veterinary", "vet clinic", "pet", "kibble", "litter"],
        .health: ["cvs", "walgreens", "pharmacy", "rx", "clinic", "dental", "optical", "gym", "vitamin"],
        .gifts: ["hallmark", "gift", "florist", "flowers", "greeting card"],
    ]

    static func kind(of category: BudgetCategory) -> Kind? {
        let name = category.name.lowercased()
        for kind in Kind.allCases where envelopeWords[kind, default: []].contains(where: name.contains) {
            return kind
        }
        return Kind.allCases.first { envelopeEmoji[$0, default: []].contains(category.emoji) }
    }

    static func suggest(for receipt: ScannedReceipt, categories: [BudgetCategory],
                        history: [Expense]) -> BudgetCategory? {
        if let merchant = receipt.merchant?.lowercased(), !merchant.isEmpty {
            let past = history
                .filter { $0.note.lowercased() == merchant && $0.category != nil }
                .max { $0.date < $1.date }
            if let category = past?.category, categories.contains(category) { return category }
        }
        let merchant = (receipt.merchant ?? "").lowercased()
        let body = receipt.rows.joined(separator: " ").lowercased()
        var best: (BudgetCategory, Int)?
        for category in categories {
            guard let kind = kind(of: category) else { continue }
            let words = receiptWords[kind, default: []]
            let score = words.reduce(0) { total, word in
                total + (merchant.contains(word) ? 3 : 0) + (body.contains(word) ? 1 : 0)
            }
            if score > 0, score > (best?.1 ?? 0) { best = (category, score) }
        }
        return best?.0
    }
}
