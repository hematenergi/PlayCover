import Foundation

enum AndroidLauncher {
    static func process(folder: URL, game: String) throws -> Process {
        let command = folder.appendingPathComponent("Start.command")
        let files = FileManager.default
        guard files.isExecutableFile(atPath: command.path),
              files.fileExists(atPath: folder.appendingPathComponent("launcher.py").path),
              files.fileExists(atPath: folder.appendingPathComponent("host.py").path) else {
            throw GameStorage.Failure("Select the extracted PlayCover Touch Bridge folder (v0.2 or newer).")
        }
        let task = Process()
        task.currentDirectoryURL = folder
        task.executableURL = command
        task.arguments = ["--game", game]
        task.standardInput = FileHandle.nullDevice
        return task
    }
}
