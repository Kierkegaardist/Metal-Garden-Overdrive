# Metal Garden Overdrive — v0.4.0 Release Notes (Colossus Endgame Depth & Overdrive Records)

## Highlights

- **Brutalist Cathedral 12-Mesh Hero Kit (`MGOverdriveColossus_P`)**: Upgraded from 8 to **12 sculpted Blender/UE 5.0.3 hero Blueprints** (`CitadelTower`, `SummitBelfry`, `Flywheel`, `BoilerGantry` added; multi-tone poured/dark/mossy concrete slots, bolted leg flanges, taller double-cowled smokestacks with thicker plumes, horizontal boiler drums, and expanded Zone 3 Metal Garden industrial props — actor count cut from `435` down to `368`).
- **Full 41-Cue Directional 3D Audio Pass**: Verified live with **sound ON** — 280 m spatialized Breakwater bay projection for alternating foghorns, resonant iron bell + overtone tolls, distant thunder footfalls, groaning superstructure steel, steam valves, heavy Crown blast doors, and collapse screeches (`41/41` cues loaded, `attOk=1`, `wideAttOk=1`).
- **Post-Collapse Living Wreckage**: Surviving the Great Collapse settles the capsized Colossus into a walkable, half-submerged bay ruin (`-11°` pitch, `22°` roll) with dying embers, smoke, sparks, and coastal surf ambience until `F8` reset.
- **Interior Boiler-Core Shortcuts & Interactive Flywheels**: Breach 2 exterior hull grates (`boiler_grate_fore/aft`) with a charged coil-gun shot to unlock interior vertical steam-duct flanking routes and kinematic 6-spoke flywheel slingshots (`0` extra movers).
- **Persistent Campaign-Isolated Records, Medals & Splits**: Saves per-mode personal bests, S/A/B/C rank medals, system-dismantle splits, and Colossus variant clears (`standard` / `fortified` / `overclocked`) to `<SavedDir>/MGOverdrive_records.lua` — completely outside `SaveGames/save.sav` — across **The Stack**, **The Pit**, **The Breakwater**, and **The Colossus**.
- **Compact Toggleable HUD (`H`) & Diegetic Signposting**: Drives Metal Garden's native `PlayerHUD_C` (`Text_Autosave` status bar + `BossHealthbar` Colossus integrity / collapse countdown, toggleable anytime with `H`) plus underbelly ascent chevrons.
- **Water-Breach Grapple Physics & Multi-Run GC Stability Fix**:
  - Grappling hook now stays active while swimming (`MovementMode 4/5`), filters water surface planes out of casts, and launches cleanly out of the bay with upward breach lift, `steam` mist VFX, and 3D `waterSplash` audio.
  - All dynamically loaded assets (`112–125` UObjects) are rooted in `UGameInstance::ReferencedObjects` (`W.pin`), eliminating UE5 `FAudioDevice` garbage-collection crashes across multi-run sessions.
- **Locomotion, Scale & Cross-Mode Polish**:
  - Resolved the `hullRoot` idle-landing tangent kick (`1.1–1.2 cm` steady drift, `0` drops across `60 / 30 / 144 FPS`), upgraded Zone 1/3 vertical suspension cables to slender cylinders (`24` / `18 cm`) with fuller coastal footfall mist/dust rings, and added unified 3D audio + clear banners + damage-tracked records across The Stack, The Pit, and The Breakwater.
  - Cleaned up the main menu to 4 modes (**The Stack**, **The Pit**, **The Breakwater**, **The Colossus**); legacy `Overdrive The Dredger` remains preserved opt-in via `MG_LEGACY_DREDGER=1`.

## Verified Budgets & Checks

- **1,174 offline Lua 5.4 checks** (`163 + 1,011`): `0` failures.
- **Live Sound-ON Colossus M7/M8 (`m8FinalColossus`, `MG_SOUND=1`)**: `368` actors (`<= 450`), `28` moving roots (`<= 28`), `12/12` Blueprints (`0` proxies), `41/41` audio cues, `60 FPS: 16.67 ms`, `30 FPS: 33.33 ms`, `144 FPS cap: 11.78 ms avg / 14.62 ms max`, Living Wreckage + `MGOverdrive_records.lua` verified, `0` failures, real campaign save untouched.
- **Live 3-FPS Locomotion (`m8Loco04`)**: `hullRoot` drift `1.1–1.2 cm`, `bay_fore` `1.9 cm`, `drops=0`, `maxV=0`, leg & bell 3D grapples `0.0 cm` max local error across `60 / 30 / 144 FPS`.
- **Live Zero-Warp Continuous Beach-to-Summit Proofs**: knee-entry fore/aft (`m5Through`), **bell-pendulum boarding** (`m8Bell07`, `95.3 s`, `warpsAfterSpawn=0`), and **cap-triggered kneel boarding** (`m8Kneel08`, `92.5 s`, `warpsAfterSpawn=0`).
- **Live Cross-Mode & Regression Checks**: The Stack (`m8Stack01`), The Pit (`m8Pit04`, sound ON), The Breakwater (`m8Breakwater04`, sound ON), and opt-in legacy Dredger (`m8DredgerOptIn`, `MG_LEGACY_DREDGER=1`) — all `0` failures, `real save untouched`.

## Pending Human Verification

- Subjective human playtest with audio ON (3D audio mix, feel, HUD readability, stuck-case sweep).
- Online Steam achievement isolation check on a throwaway account / already-unlocked achievement.
