# The Colossus — Master Blueprint & Scale Sheet (M3)

**North-Star Vision:** Replace the small ~18 m coastal tower prototype with an **Elden Ring Walking Mausoleum × Shadow of the Colossus × *ARC Raiders* colossal walker (The Emperor)** mechanical super-giant striding across the Breakwater horseshoe bay like a moving industrial island.

---

## 1. Visual Identity & Aesthetic Direction

- **Hybrid Brutalist Mausoleum × Industrial Siege Walker:** Monolithic weathered concrete temple-citadel terraces, flying buttresses, crenellated parapets, and a towering Bell-Furnace Cathedral bolted onto a colossal corroded dark-iron quadrupedal chassis inspired by **ARC Raiders' largest multi-legged walker (Emperor)** — retro-brutalist slab armor shells, massive exposed hydraulic leg drums/pistons, recessed orange-amber reactor cooling vents, hanging anchor chains, skyscraper-scale industrial menace looming out of coastal mist, and a swinging 26 m cast-iron bell reactor under its belly.
- **Material Palette (6 shared slots, world-aligned 600 cm tiling, seamless `M_Master_Regular`):**
  - `Concrete` (`MI_Cement_06`) — clean weathered brutalist concrete matching Breakwater's viaduct `SM_Bridge_Part_03` (dorsal mausoleum superstructure, belfry arches, parapets, kneecap shields)
  - `DarkIron` (`MI_Metal_18`) — matte forged structural steel (keel spines, leg trusses, hydraulic drums, louver baffles, reactor containment cage)
  - `RustedIron` (`MI_MetalRusted_01`) — corroded hull/foot iron (ankle collars, foot claws, underbelly gussets, chains, exhaust manifolds)
  - `DeckSteel` (`MI_Metal_Floor_01`) — grated/treaded walkable fortress decks (clear visual read for footing)
  - `OxideTrim` (`MI_Metal_Yellow_01`) — weathered industrial ochre-yellow hazard bands & rail edges (grapple & route readability)
  - `FurnaceEmber` (`MI_Emissive_Orange`) — deep restrained amber hearth strips recessed behind louvered hull cowlings and the caged Crown reactor (zero `MI_Emissive_White` bloom washout!)
- **Lighting Discipline:** 6 warm amber interior furnace PointLights (`10,000–13,000` intensity, radius `4,800–6,400 cm`, Crown center lowered to `12,000`) buried inside the Boiler Cathedral ribs and Crown belfry so overcast coastal fog separates the colossal silhouette at 200–450 m while keeping shadowed concrete and iron crisp up close.

---

## M4 traversal update

The original M3 dimensions below describe the bare kit. With the new belfry the summit floor is 68 m above the hull roof, roughly 172 m above the bed at full stride. The tallest gables reach about 196 m. Kneeling lowers the hull by 30 m.

### Boarding on the opening stride

Sprint from the beach toward the rear-right knee shelf. Cast as it enters reach, keep the target in sight and hold forward to reel in. Turn across the cable to swing freely. As the knee rises, release and cast again to the underside of the aft hull, just outside the transverse walkway. Dash inward as you reach the keel and land on the crossover.

Both routes are the same path turned half round. Ochre arrows point the way and an ochre frame always means a way through.

1. **Cross deck.** Land here from the keel or ride the hoist up from the ore chute.
2. **Bridge.** Level, past the bell, with a gate at each end.
3. **Stair.** One wide flight into the turbine hall.
4. **Turbine hall.** Turn along it to the steam shaft. The column lifts you to the amber rim, then the gangway leads over the parapet to the quay.

From either 15 m terrace take the inner walkway toward negative local Y, switch to the outer lane on the first pad, and alternate lanes at each turn. The top bridges converge on the engine spire.

### Refuse shafts

| Shaft | From | To |
| --- | --- | --- |
| Ash lift | Wing of the cross deck | Crane yard |
| Hopper | Upper leg landings (four) | Over the parapet |
| Refuse drop | Trapdoor on the bare roof | Ore chute |

Flaps are solid at rest and let go only while they swing. `colossus_shafts.lua` holds the tunables.

### Continuous route test

Run separately in Git Bash with the game closed and fresh run names. Each run uses a disposable profile.

```bash
tools/tests/dredger_run.sh m4Fore colossusThrough1 180
tools/tests/dredger_run.sh m4Aft colossusThrough-1 180
tools/tests/dredger_run.sh kneel colossusKneelBoard 300
tools/tests/dredger_run.sh bell colossusBellBoard 300
```

