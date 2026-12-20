# Metal Garden Overdrive

**[Download Metal Garden Overdrive v0.3.0 (The Colossus)](https://github.com/Kierkegaardist/Metal-Garden-Overdrive/releases/download/v0.3.0/Metal-Garden-Overdrive.zip)** · [All releases](https://github.com/Kierkegaardist/Metal-Garden-Overdrive/releases) · [Release notes](RELEASE_NOTES.md) · [Report a bug](https://github.com/Kierkegaardist/Metal-Garden-Overdrive/issues)

Turn a sprint into a slide, hook the beam above you, then let go at the bottom of the swing to launch across the gap. Overdrive adds five standalone challenge modes to the main menu of [Metal Garden](https://store.steampowered.com/app/3539440/) — from **The Stack** parkour course up to **The Colossus**, a 168 m walking mechanical super-giant striding across the Breakwater bay. Start with **The Stack** to learn the grapple.

| Mode | What to expect |
| --- | --- |
| **The Stack** | A vertical parkour course with checkpoints, low gates, wall runs and combat encounters. |
| **The Pit** | A compact arena. Chain kills, spend your dash to get clear, and watch for the next wave. |
| **The Breakwater** | Fight packs along the chapter two coast. Slide through runners and use the terrain to break a gunner's line of sight. |
| **The Dredger** | Legacy 80 m coastal boss prototype with grappling, dismantling, defenders, and collapse escape. |
| **The Colossus** | A 168 m walking mechanical super-giant striding across Breakwater bay. Board its moving legs, climb 4 fortress zones, dismantle its systems in any order, detonate the Crown Citadel, and escape **The Great Collapse** onto the Breakwater coast. |

## Install

You need the Windows Steam game, Windows PowerShell 5.1 and internet access for the first loader download. You do not need Unreal Editor or a separate mod manager.

1. Close Metal Garden. Back up your campaign saves before trying the beta.
2. Download **Metal-Garden-Overdrive.zip** above. Right-click it and choose **Extract All**.
3. Double-click **Install-With-Colossus.cmd** for the full Colossus experience (installs the reversible `MGOverdriveColossus_P` IoStore pak into `~mods`), **Install-With-Lift.cmd** for the Stack lift workshop, or **Install.cmd** for the Lua-only modes. If prompted, select the folder containing **MetalGarden.exe**. Steam's **Manage → Browse local files** opens that folder.
4. Start the game normally through Steam. Choose **Overdrive The Colossus**, **Overdrive The Dredger**, **Overdrive The Stack**, **Overdrive The Pit**, or **Overdrive The Breakwater**.

Keep the extracted folder for removal. The scripts are unsigned and readable. Review [Setup.ps1](Setup.ps1) before running if you want to inspect the changes.

## Ride the new lift

With the workshop installed, enter **Overdrive The Stack** and turn right on the starting platform. Walk onto the steel deck during its two-second stop. It takes four seconds to climb nine metres. Jump near the top or ride it back down. If you miss it, press **F8** to reset the deck and your checkpoint.

The workshop adds a moving platform beside the existing course. You can switch back by running **Install.cmd** with the game closed. Use the uninstaller from this release so it can also remove the three lift files under `MetalGarden\Content\Paks\~mods`.

## First run

| Action | Default input |
| --- | --- |
| Sprint / jump | Left Shift / Space |
| Slide | C or Ctrl |
| Dash | Left Alt or Mouse 4 |
| Melee | Mouse 5 |
| Grapple | Hold middle mouse, release to let go |
| Reset to checkpoint / cycle Colossus or Dredger config | F8 / Shift + F8 |
| Toggle Colossus kneel (practice / photo mode) | K |
| Return to the main menu | F7 |

**One button controls both grapple styles.** Face the anchor and move toward it to reel in. For a swing, look along the arc and strafe. Release while you still have speed. On The Stack, try the overhead beam just beyond the starting platform.

The pistol works as a six-shot revolver. The two-shell shotgun fires a wide horizontal spread. In the sniper slot, hold fire to charge the coil gun and release to shoot through a line of enemies. Cover stops the shot.

## Saves and compatibility

Overdrive arms its campaign guard on entry to a challenge. It redirects campaign slot writes, suppresses achievement progress during the run and restores campaign state on return. Options you change can persist. Use **F7** to leave cleanly. Keep a backup in case of crashes, game updates or conflicts with other mods.

This is an unofficial release. The modes, lift workshop, and Colossus (`MGOverdriveColossus_P`) were verified in the Windows game with Steam and audio disabled (`-nosteam -nosound`), including 30/60/144 FPS performance, traversal, dismantling, Great Collapse escape, F8 resets, and save isolation. Live 3D audio mix, online Steam achievement behavior, and compatibility with other mods remain unverified. See [COLOSSUS.md](COLOSSUS.md), [DREDGER.md](DREDGER.md), and [RELEASE_NOTES.md](RELEASE_NOTES.md) for technical details.

## Update or remove

- **Update** by closing the game and running **Install.cmd** from a freshly extracted release. The previous managed mod is backed up.
- **Remove** by closing the game and running **Uninstall.cmd**. It moves the managed mod out of the active folder. If setup installed the loader and finds no extra mods or changes to its mod list or proxy, it moves the loader out too. Existing shared loaders stay in place.
- Backups are under `MetalGarden\Binaries\Win64\Overdrive-Backups` inside the game folder. Setup does not replace game packages or edit your saves.

## If something goes wrong

**No menu entries?** Check that the installer finished and look under `MetalGarden\Binaries\Win64\ue4ss\Mods\MGOverdrive\Scripts` for `main.lua`. If you already use UE4SS, check your loader version and whether `mods.txt` disables MGOverdrive. This project targets [UE4SS 4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0). Setup downloads the official archive on clean installations and verifies its SHA-256 before extraction.

**Existing manual installation or proxy conflict?** Setup stops if it finds an unmanaged MGOverdrive folder or a partial loader. Back up your mods and resolve the conflict first. Do not overwrite another mod's DLL.

**Wrong Steam library or offline install?** From the extracted folder, supply the game path and optionally the original UE4SS release ZIP.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Setup.ps1 -Game "D:\SteamLibrary\steamapps\common\Metal Garden" -LoaderZip ".\UE4SS_v4.0.0.zip"
```

For bug reports, include the mode, what you did, the game and mod versions, and relevant lines from `ue4ss\UE4SS.log`. Remove personal paths before posting.

## Development

Lua sources live in [MGOverdrive/Scripts](mods/ue4ss/MGOverdrive/Scripts). Run the offline checks from the repository root with Python and Lupa installed.

```sh
python tools/tests/run_lua_tests.py
python tools/tests/run_course_tests.py
```

These checks use simulated game objects. They cannot establish in-game compatibility. The [Lift](Lift) folder holds the original cooked deck, materials and Blueprint. [lift.lua](mods/ue4ss/MGOverdrive/Scripts/lift.lua) controls motion. The game and UE4SS are separate projects belonging to their respective authors.
