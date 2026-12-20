import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Exports spending as an Excel workbook (opens in Numbers and Excel) or a CSV, to share or save.
struct ExportView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Expense.date) private var expenses: [Expense]
    @Query(sort: \BudgetCategory.createdAt) private var categories: [BudgetCategory]
    @Query(sort: \SavingsGoal.createdAt) private var goals: [SavingsGoal]
    @Query(sort: \Profile.createdAt) private var profiles: [Profile]
    @Query(sort: \Income.date) private var incomes: [Income]

    @State private var range: SpreadsheetExport.Range = .thisMonth
    @State private var format: SpreadsheetExport.Format = .xlsx
    @State private var file: URL?
    @State private var error: String?
    @State private var saving = false
    @State private var saved = false

    private var count: Int {
        let interval = range.interval()
        return expenses.filter { interval?.contains($0.date) ?? true }.count
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        BudgeyView(mood: .proud, size: 60)
                        SpeechBubble(text: "Spreadsheet time! \(count) \(count == 1 ? "spend" : "spends") ready to go.")
                    }
                    .listRowBackground(Color.clear)
                }
                Section("Which spends") {
                    Picker("Which spends", selection: $range) {
                        ForEach(SpreadsheetExport.Range.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("export.range")
                }
                Section {
                    Picker("Format", selection: $format) {
                        ForEach(SpreadsheetExport.Format.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Format")
                } footer: {
                    Text(format == .xlsx
                         ? "A workbook with Spending, Envelopes, Income, Months and Jars sheets. Opens in Numbers, Excel and Google Sheets."
                         : "Just the spends, one per row. Opens in anything.")
                }
                Section {
                    if let file {
                        ShareLink(item: file) {
                            Label("Share or open in Numbers / Excel", systemImage: "square.and.arrow.up")
                        }
                        .accessibilityIdentifier("export.share")
                        Button {
                            saving = true
                        } label: {
                            Label(saved ? "Saved!" : "Save to Files…", systemImage: saved ? "checkmark.circle.fill" : "folder")
                        }
                        .accessibilityIdentifier("export.save")
                    } else if let error {
                        Text(error).foregroundStyle(Theme.coral)
                    } else {
                        ProgressView()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task(id: "\(range.rawValue)|\(format.rawValue)|\(expenses.count)|\(incomes.count)") { build() }
            .fileExporter(isPresented: $saving, item: file.map(ExportFile.init), contentTypes: [format == .xlsx ? ExportFile.xlsx : .commaSeparatedText],
                          defaultFilename: file?.lastPathComponent) { result in
                if case .success = result { saved = true }
            }
        }
    }

    private func build() {
        saved = false
        let snapshot = SpreadsheetExport.Snapshot(expenses: expenses, categories: categories, goals: goals,
                                                  monthlyBudget: profiles.first?.monthlyBudget ?? 0, incomes: incomes)
        do {
            file = try SpreadsheetExport.write(snapshot, range: range, format: format)
            error = nil
            if let dir = AppFlags.testExportDir {
                for other in SpreadsheetExport.Format.allCases {
                    guard let made = try? SpreadsheetExport.write(snapshot, range: range, format: other) else { continue }
                    let target = dir.appendingPathComponent("export-sample." + made.pathExtension)
                    try? FileManager.default.removeItem(at: target)
                    try? FileManager.default.copyItem(at: made, to: target)
                }
            }
        } catch {
            file = nil
            self.error = "Couldn't make the file: \(error.localizedDescription)"
        }
    }
}

/// Lets the save panel write the export file.
struct ExportFile: Transferable {
    static let xlsx = UTType("org.openxmlformats.spreadsheetml.sheet") ?? UTType(filenameExtension: "xlsx") ?? .data
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: xlsx) { SentTransferredFile($0.url) }
        FileRepresentation(exportedContentType: .commaSeparatedText) { SentTransferredFile($0.url) }
    }
}