Check the `THRU_GRIP` contacts (rear-right knee, aft hull), 22 grounded `CROWN_STEP` entries and `THRU_SUMMIT` with zero warps after spawn. The driver monitors pawn identity, displacement and course warps throughout. It uses movement, aim, grapple and dash inputs. Like the other Colossus probes it keeps health high and runs without sound or Steam. The older `colossusCity` test starts at the vents and covers only the upper routes.

## 2. Master Scale Sheet (UE5 cm / metres)

All vertical heights are measured from seabed foot sole (`rel Z = -309.2 cm`, world `Z = -4597.2 cm`).

| Component / Dimension | Metric (m) | UE5 (cm) | Notes |
|---|---:|---:|---|
| **Overall height (sole to Crown spire)** | **~168 m** | `16,800` | ~`6×` the height of the Breakwater Concrete Viaduct (`~28 m`) |
| **Overall length (prow to stern)** | **~164 m** | `16,400` | 3× `44 m` Hull Bays (`132 m`) + bow/stern buttresses & overhangs |
| **Hull beam (width)** | **68 m** | `6,800` | `74 m` across flying-buttress Rib Arches |
| **Leg stance beam (port to starboard)** | **108 m** | `10,800` | Hips at `±42 m`, foot soles planted at `±48 m` (`±4,800 cm`) |
| **Leg fore/aft wheelbase** | **104 m** | `10,400` | Front hips `+48 m`, rear hips `-48 m`; feet at `±52 m` |
| **Belly keel clearance (standing)** | **~44–64 m** | `4,400–6,400` | Towering arch over the bay; `SM_Colossus_BellPendulum` hangs down to ~`+34 m` |
| **Belly keel clearance (kneeling)** | **~14–34 m** | `1,400–3,400` | `-30 m` (`-3,000 cm`) hip drop + `-6°` prow pitch for low boarding |
| **Foot pad (`SM_Colossus_FootPad`)** | `18 × 22 × 6 m` | `1800 × 2200 × 600` | Pivot at ankle top `Z=0`; flat walkable crown pad + splayed claws |
| **Lower leg (`SM_Colossus_LegLower`)** | `11 × 11 × 44 m` | `1100 × 1100 × 4400` | Pivot at knee top `Z=0` to `-4400`; ankle collar + grapple balconies |
| **Upper leg (`SM_Colossus_LegUpper`)** | `12 × 14 × 46 m` | `1200 × 1400 × 4600` | Pivot at hip top `Z=0` to `-4600`; twin hydraulic shrouds + trunnion |
| **Hull bay (`SM_Colossus_HullBay`) ×3** | `44 × 68 × 28 m` | `4400 × 6800 × 2800` | Pivot at walkable roof center `Z=0` (`+28 m` deep keel down to `-2800`) |
| **Rib arch (`SM_Colossus_RibArch`) ×4** | `14 × 74 × 38 m` | `1400 × 7400 × 3800` | Flying buttress spanning hull width with walkable crown beam |
| **Crown (`SM_Colossus_CathedralCrown`)** | `46 × 42 × 52 m` | `4600 × 4200 × 5200` | Belfry nave, corner buttresses, twin smokestack spires, recessed hearth |
| **Bell pendulum (`SM_Colossus_BellPendulum`)** | `16 × 16 × 26 m` | `1600 × 1600 × 2600` | Pivot at keel hinge `Z=0` to `-2600`; ribbed cast-iron bell + clapper |
| **Chain/pipe bundle (`SM_Colossus_ChainPipe`) ×8** | `4 × 4 × 36 m` | `400 × 400 × 3600` | Pivot at top anchor `Z=0` to `-3600`; hanging umbilicals |

### Elevation Bands (Standing, relative to seabed `Z_bed = -309.2 cm`)

| Band | Height Above Seabed | Rel World Z (cm) | Zone |
|---|---:|---:|---|
| Seabed & foot sole | `0 – 6 m` | `-309 .. +291` | Leg Base / Ankle Weakpoints (M4/M6) |
| Lower & upper striding legs | `6 – 78 m` | `+291 .. +7,491` | Climbable Exterior Scaffolding |
| Hanging Bell-Pendulum rim | `~34 – 60 m` | `+3,091 .. +5,691` | **Zone 1 — Undercarriage & Hanging Catwalks** |
| Keel & side Boiler Galleries | `~64 – 92 m` | `+6,091 .. +8,891` | **Zone 2 — Boiler Cathedrals & Steam Chasms** |
| Dorsal Fortress Island deck | **`~92 m`** | **`+8,891`** | **Zone 3 — Upper Dorsal Fortress Island** |
| Flying Rib Arch crowns | `~104 – 122 m` | `+10,091 .. +11,891` | Overlook Bridges & Grapple Spines |
| Crown Cathedral belfry & spires | **`~92 – 144 m`** | `+8,891 .. +14,091` | **Zone 4 — The Crown Citadel** (total `~144–168 m` w/ leg stance & spires) |

