import Foundation

let files = FileManager.default
let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let game = try GameStorage("game.test", home: root)
let docs = game.documents
// Optional destination lets this test cover a second physical volume.
let volume = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0) } ?? root
let drive = volume.appendingPathComponent("Storage Test " + UUID().uuidString)
let save = docs.appendingPathComponent("save")
let content = Data("original".utf8)
try files.createDirectory(at: root, withIntermediateDirectories: true)
try files.createDirectory(at: drive, withIntermediateDirectories: false)
defer { try? files.removeItem(at: drive) }
defer { try? files.removeItem(at: root) }

func reject(_ operation: () throws -> Void) {
    do {
        try operation()
        fatalError("Unexpected success")
    } catch { }
}

func verify(_ file: URL, _ data: Data) throws {
    let read = try Data(contentsOf: file)
    precondition(read == data)
}

try game.checkLaunch()
try files.createDirectory(at: docs, withIntermediateDirectories: true)
try content.write(to: save)
let nested = docs.appendingPathComponent("Saved Games/槽位")
try files.createDirectory(at: nested, withIntermediateDirectories: true)
let payload = Data((0..<65536).map { UInt8(truncatingIfNeeded: $0) })
try payload.write(to: nested.appendingPathComponent(".slot"))
reject { _ = try game.perform(.move, folder: drive) { false } }
reject { _ = try game.perform(.move, folder: docs) { true } }
let link = docs.appendingPathComponent("external-link")
try files.createSymbolicLink(at: link, withDestinationURL: drive)
reject { _ = try game.perform(.backup, folder: drive) { true } }
try files.removeItem(at: link)
var checks = 0
reject {
    _ = try game.perform(.move, folder: drive) {
        checks += 1
        return checks == 1
    }
}
precondition(!game.linked)
try verify(save, content)
let backup = try game.perform(.backup, folder: drive) { true }
try Data("new".utf8).write(to: save)
let previous = try game.perform(.move, folder: drive) { true }
try verify(previous.appendingPathComponent("save"), Data("new".utf8))
precondition(game.linked)
try game.checkLaunch()
let moved = docs.resolvingSymlinksInPath().deletingLastPathComponent()
let renamed = drive.appendingPathComponent("renamed")
try files.moveItem(at: moved, to: renamed)
reject { try game.checkLaunch() }
reject { _ = try game.perform(.restore, folder: root) { true } }
_ = try game.perform(.reconnect, folder: renamed) { true }
try game.checkLaunch()
try verify(save, Data("new".utf8))
_ = try game.perform(.local, folder: nil) { true }
precondition(!game.linked)
let rollback = try game.perform(.restore, folder: backup) { true }
try verify(save, content)
try verify(nested.appendingPathComponent(".slot"), payload)
try verify(rollback.appendingPathComponent("save"), Data("new".utf8))
let other = try GameStorage("other", home: root)
reject { _ = try other.perform(.restore, folder: backup) { true } }
// Existing manual links have no GameID marker. Moving home must preserve the source.
let legacy = try GameStorage("legacy.game", home: root)
let manual = drive.appendingPathComponent("Manual Documents")
try files.createDirectory(at: manual, withIntermediateDirectories: false)
try files.createDirectory(at: legacy.documents.deletingLastPathComponent(), withIntermediateDirectories: true)
try content.write(to: manual.appendingPathComponent("save"))
try files.createSymbolicLink(at: legacy.documents, withDestinationURL: manual)
try legacy.checkLaunch()
let oldLink = try legacy.perform(.local, folder: nil) { true }
precondition(!legacy.linked)
try verify(legacy.documents.appendingPathComponent("save"), content)
try verify(oldLink.appendingPathComponent("save"), content)
try verify(manual.appendingPathComponent("save"), content)
print("PASS: manual symlink migration with original retained")
print("PASS: move, backup, disconnect, reconnect, local return, restore, rollback and guards")
