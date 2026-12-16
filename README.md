# ClassicGL

Official Windows x64 and native macOS preview player downloads. A verified downloadable game package requires no compiler, MSYS2, Homebrew or GitHub account.

## Latest development preview (Society, singleplayer and multiplayer)

- [Preview releases and downloads](https://github.com/antfeeber/ClassicGL-Players/releases/tag/multiplayer-test)
- [Online setup / updater](https://github.com/antfeeber/ClassicGL-Players/releases/download/multiplayer-test/ClassicGL-Setup.zip)
- [Launcher files (ZIP)](https://github.com/antfeeber/ClassicGL-Players/archive/refs/heads/main.zip)

For a new player, download the full `ClassicGL-Windows-x64.zip` from the preview release once available, extract to a new writable folder and open `PLAY.bat`. Alternatively use online setup and run its `PLAY.bat` to download the most recent verified preview. The preview download advances only after the private build and package checks pass; experimental features may still require gameplay testing. All multiplayer participants should use the same preview version.

### Update a previously installed version

1. Close ClassicGL completely and make a backup of your old player folder.
2. Download the launcher files or the updated online setup ZIP. Extract to a **separate** folder, not on top of your installed game.
3. Run `UPDATE_EXISTING.bat`, then select the **root folder** of your old installation (the folder with PLAY.bat, build or versions).
4. After the update completes, always open the root `PLAY.bat` in that original folder.

The updater recognizes older standalone installations and preview version folders, recovers a missing or invalid installed-version pointer, verifies the downloaded package and checks that it can start before switching versions. It copies the active installation's data, including saved worlds, custom assets, settings, and Society checkpoints, without overwriting original saves. Old versions remain available on disk. If downloading or validation fails, the previous game remains playable. Do not extract a full game ZIP over an existing folder, since that could replace its version pointer.

## macOS preview — Apple Silicon and Intel

Native builds are prepared separately for the two Mac architectures. The links below become available after the first successful native build and package verification; an absent download means that architecture has not yet been published.

| Mac type (Apple menu → About This Mac) | Download |
| --- | --- |
| Apple M-series chip | [ClassicGL-Mac-Apple-Silicon.zip](https://github.com/antfeeber/ClassicGL-Players/releases/download/mac-crossplay-test/ClassicGL-Mac-Apple-Silicon.zip) |
| Intel processor | [ClassicGL-Mac-Intel.zip](https://github.com/antfeeber/ClassicGL-Players/releases/download/mac-crossplay-test/ClassicGL-Mac-Intel.zip) |

[Mac preview releases](https://github.com/antfeeber/ClassicGL-Players/releases/tag/mac-crossplay-test) (available after the first successful publication).

Extract the correct ZIP and open **ClassicGL.app** in Finder. These preview apps are ad-hoc signed, not Apple Developer ID notarized, so macOS may warn about them. Do not disable security protections. The app stores worlds and settings in `~/Library/Application Support/ClassicGL`; the Mac updater offers verified newer apps alongside the current app and leaves the old app and game data intact.

Mac builds use the same core simulation, physics and multiplayer protocol as the Windows preview. Use matching source revisions for multiplayer; real cross-device gameplay and older macOS compatibility still require hardware testing. The Windows WebView2 interactive browser/display is not available on Mac; asset imports use Finder.

## Previous stable download

[ClassicGL-Windows-x64.zip (stable release)](https://github.com/antfeeber/ClassicGL-Players/releases/latest/download/ClassicGL-Windows-x64.zip)

This repository distributes player launchers and verified game packages; the developer source remains private.
