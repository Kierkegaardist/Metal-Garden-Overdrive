# Metal Garden Overdrive

**[Download Metal Garden Overdrive v0.7.1 (The Scrape)](https://github.com/Kierkegaardist/Metal-Garden-Overdrive/releases/download/v0.7.1/Metal-Garden-Overdrive.zip)** · [All releases](https://github.com/Kierkegaardist/Metal-Garden-Overdrive/releases) · [Release notes](RELEASE_NOTES.md) · [Report a bug](https://github.com/Kierkegaardist/Metal-Garden-Overdrive/issues)

![The Scrape wakes, crosses Breakwater bay in a storm and goes down](docs/trailer.gif)

Overdrive adds one challenge to the main menu of [Metal Garden](https://store.steampowered.com/app/3539440/): **The Scrape**, a walking brutalist-cathedral super-giant striding across Breakwater bay through an escalating coastal storm. It is asleep on its knees when you find it. Stay out of its lantern beam, grapple onto it from the surf, cripple its legs or ride the swinging bell pendulum to board, breach the boiler shortcuts, set off deck ordnance, fight the **Iron Warden** on its back, dismantle its four fortress systems in any order, detonate the Crown Citadel and escape **The Great Collapse** before it goes down.

| Menu entry | What to expect |
| --- | --- |
| **Overdrive The Scrape** | The full fight: defenders, the Iron Warden, the Bow Eye, the Great Bell, dismantling and the Great Collapse. |
| **Overdrive The Scrape (Impervious)** | The same giant on the same bay with the fighting switched off. Nothing attacks you and nothing on it can be hurt. Watch it walk, grapple on, climb it and ride it. Press **K** to make it kneel. |

**Honest status:** the boss attacks were rebuilt so that what you see is what hits you, and the ship's walls, pipes and gaps are solid where they look solid. It has passed automated runs in the real game, but nobody has playtested this version yet, so the balance is a guess. If you just want to enjoy the giant, play the Impervious version.

## Install

You need the Windows Steam game, Windows PowerShell 5.1 and internet access for the first loader download. You do not need Unreal Editor or a separate mod manager.

1. Close Metal Garden. Back up your campaign saves before trying the mod.
2. Download **Metal-Garden-Overdrive.zip** above. Right-click it and choose **Extract All**.
3. Double-click **Install.cmd**. It installs the scripts and the reversible `MGOverdriveColossus_P` package that holds The Scrape's custom meshes into `~mods`. If prompted, select the folder containing **MetalGarden.exe**. Steam's **Manage → Browse local files** opens that folder.
4. Start the game normally through Steam and choose **Overdrive The Scrape** or **Overdrive The Scrape (Impervious)**.

Keep the extracted folder for removal. The scripts are unsigned and readable. Review [Setup.ps1](Setup.ps1) before running if you want to inspect the changes.

## First run

| Action | Default input |
| --- | --- |
| Sprint / jump | Left Shift / Space |
| Slide | C or Ctrl |
| Dash | Left Alt or Mouse 4 |
| Melee | Mouse 5 |
| Grapple (works from land, air, or swimming) | Hold middle mouse, release to let go |
| Toggle compact Overdrive HUD | H |
| Cycle mutator (`none` / `tempest` / `lowgrav` / `glass` / `titan`) | M |
| Toggle boss music (`Lesser_Titanomachy`) | N |
| Kinetic Grapple-Slam (dive shockwave) | Slide + Melee airborne (or Slide while falling fast) |
| Reset to checkpoint / cycle variant (`standard` / `fortified` / `overclocked`) | F8 / Shift + F8 |
| Toggle the kneel (practice / photo mode) | K |
| Return to the main menu | F7 |

**One button does it all, and where you look decides what it does.** The crosshair turns amber when the hook will catch.

- **Look at the hook** and the line hauls you in. On a wall you hang there. On a floor it lands you.
- **Look away** and the line holds its length, so you swing. Let go while you still have speed.
- **Pull back** while you face the hook to let line out.
- **Hold forward** at a wall just under its edge and you go over the top.
- **Jump** to spring off the line.

A near miss still catches, and so does pressing a moment too early. You can also grapple out of the water onto coastal ledges or The Scrape's limbs.

The pistol works as a six-shot revolver. The two-shell shotgun fires a wide horizontal spread. From either upper stair landing, aim down the sights at the glowing band on the Summit Bell and fire to ring it. Only the bell responds beyond normal shotgun range. In the sniper slot, hold fire to charge the coil gun and release to pierce armor, enemies, or exterior boiler hull grates.

## Saves, records, and compatibility

Overdrive arms its campaign guard on entry to a challenge. It redirects campaign slot writes, suppresses achievement progress during the run and restores campaign state on return. Personal bests, S/A/B/C medals and dismantle splits persist to a separate mod-only file (`<SavedDir>\MGOverdrive_records.lua`) completely outside `SaveGames\save.sav`. Options you change can persist. Use **F7** to leave cleanly. Keep a backup in case of crashes, game updates or conflicts with other mods.

This is an unofficial release. The Scrape and its custom package (`MGOverdriveColossus_P`) were verified in the Windows game on disposable profiles (including sound-ON 41-cue 3D audio verification, 30/60/144 FPS performance, zero-warp bell & kneel boarding proofs, Living Wreckage, records isolation, F8 resets, and save isolation). Subjective 3D audio mix balance, online Steam achievement behavior, and compatibility with other mods remain to be human-playtested. See [COLOSSUS.md](COLOSSUS.md) (The Scrape's internal name is still Colossus) and [RELEASE_NOTES.md](RELEASE_NOTES.md) for technical details.

## Update or remove

- **Update** by closing the game and running **Install.cmd** from a freshly extracted release. The previous managed mod is backed up.
- **Remove** by closing the game and running **Uninstall.cmd**. It moves the managed mod out of the active folder. If setup installed the loader and finds no extra mods or changes to its mod list or proxy, it moves the loader out too. Existing shared loaders stay in place.
- Backups are under `MetalGarden\Binaries\Win64\Overdrive-Backups` inside the game folder. Setup does not replace game packages or edit your saves.

## If something goes wrong

**No menu entries?** Check that the installer finished and look under `MetalGarden\Binaries\Win64\ue4ss\Mods\MGOverdrive\Scripts` for `main.lua`. If you already use UE4SS, check your loader version and whether `mods.txt` disables MGOverdrive. This project targets [UE4SS 4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0). Setup downloads the official archive on clean installations and verifies its SHA-256 before extraction.

**Existing manual installation or proxy conflict?** Setup stops if it finds an unmanaged MGOverdrive folder or a partial loader. Back up your mods and resolve the conflict first. Do not overwrite another mod's DLL.

**Wrong Steam library or offline install?** From the extracted folder, supply the game path and optionally the original UE4SS release ZIP.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Setup.ps1 -WithColossus -Game "D:\SteamLibrary\steamapps\common\Metal Garden" -LoaderZip ".\UE4SS_v4.0.0.zip"
```

For bug reports, include what you did, the game and mod versions, and relevant lines from `ue4ss\UE4SS.log`. Remove personal paths before posting.

## Development

Lua sources live in [MGOverdrive/Scripts](mods/ue4ss/MGOverdrive/Scripts). Run the offline checks from the repository root with Python and Lupa installed.

```sh
python tools/tests/run_lua_tests.py
python tools/tests/run_course_tests.py
```

These checks use simulated game objects. They cannot establish in-game compatibility. The [Colossus](Colossus) folder holds The Scrape's cooked UE 5.0.3 IoStore package. The game and UE4SS are separate projects belonging to their respective authors.

### Playtest maps

The scripts still contain the development test maps: The Stack, The Pit, The Breakwater and the old Dredger prototype. They are hidden from the menu. Launch the game with `MG_PLAYTEST=1` in the environment to show the first three, and `MG_LEGACY_DREDGER=1` for the Dredger. The Stack's lift workshop is installed with `Setup.ps1 -WithLift`.
