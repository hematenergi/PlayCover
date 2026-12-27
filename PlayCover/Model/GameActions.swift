import AppKit
import Combine

@MainActor
final class GameActions: ObservableObject {
    static let shared = GameActions()
    @Published private(set) var activeGame: String?
    @Published private(set) var workingGame: String?
    var busy: Bool { workingGame != nil }
    private var bridge: Process?

    private init() {
        NotificationCenter.default.addObserver(self, selector: #selector(stop),
                                               name: NSApplication.willTerminateNotification, object: nil)
    }

    @objc func stop() {
        if let bridge, bridge.isRunning { bridge.terminate() }
    }

    private func chooseFolder(_ message: String, prompt: String) -> URL? {
        let panel = NSOpenPanel()
        panel.message = message
        panel.prompt = prompt
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    func android(_ app: PlayApp) async {
        guard !busy, bridge == nil, !app.isStarting else { return }
        guard let folder = chooseFolder(
            "Select your trusted Touch Bridge folder. This runs Start.command for \(app.name). Run Setup.command first.",
            prompt: "Run Bridge") else { return }
        workingGame = app.info.bundleIdentifier
        defer { workingGame = nil }
        await app.launch(androidFolder: folder)
    }

    func start(_ folder: URL, game: String) throws {
        guard bridge == nil else { throw GameStorage.Failure("Stop the active Android session first.") }
        let process = try AndroidLauncher.process(folder: folder, game: game)
        process.terminationHandler = { task in
            Task { @MainActor in
                guard self.bridge === task else { return }
                self.bridge = nil
                self.activeGame = nil
                if task.terminationStatus != 0 && task.terminationReason == .exit {
                    Log.shared.error(GameStorage.Failure(
                        "Bridge exited. Quit the game, check USB and run Setup.command in the selected folder."))
                }
            }
        }
        try process.run()
        bridge = process
        activeGame = game
    }

    func storage(_ action: GameStorage.Action, app: PlayApp) async {
        let id = app.info.bundleIdentifier
        guard !busy, !app.isStarting, activeGame != id else { return }
        workingGame = app.info.bundleIdentifier
        defer { workingGame = nil }
        var folder: URL?
        if action != .local {
            let input = action == .restore || action == .reconnect
            let message = input ? "Choose the saved game folder containing GameID and Documents."
                                : "Choose a private folder with enough space. Game saves may include account data."
            guard let choice = chooseFolder(message, prompt: "Choose") else { return }
            folder = choice
        }
        let confirm = NSAlert()
        confirm.messageText = "\(app.name) — \(action.rawValue)"
        confirm.informativeText = "Quit the game and keep it closed until verification finishes. " +
            "Only Documents is included. Previous data stays on disk until you remove it."
        confirm.addButton(withTitle: "Continue")
        confirm.addButton(withTitle: "Cancel")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }
        do {
            let storage = try GameStorage(id)
            let result = try await Task.detached(priority: .utility) { [folder] in
                try storage.perform(action, folder: folder) {
                    NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
                }
            }.value
            NSWorkspace.shared.activateFileViewerSelecting([result])
            let label: String
            if action == .backup {
                label = "Verified backup"
            } else if result == storage.documents {
                label = "Restored Documents"
            } else {
                label = "Previous folder or link retained. Verify the game before removing it"
            }
            Log.shared.msg("\(label): \(result.path)")
        } catch {
            Log.shared.error(error)
        }
    }
}
