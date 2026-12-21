# Metal Garden Overdrive — v0.5.0 Release Notes (M9 Colossus Boss & Combat Escalation)

## Highlights

- **Escalating Coastal Storm, Skybox Lightning & Dynamic Boss Music (`colossus_atmosphere.lua`)**:
  - Dynamically shifts Breakwater's `DirectionalLight`, `SkyLight`, `ExponentialHeightFog`, furnace glow contrast, `BP_DistantStorm`, and real skybox lightning bolts (`BP_LightingStrikeArea_C`) + delayed 3D thunder across 5 dramatic encounter phases: **Hunt → Squall → Tempest → Great Collapse → serene Living Wreckage**, restoring stock lighting cleanly on reset and exit.
  - Adds Metal Garden's stock boss soundtrack (`Lesser_Titanomachy_Part_1` → `Part_2` + `Storm_Cue`, **44/44** preloaded & GC-pinned audio cues), toggleable anytime with **`N`**.
- **The Iron Warden — `BP_MechaBoss` Guardian Encounter (`colossus_warden.lua`)**:
  - Preloads and deploys Metal Garden's multi-part **`BP_MechaBoss`** onto the Zone 3 Fore Crane Yard (`0` extra moving roots, `0.0 cm` drift via native `hullRoot` attachment, completely clear of M4/M8 boarding routes) once 2/4 fortress systems fall — or immediately under the **`titan`** mutator.
  - Routes Overdrive's Revolver, Horizontal Shotgun, Charged Coil Gun (passing exact `Hit Component` for native missile-pod/melee-box breaks & hit-flashes), volatile ordnance blasts, and Kinetic Grapple-Slams directly into the Warden.
  - Felling the Warden triggers an **Overdrive Surge** (full `100` HP heal, full ammo refill, `2.8 s` Colossus stagger, and `-25%` Crown Core HP).
- **Visceral Grapple-Combat Verbs & Airborne Coil Overcharge (`grapple.lua`, `main.lua`, `arsenal.lua`)**:
  - **Kinetic Grapple-Slam**: Dive-slam airborne (`Slide + Melee` after a swing/steam-jet/vault, or `Slide` while falling fast) for a `9.5 m` radial shockwave launching defenders off the Colossus, detonating ordnance, cracking hull plates, shattering pins/covers/leg locks, and refreshing dash.
  - **Kinetic Reel-Kick & Momentum Siphon**: Reeling into defenders delivers a blunt `75` dmg impact launch, rips Shieldbearer riot shields off on contact, refreshes dash, and restores `+15` HP on aerial kick kills.
  - **Airborne / Mid-Swing Coil Overcharge**: Charging the Coil Gun while airborne or mid-grapple charges **35% faster** and deals **+25% Overdrive bonus damage** with an electric `blast` crack.
- **Interactive Volatile Deck Ordnance (`colossus_hazards.lua`)**:
  - Added **6** hull-attached cylindrical furnace fuel canisters (`0` extra movers) across Zone 3 yards, ruins, and quays — shoot or grapple-yank them for `14.5 m` chain detonations that wipe squads, crack adjacent hull plating, blow open armor covers/pins, and blast the Iron Warden.
- **5 Toggleable Colossus Mutators & Tactical HUD Callouts (`colossus.lua`, `hud.lua`)**:
  - Press **`M`** anytime in Colossus mode to cycle mutators: **`none`**, **`tempest`** (full coastal lightning storm from second 0), **`lowgrav`** (`0.62x` gravity for huge aerial arcs), **`glass`** (`2.0x` damage dealt & taken), and **`titan`** (immediate Iron Warden deployment + faster stride & storm).
  - Compact `H`-toggleable HUD now displays active mutator badges, live Iron Warden integrity (`WARDEN %`), and 3-second tactical callout banners (`LEG CRIPPLED`, `IRON WARDEN DEPLOYED`, `KINETIC SLAM xN!`, `CROWN CITADEL EXPOSED`), all logged cleanly in `RUN REPORT`.

## Verified Budgets & Checks

- **1,190 offline Lua 5.4 checks** (`163 + 1,027`): `0` failures.
- **Live Sound-ON M9 Verification (`m9Verify05`, `MG_SOUND=1`)**: `12/12` Blueprints (`0` proxies), `374` actors (`<= 450`), `28` moving roots (`<= 28`), `44/44` audio cues (`attOk=1`, `wideAttOk=1`, `missing=none`), coastal storm + real skybox lightning (`shots/m9_colossus_storm.png`), live `BP_MechaBoss` Iron Warden anchored at `0.0 cm` drift (`shots/m9_colossus_warden.png`), Kinetic Grapple-Slam + ordnance + Warden splash (`900 -> 515` HP) & Overdrive Surge defeat (`100` HP, Crown `360 -> 270`), clean `F8` reset, `0` failures, real campaign save untouched.
- **Live Sound-ON 30/60/144 FPS & Great Collapse (`m9ColossusM7`, `MG_SOUND=1`)**: `60 FPS: 16.67 ms`, `30 FPS: 33.33 ms`, **`144 cap: 11.90 ms avg / 14.11 ms max`**, `374` actors, `28` movers, `0` failures, real save untouched.
- **Live Continuous Zero-Warp Beach-to-Summit Regression (`m9ThroughFore`)**: `91.8 s`, `warpsAfterSpawn=0`, `0` failures, real save untouched.

## Pending Human Verification

- Combined human playtest of `v0.5.0` with audio ON (44-cue 3D soundscape + boss music mix, Iron Warden & Grapple-Slam feel, mutators, HUD readability, stuck-case sweep, and online Steam achievement isolation check).
