import Foundation

let files = FileManager.default
let root = files.temporaryDirectory.appendingPathComponent("Bridge Test " + UUID().uuidString)
try files.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? files.removeItem(at: root) }
let game = "com.example.test; echo unexpected"
do {
    _ = try AndroidLauncher.process(folder: root, game: game)
    fatalError("Accepted a missing bridge")
} catch { }
for file in ["host.py", "launcher.py"] {
    try Data().write(to: root.appendingPathComponent(file))
}
let script = root.appendingPathComponent("Start.command")
try Data("#!/bin/sh\nprintf '%s\\n' \"$@\" > received\n".utf8).write(to: script)
try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
let task = try AndroidLauncher.process(folder: root, game: game)
try task.run()
task.waitUntilExit()
let received = try String(contentsOf: root.appendingPathComponent("received"), encoding: .utf8)
precondition(received == "--game\n" + game + "\n")
print("PASS: missing bridge, spaced path, exact game argument and no shell expansion")
