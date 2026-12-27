import Foundation

struct GameStorage {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
        init(_ message: String) { self.message = message }
    }

    enum Action: String, CaseIterable {
        case move = "Move Documents…"
        case backup = "Back Up Documents…"
        case restore = "Restore Backup to Mac…"
        case local = "Bring Documents Back to Mac"
        case reconnect = "Reconnect Moved Documents…"
    }

    let bundleID: String
    let documents: URL
    private let files = FileManager.default

    init(_ id: String, home: URL = FileManager.default.homeDirectoryForCurrentUser) throws {
        guard !id.isEmpty, id != ".", id != "..", !id.contains("/") else {
            throw Failure("Invalid game identifier.")
        }
        bundleID = id
        documents = home.appendingPathComponent("Library/Containers/\(id)/Data/Documents", isDirectory: false)
    }

    var linked: Bool { (try? files.destinationOfSymbolicLink(atPath: documents.path)) != nil }

    func checkLaunch() throws {
        if linked {
            guard files.isWritableFile(atPath: documents.path), isDirectory(documents) else {
                throw Failure("Game Documents unavailable. Reconnect the drive and retry.")
            }
        }
    }

    private func isDirectory(_ url: URL) -> Bool {
        var directory: ObjCBool = false
        return files.fileExists(atPath: url.path, isDirectory: &directory) && directory.boolValue
    }

    // Reject links and special files inside a game or a selected backup.
    private func inspect(_ source: URL, comparing copy: URL? = nil) throws {
        let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey]
        let values = try source.resourceValues(forKeys: keys)
        guard values.isSymbolicLink == false else { throw Failure("Nested links are unsupported.") }
        if values.isDirectory == true {
            let names = try files.contentsOfDirectory(atPath: source.path)
            if let copy {
                let copied = try files.contentsOfDirectory(atPath: copy.path)
                guard Set(names) == Set(copied) else { throw Failure("Folder verification failed.") }
            }
            for name in names {
                try autoreleasepool {
                    try inspect(source.appendingPathComponent(name), comparing: copy?.appendingPathComponent(name))
                }
            }
        } else if values.isRegularFile == true {
            if let copy, !files.contentsEqual(atPath: source.path, andPath: copy.path) {
                throw Failure("File verification failed.")
            }
        } else {
            throw Failure("Unsupported file in Documents.")
        }
    }

    private func verifiedCopy(_ source: URL, to target: URL) throws {
        guard isDirectory(source) else { throw Failure("No Documents directory found.") }
        let from = source.resolvingSymlinksInPath().standardizedFileURL.path
        let parent = target.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        var relationship = FileManager.URLRelationship.other
        try files.getRelationship(&relationship, ofDirectoryAt: source, toItemAt: target.deletingLastPathComponent())
        guard relationship == .other, parent != from, !parent.hasPrefix(from + "/") else {
            throw Failure("Choose a destination outside Documents.")
        }
        try inspect(source)
        try files.copyItem(at: source, to: target)
        try inspect(target)
        try inspect(source, comparing: target)
    }

    // Exchange on the container volume only. Keep the previous directory or link for recovery.
    private func exchange(_ staged: URL, idle: () -> Bool) throws {
        guard idle() else { throw Failure("Quit the game and try again.") }
        if !linked && !files.fileExists(atPath: documents.path) {
            try files.moveItem(at: staged, to: documents)
        } else if renamex_np(staged.path, documents.path, UInt32(RENAME_SWAP)) != 0 {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
    }

    func perform(_ action: Action, folder: URL?, idle: () -> Bool) throws -> URL {
        guard idle() else { throw Failure("Quit the game before changing storage.") }
        let parent = documents.deletingLastPathComponent()
        let staged = parent.appendingPathComponent("Previous-Documents-\(UUID().uuidString)")
        let source = documents.resolvingSymlinksInPath()
        switch action {
        case .move, .backup:
            guard let folder else { throw Failure("Select a destination folder.") }
            try checkLaunch()
            let location = folder.resolvingSymlinksInPath()
            guard location.path != source.path, !location.path.hasPrefix(source.path + "/") else {
                throw Failure("Choose a destination outside Documents.")
            }
            let package = location.appendingPathComponent("\(bundleID)-\(UUID().uuidString)")
            try files.createDirectory(at: package, withIntermediateDirectories: false)
            let target = package.appendingPathComponent("Documents")
            try verifiedCopy(source, to: target)
            guard idle() else { throw Failure("Game started during copy. Try again after quitting.") }
            try Data(bundleID.utf8).write(to: package.appendingPathComponent("GameID"), options: .atomic)
            if action == .backup { return package }
            guard files.isWritableFile(atPath: target.path) else { throw Failure("Drive is read-only.") }
            try files.createSymbolicLink(at: staged, withDestinationURL: target)
            try exchange(staged, idle: idle)
            return staged
        case .local:
            guard linked else { throw Failure("Documents are already local.") }
            try verifiedCopy(source, to: staged)
        case .restore, .reconnect:
            guard let folder else { throw Failure("Select a saved folder.") }
            let marker = folder.appendingPathComponent("GameID")
            let info = try marker.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard info.isRegularFile == true, info.fileSize == bundleID.utf8.count,
                  try Data(contentsOf: marker) == Data(bundleID.utf8) else {
                throw Failure("Choose a storage folder created for this game.")
            }
            let saved = folder.appendingPathComponent("Documents")
            if action == .restore {
                try verifiedCopy(saved, to: staged)
            } else {
                guard linked, !files.fileExists(atPath: documents.path),
                      isDirectory(saved), files.isWritableFile(atPath: saved.path) else {
                    throw Failure("Reconnect requires a missing linked drive and a writable copy.")
                }
                try inspect(saved)
                try files.createSymbolicLink(at: staged, withDestinationURL: saved)
            }
        }
        try exchange(staged, idle: idle)
        return files.fileExists(atPath: staged.path) ||
            (try? files.destinationOfSymbolicLink(atPath: staged.path)) != nil ? staged : documents
    }
}
