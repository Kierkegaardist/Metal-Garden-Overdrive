# Next version (not released yet)

- **The grapple was rebuilt.** The hook lands in about half the time and pulls at once. Look at it to be hauled in, look away to swing, pull back to let line out. It feels the same at 30, 60 and 144 FPS.
- **It helps where you'd expect.** Near misses catch, early presses count, the crosshair turns amber when something is in reach, and a miss makes its own sound.
- **It puts you where you aimed.** Walls hold you, floors land you, and edges just above the hook carry you over the top. Jump springs you off the line.
- **The Scrape stopped flickering.** Overlapping walls and floors no longer fight each other, concrete no longer glitters as you move, stretched decks and wall tops have proper surfaces, and lamp panels look like lit glass.

---

# Metal Garden Overdrive — v0.7.1 Release Notes

Three fixes. Everything else is v0.7.0.

- **Drowning no longer freezes the run.** If you drowned in the sea around The Scrape, the game stayed stuck in the run. It now returns to the menu, in both versions of The Scrape.
- **The Overdrive entries no longer go missing from the menu.** Now and then the mod loaded just after the menu and never started, so there were no entries until you restarted the game. It now notices and starts.
- **The installer copes with square brackets in the game's path.** It used to stop with an error, changing nothing.

---

# Metal Garden Overdrive — v0.7.0 Release Notes (The Scrape: light, water and a machine that fights back)

## What changed

- **The Scrape wakes up.** You find it asleep on its knees. The boilers catch, the lights climb from the feet to the Crown, the horn goes and it stands.
- **The Harbor Lantern.** A lamp on the Crown sweeps a hard beam round the bay. Stay out of the light. If it catches you the pool stops dead and fuel bottles land inside it. An aimed shot puts the lens out, even from the water.
- **The Shake.** After two systems are gone the ship leans, waits and whips the other way. Hook something and hold on, or get thrown off.
- **Turn its own grab into an anchor.** Shoot the striped brake at the head of the bow crane. The grab falls into the bay, bites, and drags the bow down to its knees until it tears loose.
- **The Eye and the bells were rebuilt around what you can see.** The light that hurts is the light on the ground, and the plates that hurt are the plates that move.
- **A new finale.** The hull goes down in lurches, real parts tear off and fall, fire takes the decks one stretch at a time and the sea stands up where it lands.
- **New surfaces on the whole ship.** Board-marked concrete, worn plate and rust with real relief, shade and shine. In the storm the decks darken, puddle and ring with rain.
- **350 working lamps,** pipe runs, chains and cables on every deck. Break a system and its circuit goes dark. Shoot a lamp and it stays out.
- **The Keel Bell takes the lights with it.** Each hammer blow drags every lamp on the ship down, deeper each time, while the hatches open on beds of coals that burn brighter with every beat. Then it goes black and the lids slam. You can count it whichever way you face.
- **A real underside.** The hull you cross the bay under has frames, pipe trunks, ash doors over the furnaces, chains and floodlights. So does every landing, catwalk, hoist and chute you hook past on the way up, and the lamps on the moving ones move with them. The boiler shafts have steam mains, valve wheels and gauges. Every beam on the ship is riveted steel instead of a stretched block.
- **What you see is what stops you.** The ship's solid shapes are now cut from the pieces you see. Walls hold, gaps are gaps, and the pipes, rails and lamp posts are solid too. Foliage is still soft.
- **A belly you can read.** The way through is one line: hoist, cross deck, level bridge, wide stair, turbine hall, steam shaft. Ochre arrows and frames mark it, and the same ochre means "way through" everywhere on the ship.
- **Refuse shafts.** Eight chutes with hinged flaps. The ash lift blows you from the cross deck up into the crane yard, hoppers on the upper leg landings throw you over the parapet, and trapdoors on the roof drop you back to the ore chutes.
- **The quay crane has its own bay.** Its boom, chain and drum used to pass through the arch it hung from.
- **The steam shaft holds on to you.** It draws you off its rim, so a sway of the ship no longer drops you.
- **Living air and water.** Smoke that thickens with the engines, water sheeting off lifted feet, gulls that scatter, wounds that burn for the rest of the fight.
- The custom package is 74 MB (was 69 MB).
- **Fixed a rare crash at the main menu.** The mod ran a menu timer on the wrong thread. This is the crash older builds had too.