> Note: exact standing `hipZ` above seabed is calibrated in `colossus_loco.lua` (`hipHeight = 7600 cm` standing, `4600 cm` kneeling; upper leg `L1 = 4600`, lower leg `L2 = 4400`, foot height `600`, giving `7600 - 600 = 7000 cm` hip-to-ankle vs `9000 cm` max reach = `77.8%` extension with heroic bent-knee silhouette! Hull roof deck sits at `hipZ + 2800 = 10400 cm` above seabed; Crown spires reach `10400 + 5200 = 15600 cm` above seabed, and with leg heave/rib crests reaches `~157–168 m` total!).

---

## 3. Breakwater Bay Patrol Route

Locked from live survey [notes/colossus_bay_survey.md](notes/colossus_bay_survey.md) (`origin = (1000, 35000, -4288)` cm, flat ocean floor `rel Z = -309.2 cm`, zero ceiling blockers to `+450 m`):

- **Closed 8-waypoint Catmull-Rom circuit** (`722 m` perimeter, `98.3 m` min centerline clearance, `39.9 m` min footpad-center clearance):
  - `W0` `(-17500, 5500)` — NE hero broadside (`183 m` from beach, `150 m` from north viaduct)
  - `W1` `(-24000, 5000)` — N channel sweeping past viaduct arches
  - `W2` `(-31000, 10000)` — NW bend
  - `W3` `(-35500, 19500)` — W deep channel (`119 m` from west viaduct curve)
  - `W4` `(-35000, 29000)` — SW deep basin
  - `W5` `(-29500, 32000)` — S apex
  - `W6` `(-27000, 23000)` — E return clearing eastern headland
  - `W7` `(-22500, 13500)` — NE bend
- **Vantage points:** Open sightlines from `viaduct_n (0, -6000)`, `viaduct_nw (-10000, -7000)`, `viaduct_w (-45000, 6000)`, `east_cliff (3100, -1100)`, and northern beach strand (`(0, -3500)`).

---

## 4. Locomotion & Walking-Base Physics Architecture

- **Pure-Lua Kinematics (`colossus_loco.lua`):**
  - Full 3D UE5 `FRotator(Pitch, Yaw, Roll)` orthonormal basis math (`localToWorld`, `worldToLocal`, `composeRot`, `lookAtRot`).
  - Arc-length parameterized closed Catmull-Rom patrol spline (default speed `3.6 m/s` / `360 cm/s`, slow monumental weight, `~200 s` per full 722 m lap).
  - **4-Leg Diagonal Gait:** phase offsets `FL=0.00, RR=0.25, FR=0.50, RL=0.75`, cycle `12.0 s` (`43.2 m` per cycle, symmetric `±16.8 m` stance sweep), duty factor `0.78` (at least `3` legs firmly planted at every instant), `14 m` (`1400 cm`) lift arc, C2 cubic swing curve, touchdown event `{leg, pos, impact}` triggering `dustWide` + `excavate` VFX and attenuated `impactLarge` / `creak` / `horn` audio.
  - **Exact 2-Bone Analytical Leg IK:** clamps target distance to `<= 0.985 * (L1 + L2)` (`8865 cm`), keeps knees bent outward in the forward/hip plane, outputs `kneePos, upperRot, lowerRot, footRot`.
  - **Body Dynamics & Kneeling State Machine:** rhythmic heave (`±110 cm`), pitch (`±1.6°`), roll (`±1.4°`); smooth `5.0 s` kneel transition (`kneel: 0 → 1`) lowering hips by `-3000 cm` and pitching prow `-6°`, pausing leg lifts while kneeling and resuming smoothly on stand-up (`K` key toggle).
  - **Bell-Pendulum Oscillator:** damped harmonic pendulum (`±9°`) driven by hull forward/lateral acceleration.
- **UE5 Transform Hierarchy & Tick Budget:**
  - **Total spawned actors (M3 scale proof):** **`~30` actors** (`1` hull root + `2` attached hull bays + `4` attached rib arches + `1` attached crown cathedral + `8` attached chain/pipes + `12` leg parts + `1` bell pendulum + `6` attached furnace lights — well within `<= 45` actor budget!).
  - **Per-tick `K2_SetActorLocationAndRotation` calls:** **`14` moving roots** (`1` hullRoot + `12` leg parts + `1` bell pendulum), called with `bSweep=false, bTeleport=false` so UE5 `CharacterMovement` derives velocity and carries the player cleanly via native walking bases (D-006).
  - **Zero runtime `LoadAsset` in `ReceiveTick` (D-004):** All 8 cooked `BP_Colossus_*` classes preload inside `ExecuteInGameThread` via `AssetRegistryHelpers:GetAsset` with `FNAME_Add` during `F.prepare`.
