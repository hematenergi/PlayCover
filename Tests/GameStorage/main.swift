import Foundation

let files = FileManager.default
let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let game = try GameStorage("game.test", home: root)
let docs = game.documents
let drive = root.appendingPathComponent("External Drive")
let save = docs.appendingPathComponent("save")
let content = Data("original".utf8)
try files.createDirectory(at: drive, withIntermediateDirectories: true)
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
try verify(rollback.appendingPathComponent("save"), Data("new".utf8))
let other = try GameStorage("other", home: root)
reject { _ = try other.perform(.restore, folder: backup) { true } }
print("PASS: move, backup, disconnect, reconnect, local return, restore, rollback and guards")