## Known problems

- The first swing from the rear knee to the keel can hang you up against the leg. Jump clear and cast again.
- No human playtest yet. All checks are automated runs plus screenshots.
- The collapse can drop a frame or two (30 to 45 ms) as each big part breaks away.

## Checks

- 1,637 offline Lua 5.4 checks (1,435 course + 202 unit), 0 failures.
- Live automated runs of the boss, collapse, finale, anchor, Shake and Lantern exited cleanly with the real save untouched.
- Scripted runs climb from the beach to the summit on both sides of the ship with no teleports. All eight shafts were walked into and ridden.
- 0.17% of the drawn surface has nothing solid within reach, measured over 285,000 square metres of ship.
- 14.5 ms a frame at the 144 cap on the test PC. The 30 and 60 caps hold.

---

# Metal Garden Overdrive — v0.6.1 Release Notes (The Scrape, combat and motion pass)

## What changed

- **The boss attacks are easier to read.** The Bow Harbor Eye has charge rings, a dark socket when blinded and reacts to shots and cover. The Summit Bell draws back before it tolls, and from either upper stair landing you can aim at its glowing band and ring it with the shotgun. The Eye, Bell, crane, steam, flak and Warden now take turns instead of firing over each other.
- **The Iron Warden fights properly on The Scrape.** Its vertical strike works and lands on the deck. Each missile launcher can be destroyed on its own, and a surviving launcher keeps firing on its turn. Shotgun pellets count against the armor piece they actually hit. Killing the Warden can no longer heal the Crown.
- **Boiler sabotage moves.** Boiler doors recoil and fall away, valves follow your grapple tension and flywheels speed up as the boiler overloads.
- **Crane cargo falls like it weighs something.** Shooting a shear pin drops the pod at game gravity onto the deck. A pod that clips the Warden staggers it.
- **The giant looks and moves better.** Darker legs with worn bands, pressure gauges, a trussed crane arm, service doors and a tower arcade. The hull banks into turns and settles when it kneels.

## Known problems

- Still no human playtest of this build. Sound mix, online achievements and other-mod compatibility are unverified.
- One automated test run crashed once on returning to the main menu and could not be reproduced.

## Checks

- 1,380 offline Lua 5.4 checks (1,181 course + 199 unit), 0 failures.
- Live automated runs of the boilers, Warden launchers, cargo drops and the Impervious version exited cleanly with the real save untouched.

---

# Metal Garden Overdrive — v0.6.0 Release Notes (The Scrape)

## What changed

- **The Colossus is now The Scrape, and it's the whole mod.** The main menu shows only **Overdrive The Scrape** and **Overdrive The Scrape (Impervious)**. The Stack, The Pit and The Breakwater were development playtest maps; they're hidden and return with `MG_PLAYTEST=1`. One installer: **Install.cmd** now installs The Scrape's custom package as well.
- **New: The Scrape (Impervious).** The giant walks its route across Breakwater bay with every fight switched off. No defenders spawn, no attacks fire, nothing on it takes damage and nothing hurts you. The deck cranes sway and the exterior steam vents still launch you. Grapple on, climb, ride it, press **K** to make it kneel.
- **Boss director and boiler cavern (`colossus_boss.lua`, `colossus_zone2.lua`).** Bow Harbor Eye beam, Great Bell toll with an airborne dodge that grants Overdrive, stern exhaust jetwash, a swinging bow grab, a breachable interior boiler cavern with pressure valves, plus lights, steam and sparks meant as warnings.
- **Hit feedback, grapple and arm work, and deck dressing** across the Colossus scripts, weapons and HUD.

## Known problems

- **The new boss mechanics are lackluster right now.** Their visual tells don't line up with what actually deals damage: the Eye beam only hurts near its moving endpoint, and the Great Bell draws a shrinking disc that follows you even though the real dodge is to be airborne. The same amber lights and steam mean too many different things. A redesign is planned. Play the Impervious version if you just want to enjoy the giant.
- No human playtest of this build yet. Subjective audio mix, online Steam achievement behaviour and compatibility with other mods are unverified.

## Checks

- 1,248 offline Lua 5.4 checks (199 + 1,049), 0 failures, including new checks that the Impervious version ignores shots and slams, never starts an attack, never hurts the player and keeps walking.
- No new live in-game verification run for this release.

---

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
