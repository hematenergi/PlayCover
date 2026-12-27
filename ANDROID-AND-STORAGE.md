# Android and game storage preview

This experimental branch adds two actions to the game context menu. Build the fork from source using PlayCover's normal development dependencies. The upstream PlayCover releases do not contain these changes.

## Play with Android

1. Install PlayTools for the game and quit the game. Use an Apple Silicon Mac running macOS 14 or newer.
2. Extract a [trusted Touch Bridge release](https://github.com/hematenergi/playcover-touch-bridge/releases/tag/v0.2.0). Connect one unlocked Android device with Chrome over USB. Authorize USB debugging and run Setup.command in the folder.
3. Right-click the game and select **Play with Android**. Select the extracted folder. PlayCover runs its Start.command with the game's bundle identifier. Only select a folder you trust. Allow Screen Recording if requested.
4. In Android Chrome tap Fullscreen. Right-click the same game in PlayCover and select **Stop Android Bridge** to end streaming. The game can remain open. Quit it before changing storage or launching a new session.

The helper runs as a separate process. The bridge owns USB forwarding, streaming and input. Ordinary launches retain PlayCover's native launch path. The Android path does not launch an alias or start LLDB. Switching games requires ending the previous session.

## Game Storage

Close the game first. Keep PlayCover open and leave the drive connected until verification finishes. Use a private drive with enough space for a full copy. Game data may contain account information. Only **Documents** is included. This is not a full app, Library or keychain backup.

| Action | Result |
| --- | --- |
| Move Documents | Creates a new game folder on the selected drive, compares file contents, then replaces Documents with a link. |
| Back Up Documents | Creates a verified copy with a GameID marker. Active data stays in place. |
| Restore Backup to Mac | Select a saved folder containing GameID and Documents. Copies it into the game container and switches to it. |
| Bring Documents Back to Mac | Copies the current linked data back into the game container. |
| Reconnect Moved Documents | Repairs a broken link using a matching saved folder. Selecting a backup here turns it into live data. |

A disconnected drive blocks launch. For a manually linked folder without GameID, reconnect the original drive at its original path. Do not fabricate a marker. Nested symbolic links and special files are rejected.

Previous folders or links are retained as Previous-Documents-* in the game container. Finder reveals the previous item after a switch. Verify the game and keep a separate backup before manually reclaiming space. A previous **link** points to data on another drive. Clearing the container can destroy local recovery copies. Interrupted jobs can leave partial copies. Do not treat a partial copy as a backup.

## Standalone checks

Run from the project root on macOS. Storage tests use synthetic saves under the temporary directory. Launcher tests use a local fixture without starting a game.

```sh
out=$(mktemp -d)
swiftc PlayCover/Model/GameStorage.swift Tests/GameStorage/main.swift -o "$out/storage" && "$out/storage"
swiftc PlayCover/Model/GameStorage.swift PlayCover/Model/AndroidLauncher.swift Tests/AndroidLauncher/main.swift -o "$out/android" && "$out/android"
```

To test a second volume, pass an existing writable folder as the first argument to the storage executable. For example, run `"$out/storage" "/Volumes/External Drive"`. The test creates a unique temporary directory inside the selected folder and removes its own fixtures on normal exit. It also covers a manually linked Documents directory without a GameID marker.
