import SwiftUI
import SwiftData

enum AppFlags {
    /// Set by the screenshot UI tests: start from an empty, in-memory store and hold animations still.
    static let uiTesting = ProcessInfo.processInfo.arguments.contains("-uitest-fresh")

    /// In the screenshot tour the simulator has no Files app content, so the import button reads
    /// the test's own sample PDF, email and bank CSV (files named import-*) instead of opening a picker.
    static var testImports: [URL]? {
        guard uiTesting, let dir = ProcessInfo.processInfo.environment["UITEST_IMPORT_DIR"], !dir.isEmpty else { return nil }
        let folder = URL(fileURLWithPath: dir)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
        let files = names.filter { $0.hasPrefix("import-") }.sorted().map { folder.appendingPathComponent($0) }
        return files.isEmpty ? nil : files
    }

    /// Where the screenshot tour wants copies of the exported files, so CI can open and check them.
    static var testExportDir: URL? {
        guard uiTesting, let dir = ProcessInfo.processInfo.environment["UITEST_EXPORT_DIR"], !dir.isEmpty else { return nil }
        return URL(fileURLWithPath: dir)
    }
}

/// Asks the main window to open the import or export screens (from menus, files opened with
/// Budget, or drops), so those can come from anywhere in the app.
@MainActor @Observable
final class AppRouter {
    static let shared = AppRouter()
    /// Files waiting to be read as receipts.
    var pendingImports: [URL] = []
    var showImportPicker = false
    var showExport = false
}

@main
struct BudgetApp: App {
    let container: ModelContainer

    init() {
        container = BudgetStore.open(inMemory: AppFlags.uiTesting)
        SyncCenter.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .fontDesign(.rounded)
                .foregroundStyle(Theme.ink)
                .tint(Theme.pink)
                .preferredColorScheme(.light)
                .onOpenURL { url in
                    guard url.isFileURL else { return }
                    AppRouter.shared.pendingImports.append(url)
                }
                #if targetEnvironment(macCatalyst)
                .onAppear(perform: MacWindow.configure)
                #endif
        }
        .modelContainer(container)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Import Receipts…") { AppRouter.shared.showImportPicker = true }
                    .keyboardShortcut("i", modifiers: .command)
                Button("Export Spreadsheet…") { AppRouter.shared.showExport = true }
                    .keyboardShortcut("e", modifiers: .command)
            }
        }
    }
}

#if targetEnvironment(macCatalyst)
import UIKit

enum MacWindow {
    /// A sensible window on the Mac: tall like the phone layout, never squashed smaller than it.
    static func configure() {
        for scene in UIApplication.shared.connectedScenes {
            guard let scene = scene as? UIWindowScene else { continue }
            scene.sizeRestrictions?.minimumSize = CGSize(width: 480, height: 720)
            scene.titlebar?.titleVisibility = .hidden
        }
    }
}
#endif
