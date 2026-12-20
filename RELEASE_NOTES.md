# Metal Garden Overdrive — v0.3.0 Release Notes (The Colossus)

## Highlights

- **New 5th Mode — Overdrive The Colossus**: A 168 m tall, 164 m long mechanical super-giant striding across the Breakwater horseshoe bay on 4 articulated 2-bone IK legs, carrying a 4-zone industrial fortress on its back.
- **Custom UE 5.0.3 + Blender IoStore Kit (`MGOverdriveColossus_P`)**: 8 modular hero meshes (foot pads, articulated legs, hull bays, rib arches, Cathedral Crown, swinging bell pendulum, hanging chains) with native Metal Garden seamless materials and 4 LODs.
- **4-Zone Fortress Traversal**: Board via leg ankle/knee crippling (Walking Mausoleum homage) or hanging undercarriage cargo hoists & swinging bell stirrups; climb through Zone 1 hanging catwalks, Zone 2 boiler cathedrals, Zone 3 dorsal fortress city, and Zone 4 twin switchback bell towers to the Crown Citadel.
- **Living Hazards & Garrison**: Seismic footfall shockwaves, sweeping Zone 3 crane arms, volumetric searchlights with overhead flak airbursts, deck-clearing steam purges, shootable cargo drops that crack hull plating and score friendly-fire kills, plus 5 defender archetypes tied to 2 destructible dorsal garrisons.
- **Non-Linear Dismantling & Exposed Crown Finale**: Destroy the Tracking Observatory, Cooling Furnaces, Garrison Hoists, and Drive Turbines in any order via grapple cover-rips, revolver retaining pins, or charged coil-gun piercing to list the hull, cripple stride speed, and shear open the Crown Citadel blast shutters.
- **The Great Collapse (Playable 45–55 s Escape)**: Detonating the Crown Core triggers 5 cascading structural failure beats as the giant lists sideways up to 32° and sinks into Breakwater bay. Sprint, grapple, and dive off onto the Breakwater beach, viaduct, or cliffs.
- **Replayable Configs, Telemetry & Instant Reset**: Press `F8` for a zero-leak instant reset or `Shift+F8` to cycle `standard`, `fortified` (`1.4x` HP), and `overclocked` (`1.18x` stride, `45 s` collapse). Every escape prints a full `RUN REPORT` in `UE4SS.log`.
- **Reversible Windows Installer**: Double-click `Install-With-Colossus.cmd` to install Lua scripts + `MGOverdriveColossus_P`, `Install.cmd` for Lua-only modes, or `Uninstall.cmd` to cleanly revert and back up.
- **Legacy Dredger Preserved**: `Overdrive The Dredger` remains intact as the 4th menu row.

## Verified Budgets & Checks

- **1,146 offline Lua 5.4 checks**: 0 failures.
- **Live UE5 verification (`colossusM7_01`)**: `447` actors (`<= 450`), `28` moving roots (`<= 28`), `8/8` Blueprints (`0` proxies), `0` failures, real campaign save untouched.
- **Performance lock**: `60 FPS` (`16.67 ms` avg / `16.67 ms` max), `30 FPS` (`33.33 ms` avg / `33.34 ms` max), `144 FPS` cap (`13.43 ms` avg / `16.00 ms` max).

## Pending Human Verification Before Public Tag

- Live manual playtest with sound ON (3D audio mix & attenuation over 200 m).
- Online Steam achievement isolation check on a throwaway account / already-unlocked achievement.