- **Live M3 Verification Metrics (FINAL — `runs/colossusLoco3` & `runs/colossusVista`):**
  - **Assets & budget:** `8/8` cooked Blueprints preloaded (`0` proxies, `MGOverdriveColossus_P.ucas` `3.13 MB`, `22` packages), `129` native Metal Garden `MI_*` material slots bound, `35` actors / `14` moving roots, `LOCO_ATTACH_ERR = 0.0`, `foreErr = 0.0`.
  - **Walking-base & grapple proof (`colossusLoco3`, `0` failures, `0` `[OD] ERROR`, `drops = 0` everywhere, `real save untouched`):**
    - `60 FPS` (`16.7 / 16.8 / 46.2 ms`): `bay_fore` **`1.9 cm`** (`dz = 0.0`, `maxV = 0`), `hullRoot` `18.6 cm` (`dz = 0.0`), `kneel` `9.8 cm` (`kneel = 0.6, pitch = -4.2°`), leg grapple **`0.0 cm`** (`51` samples), bell grapple **`0.0 cm`** (`52` samples).
    - `30 FPS` (`33.3 / 33.3 / 37.1 ms`): `bay_fore` **`1.9 cm`** (`dz = 0.0`, `maxV = 0`), `hullRoot` `22.0 cm` (`dz = 0.0`), `kneel` `9.7 cm` (`kneel = 0.6, pitch = -4.2°`), leg grapple **`0.0 cm`** (`25` samples), bell grapple **`0.0 cm`** (`26` samples).
    - `144 FPS` (`6.9 / 9.1 / 25.9 ms`): `bay_fore` **`1.9 cm`** (`dz = 0.0`, `maxV = 0`), `hullRoot` `14.7 cm` (`dz = 0.0`), `kneel` `9.8 cm` (`kneel = 0.6, pitch = -4.2°`), leg grapple **`0.0 cm`** (`88` samples), bell grapple **`0.0 cm`** (`89` samples).
  - **Multi-vantage visual audit (`colossusVista`, `0` failures, `0` `[OD] ERROR`):** All 7 Breakwater vantages visually inspected (`beach`, `beach_open`, `viaduct`, `cliff`, `underbelly`, `dorsal`, `kneel`); 6 best PNGs archived under `shots/m3_colossus_*.png`.
- **Full 3D Grapple Mounts (`grapple.lua` + `colossus.lua`):**
  - Stores the hit point in the hit actor/component's local 3D frame (`worldToLocal(anchor, loc, rot)`) and reconstructs it every tick via `localToWorld(localPt, loc, rot)` so grappling onto pitching/rolling hulls, striding legs, and the swinging bell pendulum tracks accurately with zero drift.
  - Grapple `reach = 11,500 cm` (`115 m`) in Colossus mode so players can sling across deck chasms and from leg scaffolding to the bell/keel.

---

## 5. Custom UE 5.0.3 + Blender Asset Package (`MGOverdriveColossus_P`)

- Mount path: `/Game/MGOverdrive/Colossus/` (completely isolated from stock game assets and optional `MGOverdriveLift_P`).
- Built via `authoring/colossus_kit.py` (Blender 5.2) → `authoring/import_colossus.py` (UE 5.0.3 Python commandlet, 3 LODs per mesh, verified `agg_geom` hulls, movable `StaticMeshActor` Blueprints) → `authoring/colossus.ps1` (native `UnrealPak.exe` IoStore with `packagestore.manifest` & `scriptobjects.bin`, reversible hash-receipt install into `Paks\~mods`).

---

## 6. Weapon & Traversal Design Preview (M4–M7)

- **Grapple:** Long `115 m` slings across 44–68 m hull gaps, riding the swinging bell pendulum, leg-to-keel ascents, mid-swing cover-rips.
- **Revolver:** Snapping crusted leg-joint locks & armored shutter retaining pins from coastal vantage or moving catwalks.
- **Horizontal Shotgun:** Clearing deck defender squads off narrow 14 m arch crowns and boiler walkways into the bay 100 m below.
- **Charged Coil Gun:** Piercing armored leg locks, boiler-bay bulkheads, and aligned reactor conduits down the cathedral nave.
- **M4–M7 Progression:** M4 builds multi-zone interior/exterior boarding (Legs → Undercarriage → Boiler Cathedrals → Dorsal Island → Crown Citadel); M5 adds colossal horns, sweeps, steam purges & defenders; M6 adds Walking Mausoleum leg-crippling & non-linear battle damage; M7 delivers the 45–60 s Great Collapse into Breakwater bay.
