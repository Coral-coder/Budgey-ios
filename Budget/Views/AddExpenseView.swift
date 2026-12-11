import UIKit
import SwiftUI
import SwiftData
import PhotosUI
#if !targetEnvironment(macCatalyst)
import VisionKit
#endif

struct AddExpenseView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let categories: [BudgetCategory]

    @State private var entry = AmountEntry()
    @State private var selected: BudgetCategory?
    @State private var note = ""
    @State private var date = Date()

    @Query(sort: \Expense.date, order: .reverse) private var history: [Expense]
    @State private var scan: ScanState = .idle
    @State private var receiptImage: UIImage?
    @State private var askSource = false
    @State private var showCamera = false
    @State private var showPhotos = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showFiles = false
    @State private var source = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                AmountDisplay(entry: entry)
                    .padding(.top, 4)

                if scan == .idle {
                    Button {
                        askSource = true
                    } label: {
                        Label("Scan a receipt", systemImage: "doc.text.viewfinder")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Theme.sky.opacity(0.35)))
                            .foregroundStyle(Theme.ink)
                    }
                    .buttonStyle(SquishyButtonStyle())
                    .accessibilityIdentifier("add.scan")
                } else {
                    ScanResultCard(state: scan, image: receiptImage, categoryLabel: suggestedLabel) {
                        withAnimation { scan = .idle; receiptImage = nil }
                    }
                    .transition(.scale.combined(with: .opacity))
                }

                if categories.isEmpty {
                    Text("Tip: make envelopes on the Home tab to sort your spending.")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.ink.opacity(0.55))
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                        ForEach(categories) { category in
                            let on = selected == category
                            Button {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { selected = category }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(category.emoji)
                                    Text(category.name)
                                        .font(.system(size: 14, weight: .bold, design: .rounded))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .padding(.horizontal, 6)
                                .background(Capsule().fill(on ? Theme.color(category.colorIndex) : Color.white))
                                .overlay(Capsule().stroke(Theme.color(category.colorIndex), lineWidth: 2))
                                .foregroundStyle(Theme.ink)
                            }
                            .buttonStyle(SquishyButtonStyle())
                            .accessibilityIdentifier("chip.\(category.name)")
                        }
                    }
                }

                HStack(spacing: 10) {
                    TextField("What was it? (optional)", text: $note)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .submitLabel(.done)
                        .bubbleField()
                        .accessibilityIdentifier("add.note")
                    DatePicker("When", selection: $date, in: ...Date(), displayedComponents: .date)
                        .labelsHidden()
                }

                Spacer(minLength: 0)
                Keypad { entry.press($0) }

                Button {
                    save()
                } label: {
                    Text("Log it!  +\(GameEngine.xpPerSpend) XP")
                }
                .buttonStyle(BigButtonStyle(color: entry.cents > 0 ? Theme.pink : Theme.pink.opacity(0.45)))
                .disabled(entry.cents == 0)
                .accessibilityIdentifier("add.save")
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("New spend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                if selected == nil { selected = categories.first }
            }
            .confirmationDialog("Scan a receipt", isPresented: $askSource, titleVisibility: .hidden) {
                #if !targetEnvironment(macCatalyst)
                if VNDocumentCameraViewController.isSupported {
                    Button("Take a photo") { showCamera = true }
                }
                #endif
                Button("Choose from Photos") { choosePhoto() }
                    .accessibilityIdentifier("scan.photos")
                Button("Import a PDF, email or screenshot") { showFiles = true }
                    .accessibilityIdentifier("scan.files")
            }
            #if !targetEnvironment(macCatalyst)
            .fullScreenCover(isPresented: $showCamera) {
                DocumentCamera { image in
                    showCamera = false
                    read(image)
                } onCancel: {
                    showCamera = false
                }
                .ignoresSafeArea()
            }
            #endif
            .fileImporter(isPresented: $showFiles, allowedContentTypes: ReceiptImporter.contentTypes,
                          allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result, !urls.isEmpty else { return }
                if urls.count > 1 {
                    // Several receipts go to the review list, where they're logged together.
                    dismiss()
                    AppRouter.shared.pendingImports.append(contentsOf: urls)
                } else {
                    readFile(urls[0])
                }
            }
            .onDrop(of: ReceiptImporter.contentTypes, isTargeted: nil) { providers in
                guard let provider = providers.first else { return false }
                readDropped(provider)
                return true
            }
            .photosPicker(isPresented: $showPhotos, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                photoItem = nil
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        read(image)
                    } else {
                        withAnimation { scan = .failed("I couldn't open that photo. Try another one?") }
                    }
                }
            }
        }
    }

    private var suggestedLabel: String? {
        if case .done(_, let suggested) = scan, let suggested,
           let category = categories.first(where: { $0.name == suggested }) {
            return "\(category.emoji) \(category.name)"
        }
        return nil
    }

    private func choosePhoto() {
        // The screenshot tour hands the app a receipt picture this way, since the simulator has no camera.
        if AppFlags.uiTesting, let path = ProcessInfo.processInfo.environment["UITEST_RECEIPT"],
           let image = UIImage(contentsOfFile: path) {
            read(image)
            return
        }
        showPhotos = true
    }

    private func readFile(_ url: URL) {
        receiptImage = nil
        withAnimation { scan = .reading }
        Task {
            do {
                let items = try await ReceiptImporter.read(url: url)
                if items.count > 1 {
                    dismiss()
                    AppRouter.shared.pendingImports.append(url)
                    return
                }
                if let item = items.first { apply(item) }
            } catch {
                withAnimation { scan = .failed(error.localizedDescription) }
            }
        }
    }

    private func readDropped(_ provider: NSItemProvider) {
        receiptImage = nil
        withAnimation { scan = .reading }
        Task {
            do {
                if let item = try await DropReader.read(provider).first { apply(item) }
            } catch {
                withAnimation { scan = .failed(error.localizedDescription) }
            }
        }
    }

    private func apply(_ item: ImportedReceipt) {
        receiptImage = item.preview
        source = item.kind.rawValue
        let receipt = item.receipt
        let suggestion = CategoryGuesser.suggest(for: receipt, categories: categories, history: history)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            if let total = receipt.total {
                entry = AmountEntry(text: String(format: "%d.%02d", total / 100, total % 100))
            }
            if let merchant = receipt.merchant { note = merchant }
            if let day = receipt.date { date = day }
            if let suggestion { selected = suggestion }
            scan = .done(receipt, suggested: suggestion?.name)
        }
        Haptics.success()
    }

    private func read(_ original: UIImage) {
        let image = original.preparedForReading()
        receiptImage = image
        source = ""
        withAnimation { scan = .reading }
        Task {
            guard let cg = image.cgImage, let receipt = try? await ReceiptReader.read(cg),
                  receipt.total != nil || receipt.merchant != nil else {
                withAnimation { scan = .failed("I couldn't read that one. Try a flatter, brighter photo.") }
                return
            }
            let suggestion = CategoryGuesser.suggest(for: receipt, categories: categories, history: history)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                if let total = receipt.total {
                    entry = AmountEntry(text: String(format: "%d.%02d", total / 100, total % 100))
                }
                if let merchant = receipt.merchant { note = merchant }
                if let day = receipt.date { date = day }
                if let suggestion { selected = suggestion }
                scan = .done(receipt, suggested: suggestion?.name)
            }
            Haptics.success()
        }
    }

    private func save() {
        let cal = Calendar.current
        let when = cal.isDateInToday(date) ? Date() : date
        let expense = Expense(amount: entry.cents, note: note.trimmingCharacters(in: .whitespacesAndNewlines), date: when)
        if case .done = scan {
            expense.scanned = true
            expense.source = source
        }
        context.insert(expense)
        expense.category = selected
        // Spending on a day takes back that day's no-spend claim.
        let day = cal.startOfDay(for: when)
        if let claims = try? context.fetch(FetchDescriptor<NoSpendDay>()) {
            for claim in claims where cal.isDate(claim.day, inSameDayAs: day) {
                context.delete(claim)
            }
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}

struct CategoryEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let category: BudgetCategory?

    @State private var name = ""
    @State private var emoji = "🛒"
    @State private var colorIndex = 0
    @State private var limitText = ""
    @State private var confirmDelete = false

    static let emojis = ["🛒", "🍜", "🚗", "🎮", "🛍️", "💡", "☕", "🐾", "💊", "🎁", "🏠", "✈️",
                         "📚", "🎬", "💅", "🍔", "🧸", "🏋️", "🎵", "🌱", "👶", "🍷", "⛽", "📱"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text(emoji)
                        .font(.system(size: 60))
                        .frame(width: 110, height: 110)
                        .background(Circle().fill(Theme.color(colorIndex).opacity(0.4)))
                        .padding(.top, 8)
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Name")
                        TextField("Groceries", text: $name)
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .bubbleField()
                            .accessibilityIdentifier("envelope.name")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Monthly limit")
                        TextField("No limit", text: $limitText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .bubbleField()
                            .accessibilityIdentifier("envelope.limit")
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        FieldLabel(text: "Emoji")
                        EmojiGrid(selection: $emoji, emojis: Self.emojis)
                    }
                    .card(padding: 14)
                    VStack(alignment: .leading, spacing: 10) {
                        FieldLabel(text: "Color")
                        ColorRow(selection: $colorIndex)
                    }
                    .card(padding: 14)
                    if category != nil {
                        Button("Delete envelope", role: .destructive) { confirmDelete = true }
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .padding(.top, 6)
                    }
                }
                .padding(18)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(category == nil ? "New envelope" : "Edit envelope")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("envelope.save")
                }
            }
            .confirmationDialog("Delete this envelope?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    let target = category
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        if let target {
                            context.delete(target)
                            try? context.save()
                        }
                    }
                }
            } message: {
                Text("Its spends stay in your history.")
            }
            .onAppear {
                if let category {
                    name = category.name
                    emoji = category.emoji
                    colorIndex = category.colorIndex
                    limitText = category.monthlyLimit > 0 ? Money.plain(category.monthlyLimit) : ""
                } else {
                    colorIndex = Int.random(in: 0..<Theme.palette.count)
                }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let limit = Money.parse(limitText)
        if let category {
            category.name = trimmed
            category.emoji = emoji
            category.colorIndex = colorIndex
            category.monthlyLimit = limit
        } else {
            context.insert(BudgetCategory(name: trimmed, emoji: emoji, colorIndex: colorIndex, monthlyLimit: limit))
        }
        try? context.save()
        dismiss()
    }
}
