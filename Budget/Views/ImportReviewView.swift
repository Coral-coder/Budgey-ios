import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// One receipt waiting to be logged, as the user has it set up on the review list.
struct PendingSpend: Identifiable {
    let id = UUID()
    var name: String
    var state: State
    var amountText = ""
    var note = ""
    var date = Date()
    var category: BudgetCategory?
    var include = true
    var duplicate = false
    var kind: ImportedReceipt.Kind = .text
    var preview: UIImage?

    enum State { case reading, ready, failed(String) }

    var cents: Int { Money.parse(amountText) }
    var isReady: Bool { if case .ready = state { return true } else { return false } }
}

/// Reads a batch of receipt files (PDFs, emails, screenshots, a bank's CSV), shows what Budgey read
/// from each, and logs the ones the user keeps in one go.
struct ImportReviewView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \BudgetCategory.createdAt) private var categories: [BudgetCategory]
    @Query(sort: \Expense.date, order: .reverse) private var history: [Expense]

    let urls: [URL]
    var providers: [NSItemProvider] = []

    @State private var items: [PendingSpend] = []
    @State private var started = false
    @State private var logged = 0

    private var chosen: [PendingSpend] { items.filter { $0.include && $0.isReady && $0.cents > 0 } }
    private var stillReading: Bool { items.contains { if case .reading = $0.state { return true } else { return false } } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        BudgeyView(mood: stillReading ? .excited : .happy, size: 64)
                        SpeechBubble(text: headline)
                            .accessibilityIdentifier("import.headline")
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 4, bottom: 6, trailing: 4))
                }
                ForEach($items) { $item in
                    PendingRow(item: $item, categories: categories)
                        .accessibilityIdentifier("import.row")
                }
                .onDelete { items.remove(atOffsets: $0) }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Import receipts")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button {
                    save()
                } label: {
                    Text(chosen.isEmpty ? "Nothing to log yet" : "Log \(chosen.count) \(chosen.count == 1 ? "spend" : "spends")!  +\(chosen.count * GameEngine.xpPerSpend) XP")
                }
                .buttonStyle(BigButtonStyle(color: chosen.isEmpty ? Theme.pink.opacity(0.45) : Theme.pink))
                .disabled(chosen.isEmpty)
                .padding(.horizontal, 18)
                .padding(.bottom, 8)
                .accessibilityIdentifier("import.save")
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task {
                guard !started else { return }
                started = true
                await readAll()
            }
        }
    }

    private var headline: String {
        if stillReading { return "Reading \(items.count) \(items.count == 1 ? "receipt" : "receipts")… chirp chirp!" }
        let ready = items.filter(\.isReady).count
        let dupes = items.filter { $0.isReady && $0.duplicate }.count
        var line = ready == 0 ? "I couldn't read any of those. Try a PDF, an email or a screenshot." :
            "I read \(ready) \(ready == 1 ? "receipt" : "receipts"). Check them, then log!"
        if dupes > 0 { line += " \(dupes) look\(dupes == 1 ? "s" : "") like \(dupes == 1 ? "a spend" : "spends") you already logged, so I left \(dupes == 1 ? "it" : "them") off." }
        return line
    }

    private func readAll() async {
        // Files first (picked, dropped as files or opened with Budget), then dropped data with no file.
        for url in urls {
            let index = items.count
            items.append(PendingSpend(name: url.lastPathComponent, state: .reading))
            do {
                let read = try await ReceiptImporter.read(url: url)
                fill(index, with: read)
            } catch {
                items[index].state = .failed(error.localizedDescription)
            }
        }
        for provider in providers {
            let index = items.count
            items.append(PendingSpend(name: provider.suggestedName ?? "Dropped item", state: .reading))
            do {
                let read = try await DropReader.read(provider)
                fill(index, with: read)
            } catch {
                items[index].state = .failed(error.localizedDescription)
            }
        }
    }

    /// Puts what was read into the row; a spreadsheet adds a row for each spend after the first.
    private func fill(_ index: Int, with read: [ImportedReceipt]) {
        guard let first = read.first else { items[index].state = .failed("Nothing to log in that file"); return }
        items[index] = pending(from: first)
        items.insert(contentsOf: read.dropFirst().map(pending(from:)), at: index + 1)
    }

    private func pending(from read: ImportedReceipt) -> PendingSpend {
        var item = PendingSpend(name: read.fileName, state: .ready)
        item.kind = read.kind
        item.preview = read.preview
        let r = read.receipt
        if let total = r.total { item.amountText = String(format: "%d.%02d", total / 100, total % 100) }
        item.note = r.merchant ?? ""
        item.date = r.date ?? Date()
        if read.kind == .spreadsheet, let named = r.rows.dropFirst().first,
           let match = categories.first(where: { named.localizedCaseInsensitiveContains($0.name) }) {
            item.category = match
        } else {
            item.category = CategoryGuesser.suggest(for: r, categories: categories, history: history) ?? categories.first
        }
        item.duplicate = isDuplicate(cents: r.total ?? 0, date: item.date, note: item.note)
        item.include = !item.duplicate
        if r.total == nil { item.include = false }
        return item
    }

    /// The same amount on the same day, at the same shop (or with no shop name on either).
    private func isDuplicate(cents: Int, date: Date, note: String) -> Bool {
        guard cents > 0 else { return false }
        let cal = Calendar.current
        let name = note.lowercased()
        return history.contains { e in
            e.amount == cents && cal.isDate(e.date, inSameDayAs: date) &&
                (name.isEmpty || e.note.isEmpty || e.note.lowercased() == name)
        } || items.contains { other in
            other.isReady && other.cents == cents && cal.isDate(other.date, inSameDayAs: date) && other.note.lowercased() == name
        }
    }

    private func save() {
        let cal = Calendar.current
        for item in chosen {
            let when = cal.isDateInToday(item.date) ? Date() : item.date
            let expense = Expense(amount: item.cents, note: item.note.trimmingCharacters(in: .whitespacesAndNewlines), date: when)
            expense.scanned = item.kind != .spreadsheet
            expense.source = item.kind.rawValue
            context.insert(expense)
            expense.category = item.category
            if let claims = try? context.fetch(FetchDescriptor<NoSpendDay>()) {
                for claim in claims where cal.isDate(claim.day, inSameDayAs: when) { context.delete(claim) }
            }
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}

private struct PendingRow: View {
    @Binding var item: PendingSpend
    let categories: [BudgetCategory]

    var body: some View {
        switch item.state {
        case .reading:
            HStack(spacing: 10) {
                ProgressView()
                Text(item.name).lineLimit(1)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
            }
            .padding(.vertical, 6)
        case .failed(let why):
            VStack(alignment: .leading, spacing: 3) {
                Label(item.name, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.coral)
                    .lineLimit(1)
                Text(why)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.6))
            }
            .padding(.vertical, 4)
        case .ready:
            HStack(alignment: .top, spacing: 12) {
                Button {
                    item.include.toggle()
                } label: {
                    Image(systemName: item.include ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 24))
                        .foregroundStyle(item.include ? Theme.pink : Theme.ink.opacity(0.3))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.include ? "Logging this one" : "Skipping this one")
                thumbnail
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        TextField("Shop", text: $item.note)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                        TextField("0.00", text: $item.amountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .frame(maxWidth: 96)
                    }
                    HStack(spacing: 8) {
                        DatePicker("Day", selection: $item.date, in: ...Date(), displayedComponents: .date)
                            .labelsHidden()
                        if !categories.isEmpty {
                            Menu {
                                ForEach(categories) { c in
                                    Button("\(c.emoji) \(c.name)") { item.category = c }
                                }
                                Button("No envelope") { item.category = nil }
                            } label: {
                                Text(item.category.map { "\($0.emoji) \($0.name)" } ?? "No envelope")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .lineLimit(1)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(Theme.color(item.category?.colorIndex ?? 3).opacity(0.35)))
                            }
                        }
                    }
                    HStack(spacing: 6) {
                        Text(item.kind.rawValue)
                        if item.duplicate { Text("· Looks already logged").foregroundStyle(Theme.coral) }
                    }
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.5))
                }
            }
            .padding(.vertical, 4)
            .opacity(item.include ? 1 : 0.55)
        }
    }

    @ViewBuilder private var thumbnail: some View {
        if let preview = item.preview {
            Image(uiImage: preview)
                .resizable()
                .scaledToFill()
                .frame(width: 40, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.ink.opacity(0.1)))
        } else {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.ink.opacity(0.5))
                .frame(width: 40, height: 52)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.sky.opacity(0.25)))
        }
    }

    private var icon: String {
        switch item.kind {
        case .pdf: return "doc.richtext"
        case .email: return "envelope.fill"
        case .image: return "photo"
        case .text: return "doc.plaintext"
        case .spreadsheet: return "tablecells"
        }
    }
}

