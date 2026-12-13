# Windows x64 playtest

This build packages Godot, the game and its local village server. Players do
not need Godot or Go installed. Each PC runs its own save. A shared game
across PCs requires a separate private hosting and character ownership
milestone. The current server listens only on the same computer.

## Play

1. Extract the **entire** ZIP into a folder you can write to. The development
   build is unsigned. Use a build you trust and check its published SHA-256
   when available.
2. Close an older local village with Ctrl+C in its console after leaving the game.
   Run **Play Bellwater.cmd** from the new folder. Leave its console open while
   you play. Choose Bellwater 1 and enter a name. Use that name to
   resume the same character or pick a fresh name to start over. Leave the
   guide checked for a short introduction. Press **H** to replay it.
3. Press **J** to accept the first quest. Click a resource and wait for
   your character to finish the action. Press **B** to open the workshop,
   reed sprite challenge and shared ferry bell. See the [controls](../client/README.md).
4. Exit the game and press Ctrl+C in the local server window. With the
   server stopped, back up `%LOCALAPPDATA%\Bellwater\village.db` before
   upgrading. Keep saves outside the extracted game folder.

### Switching versions

The **Read me.txt** file identifies your build. Packages with **StartVillage.exe**
wait for their own village to start before opening the game. If an older server
is using port 18787, close that server and retry. The launcher leaves that
server and its players alone.

When a save already exists, the launcher asks the server to verify and copy
it to `%LOCALAPPDATA%\Bellwater\before-<revision>.db` before opening it for the
first time with that revision. It never replaces that copy. Keep a separate
[offline backup](../README.md#copy-and-restore-a-local-village) for later
progress. An older build may be unable to read an upgraded save.

### Two local characters

To test two people on one machine, start the first game as above. Open
PowerShell in the extracted Bellwater folder and run a second character.

```powershell
.\Bellwater.exe -- --name=Oak --url=ws://127.0.0.1:18787/ws
```

Names select existing local saves. No port forwarding or remote hosting is
part of this playtest. Development databases in the source checkout remain
separate from packaged saves.

## Build from source

Use Windows x64, PowerShell 7, Git, Go 1.26 or newer, and the official
[Godot 4.8 stable editor and standard export templates](https://godotengine.org/download/archive/4.8-stable/).
Use the console executable for builds. Install the export templates through
Godot, or pass the extracted `templates/windows_release_x86_64.exe` as
`-Template`. Run the following from the repository root.

```powershell
./tools/PackageWindows.ps1 -Godot godot -OutputDirectory "$HOME/Downloads/Bellwater"
```

The script reads the current commit by default. Pass `-Revision` to build a
specific commit. It imports a fresh archive, creates the game pack,
checks the runtime hash and adds the matching Go server with trimmed paths.
The [engine notices](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html)
are fetched from the Godot release tag and verified. For offline builds
with cached Go modules, pass `-NoticeDirectory` containing matching
`GODOT_LICENSE.txt` and `GODOT_COPYRIGHT.txt`. No editor cache, user settings,
local SDK, save files or Git history are packaged.

Extract a new build, start the village and check movement, gathering,
quest completion, reconnect and a second character before distributing it.
The build command creates a local ZIP and prints the SHA-256 digest. It
does not upload a release or change network settings.