/// Reads something dropped on the window or pasted: a file, a picture, or text.
enum DropReader {
    static func read(_ provider: NSItemProvider) async throws -> [ImportedReceipt] {
        let types = provider.registeredTypeIdentifiers.compactMap(UTType.init)
        // Prefer the richest kind of receipt the item offers.
        let order: [UTType] = [.pdf, ReceiptImporter.emailType, ReceiptImporter.emlxType, .commaSeparatedText, .image, .html, .plainText]
        for wanted in order {
            guard let type = types.first(where: { $0.conforms(to: wanted) }) else { continue }
            if let data = try? await load(provider, type: type) {
                let name = provider.suggestedName.map { $0 + "." + (type.preferredFilenameExtension ?? "") } ?? "Dropped \(wanted.localizedDescription ?? "item")"
                return try await ReceiptImporter.read(data: data, type: type, name: name)
            }
        }
        if provider.canLoadObject(ofClass: URL.self), let url = try? await loadURL(provider), url.isFileURL {
            return try await ReceiptImporter.read(url: url)
        }
        throw ReceiptImporter.ImportError.unreadable("Budget can't read what was dropped. Try a PDF, an email or a screenshot.")
    }

    private static func load(_ provider: NSItemProvider, type: UTType) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, error in
                if let data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: error ?? ReceiptImporter.ImportError.unreadable("Empty item")) }
            }
        }
    }

    private static func loadURL(_ provider: NSItemProvider) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, error in
                if let url { continuation.resume(returning: url) }
                else { continuation.resume(throwing: error ?? ReceiptImporter.ImportError.unreadable("No file")) }
            }
        }
    }
}
