-- Overdrive: The Colossus (M5) — Colossal Environmental Attacks, Friendly-Fire
-- Physics Interactions & Volumetric Lighting / Atmosphere Pass.
-- All geometry stays hull-local relative to hullRoot (dorsal deck Z = 0, +X fore)
-- and leaves both validated M4 beach-to-Crown routes unobstructed.
local W=require("world")
local L=require("colossus_loco")
local E=require("encounters")
local Fx=require("colossus_fx")
local Threat=require("colossus_threat")
local Crane=require("colossus_crane")
local Vents=require("colossus_vents")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local H={}

H.ACTOR_BUDGET=48
H.MOVER_BUDGET=4

-- Deck guns. The Lantern finds you, the guns shoot in threes: one where your course leads, one
-- inside your turn, one outside it. Holding your line, or only leaning on it, ends in fire.
-- A dash or a new line does not. Only letting go is too slow. Each shell looks again when it leaves, but once you
-- have broken away the rest go down your old line. At most one of the three can hurt.
-- The lead is the straight line, not Threat.forecast: people weave, and a turn carried on for a
-- second put the shell on the wrong side of them. The other two take care of a real turn.
H.FUSE=0.95            -- seconds from the muzzle to the burst, and the whole of the warning
H.FLAK_GAP=4.0         -- seconds from one salvo to the next
H.FLAK_BEAT=0.3        -- seconds between the shells of one
H.FLAK_REST=8          -- the same while a heart is bare, and then it is one shell only
H.FLAK_FIRST=0.6       -- from the lamp catching you to the first shot
-- Where each shell goes, off the course: along it, into the turn, up.
H.SALVO={{0,0,0},{-200,850,0},{-200,-850,0}}
-- Act 2 has a new arm in play, so the guns press instead of pinning: two shells, further apart
-- in time. The first is on your course, the second inside your turn or outside it, by turns.
H.SALVO2={{{0,0,0},{-200,850,0}},{{0,0,0},{-200,-850,0}}}
H.FLAK_GAP2=4.5
H.LULL2=1.5            -- the crane and the steam rest this much longer from Act 2 on
-- Act 3 belongs to the lamp. The guns only punish being held: one shell on your course between two
-- stares, none that would land in the lance.
H.SALVO3={{0,0,0}}
H.FLAK_GAP3=3.0
H.BREAK=math.cos(math.rad(75))   -- a course this far off the one it was is a new one
H.FLAK_BLAST=700       -- radius that hurts, and the radius of the fire
H.FLAK_DAMAGE=30
H.SHELLS=3
-- Where a shell can leave the ship: the gun houses on the bell towers for the decks and the
-- sky, the hull's louvred ribs for everything beside and below it.
H.TOWER=v(3000,2160,7200)
H.RIBS={x={4000,0,-4000},y=3500,z=-900}

local GUN_FIRE={R=1.0,G=0.50,B=0.16,A=1}
local PURGE_WARM={R=1.0,G=0.45,B=0.12,A=1}
local PURGE_HOT={R=1.0,G=0.18,B=0.04,A=1}

local function second(m) return m.hunt~=nil and m.hunt.act==2 end
local function third(m) return m.hunt~=nil and m.hunt.act==3 end
local function clamp(x,a,b) return math.max(a or 0,math.min(b or 1,x)) end
local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function enableCol(a,flag)
    if W.valid(a) and a.SetActorEnableCollision then a:SetActorEnableCollision(flag) end
end
-- What you cannot see must not stop you.
local function show(a,on) hide(a,not on) enableCol(a,on) end
-- For the crane and the steam: hurt(p,m,pos,source,amount,impulse)
local function hurts(kind)
    return function(p,m,pos,source,amount,impulse)
        return Threat.hit(p,m,pos,{kind=kind,damage=amount,source=source,impulse=impulse})
    end
end
local craneHurt,steamHurt=hurts("crane"),hurts("steam")

-- Colossus-scale strikes (footfalls, sweeping cranes, flak, steam purges, dropped cargo)
-- crush or launch enemy defenders caught in the blast radius and credit friendly kills.
function H.strikeDefenders(p,m,center,radius,height,dmg,push,source)
    local st=E.state and E.state()
    if not st or not st.enemies then return 0 end
    local hits=0
    local r2=radius*radius
    for _,e in ipairs(st.enemies) do
        local a=e.actor
        if not e.dead and W.valid(a) and not a["Is Dead?"] then
            local ep=W.copy(a:K2_GetActorLocation())
            local d=add(ep,center,-1)
            if d.X*d.X+d.Y*d.Y<=r2 and math.abs(d.Z)<=height then
                local away=unit(v(d.X,d.Y,0))
                if len(away)<0.1 then away=v(1,0,0) end
                if a["Take Damage"] then
                    pcall(a["Take Damage"],a,dmg,ep,center,2,a.Mesh,false,false,true)
                end
                if W.valid(a) and a["Is Dead?"] then
                    if m and m.stats then
                        m.stats.friendlyKills=(m.stats.friendlyKills or 0)+1
                    end
                elseif W.valid(a) and a.LaunchCharacter and push then
                    pcall(a.LaunchCharacter,a,add(v(0,0,540),away,push),true,true)
                end
                hits=hits+1
            end
        end
    end
    return hits
end

-- When the solid plate fails, two torn halves spring apart. Their
-- permanent curl stays below step height and does not catch the capsule.
local function setSplit(pl,age)
    local u=clamp(age/.23)
    local load=1-(1-u)^3
    local ring=math.sin(age*17)*math.exp(-5.4*age)
    for _,leaf in ipairs(pl.leaves) do
        local k=leaf.side
        local angle=(k>0 and 3.8 or 2.4)*load+9*ring
        local rise=180*math.sin(math.rad(angle))
        local c=leaf.actor.StaticMeshComponent
        if c and c.K2_SetRelativeLocation then
            c:K2_SetRelativeLocation(add(pl.off,v(k*(188+23*load+17*ring),0,4+rise)),false,{},true)
            c:K2_SetRelativeRotation({Pitch=-k*angle,Yaw=0,Roll=0},false,{},true)
        end
    end
end

-- Crack a hull armor plate (from dropped cargo, baited crane/steam blast, or heavy fire).
function H.crackPlate(p,m,plate,source,wp)
    if not plate or plate.cracked then return false end
    plate.cracked=true
    plate.hp=0
    hide(plate.actor,true)
    enableCol(plate.actor,false)
    hide(plate.vent,false)
    plate.splitAt=m.time
    setSplit(plate,0)
    for _,leaf in ipairs(plate.leaves) do show(leaf.actor,true) end
    if plate.info then plate.info.hp=0 plate.info.revision=(plate.info.revision or 0)+1 end
    local pos=wp or m:getDeckPoint(plate.off)
    W.vfx(p,"wallBreak",pos,1.8)
    W.vfx(p,"mechDmg",pos,1.6)
    W.fxAt(p,"explosion",pos,0.78,0.85,"plate_crack_"..plate.id)
    if m.stats then m.stats.platesCracked=(m.stats.platesCracked or 0)+1 end
    print("[Colossus] hull plating cracked: ",plate.id," via ",source or "weapon","\n")
    return true
end

-- Detonate a hull-attached volatile furnace fuel canister (shoot or grapple-yank):
-- wipes defenders, cracks nearby hull plates, blows open covers/pins, splashes Warden, and chains!
function H.detonateOrdnance(p,m,ord,source,wp)
    if not ord or ord.detonated then return false end
    ord.detonated=true
    if ord.info then
        ord.info.hp=0
        ord.info.revision=(ord.info.revision or 0)+1
    end
    hide(ord.actor,true)
    enableCol(ord.actor,false)
    local pos=wp or m:getDeckPoint(ord.off)
    local radius=1450
    W.vfx(p,"megaBoom",pos,2.2)
    W.vfx(p,"mechBoom",pos,1.8)
    W.vfx(p,"sparks",pos,2.0)
    W.fxAt(p,"explosion",pos,0.88,0.94,"ord_boom_"..ord.id)
    local hits=H.strikeDefenders(p,m,pos,radius,750,340,1450,"ordnance")
    if m.stats then
        m.stats.ordnanceDetonated=(m.stats.ordnanceDetonated or 0)+1
        m.stats.ordnanceHits=(m.stats.ordnanceHits or 0)+hits
    end
    -- Crack adjacent hull armor plates.
    for _,pl in ipairs((m.hazards and m.hazards.plates) or {}) do
        if not pl.cracked and len(add(m:getDeckPoint(pl.off),pos,-1))<=radius then
            H.crackPlate(p,m,pl,"ordnance",pos)
        end
    end
    -- Blow open adjacent fortress system covers/pins and splash core damage.
    local dm=m.dismantle
    if dm then
        local Dismantle=require("colossus_dismantle")
        for _,sys in ipairs(dm.systems or {}) do
            if not sys.destroyed and not Crane.spared(m,sys.id) and len(add(m:getDeckPoint(sys.off),pos,-1))<=radius then
                if not sys.coverOpen then Dismantle.openCover(p,m,sys,"ordnance") end
                if sys.coreInfo and sys.coreInfo.hp>0 then
                    Dismantle.hit(p,m,sys.coreInfo,95*((m.damageDealtMult) or 1.0),"ordnance",pos,0)
                end
            end
        end
    end
    -- Splash Iron Warden if within blast radius.
    if m.warden and m.warden.alive then
        local Warden=require("colossus_warden")
        Warden.splash(p,m,pos,radius,220,"ordnance")
    end
    -- Chain-detonate any neighboring canisters within radius.
    for _,other in ipairs((m.hazards and m.hazards.ordnance) or {}) do
        if not other.detonated and len(add(m:getDeckPoint(other.off),pos,-1))<=radius then
            H.detonateOrdnance(p,m,other,"chain")
        end
    end
    print("[Colossus] volatile deck ordnance detonated: ",ord.id," via ",source or "weapon"," hits=",hits,"\n")
    return true
end

-- Trigger a suspended Zone 3 crane cargo drop onto the deck below (crushes defenders + cracks plating).
function H.dropCargo(p,m,cargo,source)
    if not cargo or cargo.dropped then return false end
    cargo.dropped=true
    cargo.falling=true
    cargo.fallT=0
    if cargo.pinInfo then
        cargo.pinInfo.hp=0
        cargo.pinInfo.revision=(cargo.pinInfo.revision or 0)+1
    end
    hide(cargo.pin,true)
    enableCol(cargo.pin,false)
    local wp=m:getDeckPoint(cargo.pinOff)
    W.vfx(p,"sparks",wp,1.4)
    W.fxAt(p,"ring",wp,1.2,0.72,"cargo_pin_"..cargo.id)
    W.fxAt(p,"creak",wp,0.75,0.78,"cargo_drop_"..cargo.id)
    print("[Colossus] fortress cargo dropped: ",cargo.id," via ",source or "pin","\n")
    return true
end

-- A foot comes down on whoever of the crew is under it. The player's side is colossus_stomp.lua.
function H.onFootfall(p,m,wp)
    if wp then H.strikeDefenders(p,m,add(wp,v(0,0,120)),2800,720,240,1250,"footfall") end
end

function H.build(m,p,keep,fixed)
    local hp,hr=m:getHullFrame()
    local hz={
        cranes={},
        guns={},
        purges={},
        cargos={},
        plates={},
        ordnance={},
        flaks={},
        smokestacks={
            {off=v(-1828, 1701,9860),scale=8.2},
            {off=v(-2164,-2898,9065),scale=7.4},
        },
        sternVents={
            v(-9250,-1240,-760),
            v(-9250,    0,-580),
            v(-9250, 1240,-760),
        },
        ribs={v(4000,-3200,-900),v(4000,3200,-900),v(0,-3200,-900),v(0,3200,-900)},
        smokeAt=0,
        sternAt=0.35,
        emberAt=0,
        flakAt=6,
        spotted=false,
        actorCount=0,
    }
    m.hazards=hz
    m.stats=m.stats or {friendlyKills=0,platesCracked=0,damageTaken=0,shockwaves=0,garrisonsDestroyed=0}

    local function countActor(a)
        hz.actorCount=hz.actorCount+1
        return a
    end

    for _,s in ipairs({1,-1}) do
        local tag=s==1 and "_fore" or "_aft"
        local function at(x,y,z) return v(s*x,s*y,z) end

        -- 1. Quay crane and its drum (colossus_crane.lua).
        hz.cranes[#hz.cranes+1]=Crane.build(m,p,s,tag,keep,fixed,countActor)

        -- 2. Suspended Fortress Cargo Pod + Shootable Retaining Pin + Crackable Hull Armor Plate.
        -- The aft Crown stair crosses this bay at Z=1410. Hang the
        -- aft clevis under the slab, clear of the stair collision.
        local startOff=at(4000,1400,s==1 and 1450 or 1135)
        -- Local mesh floor is -54.5 cm. Seat it on the split steel at Z=378.
        local landOff=at(4000,1400,484)
        local cargoWp=L.localToWorld(startOff,hp,hr)
        local cargoActor=countActor(W.mesh and keep(W.mesh(p,"cargoPod",cargoWp,v(2.15,1.65,1.95),hr,true))
            or fixed(startOff,v(460,460,320),"metalPatina","cargo"..tag))
        if W.mesh and W.valid(cargoActor) then
            if cargoActor.K2_AttachToActor then cargoActor:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false) end
            m:registerActor(cargoActor,"cargo"..tag,true,startOff)
        end
        local pinOff=at(4000,s==1 and 1590 or 1650,startOff.Z+188)
        countActor(fixed(at(4000,1510,startOff.Z+248),v(112,314,100),"metalBeam"))
        local pinActor=countActor(fixed(pinOff,v(110,110,120),"oxide","cargo_pin"..tag))
        local pinInfo=m.tracked[pinActor:GetAddress()]
        pinInfo.hp=35
        pinInfo.maxHp=35
        pinInfo.kind="cargo_pin"

        -- Hull armor plate seated on the crane yard deck directly beneath the suspended cargo pod.
        local plateOff=at(4000,1400,358)
        local plateActor=countActor(fixed(plateOff,v(760,760,36),"cementDark","hull_plate"..tag))
        local plateInfo=m.tracked[plateActor:GetAddress()]
        plateInfo.hp=180
        plateInfo.maxHp=180
        plateInfo.kind="hull_plate"
        local ventGlow=countActor(fixed(at(4000,1400,352),v(25,670,14),"amber"))
        local leaves={}
        for _,k in ipairs({-1,1}) do
            local leaf=countActor(fixed(add(plateOff,v(k*188,0,4)),v(376,760,26),"metalAged"))
            show(leaf,false)
            leaves[#leaves+1]={actor=leaf,side=k}
            countActor(fixed(at(4000+k*364,1400,378),v(30,754,6),"stripes"))
        end
        hide(ventGlow,true)

        local plate={
            id="plate"..tag,side=s,off=plateOff,actor=plateActor,vent=ventGlow,
            leaves=leaves,info=plateInfo,hp=180,maxHp=180,cracked=false,smokeAt=0,
        }
        plateInfo.obj=plate
        hz.plates[#hz.plates+1]=plate

        local cargo={
            id="cargo"..tag,side=s,startOff=startOff,landOff=landOff,pinOff=pinOff,
            actor=cargoActor,pin=pinActor,pinInfo=pinInfo,plate=plate,
            dropped=false,falling=false,fallT=0,
        }
        pinInfo.obj=cargo
        hz.cargos[#hz.cargos+1]=cargo

        -- 3. Steam duct and its three deck lids (colossus_vents.lua).
        hz.purges[#hz.purges+1]=Vents.build(m,p,s,tag,keep,fixed,countActor)

        -- 4. Gun house high on the inner pier of the bell tower, and a lamp for its fire:
        --    one lights the muzzle, the other the burst. Neither is lit between shots.
        local gunOff=at(H.TOWER.X,H.TOWER.Y,H.TOWER.Z)
        local hood=countActor(fixed(gunOff,v(260,260,220),"metalBlack"))
        local shell=hood and hood.StaticMeshComponent
        if W.valid(shell) and shell.SetCastShadow then shell:SetCastShadow(false) end
        local lamp=countActor(keep(W.lamp(p,L.localToWorld(gunOff,hp,hr),GUN_FIRE,s==1 and 1500 or 2200,0)))
        hz.guns[#hz.guns+1]={id="gun"..tag,side=s,off=gunOff,hood=hood,lamp=lamp}

        -- 5. M9 Interactive Volatile Furnace Fuel Canisters (3 per side = 6 total, 0 extra movers).
        local ordSpecs={
            {id="ord_yard"..tag,  off=at(3850, 450,455)},
            {id="ord_ruins"..tag, off=at(5200,-1350,905)},
            {id="ord_quay"..tag,  off=at(1920,3010,455)},
        }
        for _,ospec in ipairs(ordSpecs) do
            local can=countActor(fixed(ospec.off,v(130,130,210),"oxide",ospec.id,nil,true))
            local oInfo=m.tracked[can:GetAddress()]
            oInfo.hp=30
            oInfo.maxHp=30
            oInfo.kind="ordnance"
            oInfo.rippable=true
            local ord={id=ospec.id,side=s,off=ospec.off,actor=can,info=oInfo,detonated=false}
            oInfo.obj=ord
            hz.ordnance[#hz.ordnance+1]=ord
        end
    end
end

-- Shells in flight and the fire of a burst. Called once the effect kit is loaded.
function H.arm(m)
    local hz=m.hazards
    if not hz or hz.shells then return end
    hz.shells,hz.fires={},{}
    if not m.spawnTransient or not m.fxClass or not next(m.fxClass) then return end
    m.fxActors=m.fxActors or {}
    local R=H.FLAK_BLAST
    for i=1,H.SHELLS do
        local a=m.spawnTransient("bottle",m:toWorld(v(0,0,-6000)),{},v(90,90,200),"yellow",false)
        if W.valid(a) then
            a:SetActorHiddenInGame(true)
            m.fxActors[#m.fxActors+1]=a
            hz.shells[#hz.shells+1]={actor=a,trail=Fx.make(m,"Ember",{parent=a,pos=a:K2_GetActorLocation(),hidden=true,
                set={Rise=120,Spread=60,Size=26,Swirl=90,Density=.8,Heat={26,26,26}}})}
        end
        -- Swarm radius is Spread*(1+1.6*age)+Size: the hot part of its life ends at R.
        hz.fires[i]=Fx.make(m,"Plume",{parent=false,hidden=true,set={Loop=0,Stagger=.12,Density=.9,Rise=R*.25,Spread=R*.42,Size0=R*.34,Size1=R*.85,
            Swirl=R*.2,Opacity=.9,FadePow=1.8,HeatFall=9,Heat={9,9,9},Erode=.5,Glow={.6,.2,.03}}})
    end
end

function H.move(m,hp,hr,teleport,place)
    local hz=m.hazards
    if not hz then return 0 end
    local moved=0
    for _,cr in ipairs(hz.cranes) do
        moved=moved+Crane.move(cr,hp,hr,teleport,place)
    end
    return moved
end

function H.reset(m)
    local hz=m.hazards
    if not hz then return end
    H.quiet(m)
    hz.spotted=false
    hz.flakAt,hz.shots,hz.salvos,hz.act,hz.phase=6,0,0,nil,nil
    hz.smokeAt=0
    hz.smokeSeeded,hz.smokeN,hz.bang=false,0,nil
    hz.sternAt=0.35
    hz.emberAt=0
    for _,cr in ipairs(hz.cranes) do
        Crane.reset(cr)
    end
    for _,pg in ipairs(hz.purges) do
        Vents.reset(pg)
    end
    for _,cg in ipairs(hz.cargos) do
        cg.dropped=false
        cg.falling=false
        cg.fallT=0
        cg.bounce,cg.struck,cg.restOff=nil,nil,nil
        if cg.pinInfo then cg.pinInfo.hp=cg.pinInfo.maxHp end
        hide(cg.pin,false)
        enableCol(cg.pin,true)
        local hp,hr=m:getHullFrame()
        if W.valid(cg.actor) and cg.actor.K2_SetActorLocationAndRotation then
            cg.actor:K2_SetActorLocationAndRotation(L.localToWorld(cg.startOff,hp,hr),hr,false,{},true)
        end
    end
    for _,pl in ipairs(hz.plates) do
        pl.splitAt=nil
        for _,leaf in ipairs(pl.leaves) do show(leaf.actor,false) end
        pl.cracked=false
        pl.hp=pl.maxHp
        pl.smokeAt=0
        if pl.info then pl.info.hp=pl.maxHp end
        hide(pl.actor,false)
        enableCol(pl.actor,true)
        hide(pl.vent,true)
    end
    for _,ord in ipairs(hz.ordnance or {}) do
        ord.detonated=false
        if ord.info then ord.info.hp=ord.info.maxHp ord.info.ripProgress=0 end
        hide(ord.actor,false)
        enableCol(ord.actor,true)
    end
    if m.stats then
        m.stats.friendlyKills=0
        m.stats.platesCracked=0
        m.stats.damageTaken=0
        m.stats.shockwaves=0
        m.stats.garrisonsDestroyed=0
        m.stats.ordnanceDetonated=0
        m.stats.ordnanceHits=0
        m.stats.slams=0
        m.stats.reelKicks=0
        m.stats.overchargeShots=0
        m.stats.wardenDefeated=false
    end
end

function H.clear(m) m.hazards=nil end

-- The ship has no hands free while it crashes onto a knee, and none at all once it has lost.
local function free(m)
    local ph=m.hunt and m.hunt.phase
    return ph~="crash" and ph~="won" and ph~="turn"
end
-- A heart hangs bare: the bell's while it is down, or one behind an open rib door.
local function bare(m)
    if not m.hunt then return false end
    if m.hunt.phase=="down" then return true end
    if second(m) then for _,r in ipairs(m.ribs or {}) do if r.door=="open" then return true end end end
    return false
end
local function claim(m,kind,source)
    return free(m) and require("colossus_boss").claim(m,kind,source)
end

local function tickCranes(m,p,pos,q,dt)
    local dm=m.dismantle
    local driveDown=dm and dm.byId and dm.byId.drive and dm.byId.drive.destroyed
    local rate=(driveDown and 0.65 or 1.0)*(dm and dm.crownExposed and 1.25 or 1.0)
    local lull=(second(m) or third(m)) and H.LULL2 or 1
    for _,cr in ipairs(m.hazards.cranes) do
        cr.lull=lull
        Crane.tick(m,p,cr,pos,q,dt*rate,claim,craneHurt,H)
    end
end

local function stow(f)
    local s=f.shell
    if not s then return end
    f.shell,s.busy=nil,nil
    if W.valid(s.actor) then s.actor:SetActorHiddenInGame(true) end
    if s.trail then s.trail:show(false) end
end

-- Gun fire on a lamp that is placed only when it is lit.
local function flare(g,power,at)
    local c=W.valid(g.lamp) and g.lamp.PointLightComponent
    if not W.valid(c) then return end
    if at then W.place(g.lamp,at,{Pitch=0,Yaw=0,Roll=0},true) end
    if power~=g.power then g.power=power c:SetIntensity(power) end
end

-- The muzzle with the clearest shot at a hull point.
function H.muzzle(q)
    if q.Z>0 then
        local s=q.X>=0 and 1 or -1
        return v(s*H.TOWER.X,s*H.TOWER.Y,H.TOWER.Z)
    end
    local x
    for _,k in ipairs(H.RIBS.x) do if not x or math.abs(q.X-k)<math.abs(q.X-x) then x=k end end
    return v(x,(q.Y<0 and -1 or 1)*H.RIBS.y,H.RIBS.z)
end

-- One shell of a salvo. Its mark does not move once it has left.
local function shoot(m,p,salvo)
    local hz=m.hazards
    salvo.k=salvo.k+1
    salvo.at=m.time+H.FLAK_BEAT
    local k=salvo.k
    local seen=m.path and m.path.at
    local last=seen and seen[#seen]
    if not last then return end
    local from,vel,turn,sec=last.pos,Threat.velocity(m),m.path.turn or 0,H.FUSE
    if k==1 then salvo.from,salvo.vel,salvo.turn,salvo.t0=from,W.copy(vel),turn,m.time
    else
        -- Broken away since the first one left? Then the rest go down the old line.
        local a=salvo.vel
        local n=len(a)*len(vel)
        if salvo.broke or n>1e5 and a.X*vel.X+a.Y*vel.Y+a.Z*vel.Z<H.BREAK*n then
            salvo.broke=true
            from,vel,turn,sec=salvo.from,a,salvo.turn,sec+m.time-salvo.t0
        end
    end
    local at=add(from,vel,sec)
    local off=salvo.plan[k]
    -- Which way you go, and which way you are turning.
    local x,y=vel.X,vel.Y
    local n=math.sqrt(x*x+y*y)
    if n<1 then x,y=1,0 else x,y=x/n,y/n end
    local side=turn<0 and -1 or 1
    at=v(at.X+x*off[1]-y*side*off[2],at.Y+y*off[1]+x*side*off[2],at.Z+off[3])
    at.Z=math.max(at.Z,m:toWorld(v(0,0,L.SEABED_Z)).Z)
    local muzzle=m:getDeckPoint(H.muzzle(L.worldToLocal(at,m:getHullFrame())))
    hz.shots,hz.bang=(hz.shots or 0)+1,true
    local f={from=muzzle,at=at,age=0,n=hz.shots,salvo=salvo,k=k}
    f.tell=Threat.warn(m,{kind="flak",answer="turn",lands=H.FUSE,at=at,radius=H.FLAK_BLAST,power=.6,shell=k})
    for _,s in ipairs(hz.shells or {}) do if not s.busy then s.busy=true f.shell=s break end end
    hz.flaks[#hz.flaks+1]=f
    -- Three reports, each higher and shorter than the last. Only the first is a full one.
    if k==1 then W.vfx(p,"mechBoom",muzzle,1.1) end
    W.vfx(p,"sparks",muzzle,2.4)
    W.fxAt(p,"distantCannon",muzzle,.98+.16*k,k==1 and .9 or .6,"flak_gun",.1,"tell")
    if k==1 and hz.guns[1] then hz.guns[1].flash=.1 flare(hz.guns[1],200000,muzzle) end
end

local function burst(m,p,pos,f,runState)
    local hz=m.hazards
    local at=f.at
    stow(f)
    local fire=hz.fires and hz.fires[(f.n-1)%H.SHELLS+1]
    -- A burst on top of you must not blind you, and must not go unseen: its fire is drawn a
    -- dozen metres off, ahead of the eye when it sits dead on you.
    local gap=pos and len(add(at,pos,-1)) or 1e9
    local near=gap<H.FLAK_BLAST+300
    local show=at
    if near then
        local cam=p.Controller and p.Controller.PlayerCameraManager
        local yaw=math.rad(W.valid(cam) and cam.GetCameraRotation and cam:GetCameraRotation().Yaw or 0)
        local d=gap>400 and unit(add(at,pos,-1)) or v(math.cos(yaw),math.sin(yaw),-.45)
        show=add(pos,unit(d),H.FLAK_BLAST+550)
    end
    if fire then fire:burst(show,near and 1.1 or 2.2) end
    if f.k==1 or not fire then W.vfx(p,"mechBoom",show,near and 2.2 or 3) end
    W.vfx(p,"sparks",at,2.6)
    W.fxAt(p,"explosion",at,.80+.07*f.k,f.k==1 and .9 or .6,"flak_boom",.1)
    if hz.guns[2] then hz.guns[2].flash=.1 flare(hz.guns[2],near and 120000 or 300000,show) end
    H.strikeDefenders(p,m,at,H.FLAK_BLAST,460,180,1050,"flak")
    local hit=false
    if pos then
        local d=add(pos,at,-1)
        local dist=len(d)
        -- One salvo, one wound: the line is gone after the first.
        -- Steel between you and the burst takes it for you.
        if dist<H.FLAK_BLAST and not f.salvo.hit and (dist<150 or not W.hit(p,at,pos)) then
            local away=unit(d)
            if len(away)<.1 then away=v(0,0,1) end
            local vel=Threat.velocity(m)
            hit=Threat.hit(p,m,pos,{kind="flak",damage=H.FLAK_DAMAGE,source=at,
                impulse=add(v(vel.X*.35+away.X*620,vel.Y*.35+away.Y*620,320),v(0,0,1),away.Z*300)})
        end
        if runState and dist<4200 then
            runState.dip=math.max(runState.dip or 0,(1-dist/4200)*2.4)
        end
    end
    f.salvo.hit=f.salvo.hit or hit
    Threat.land(f.tell,hit)
end

local function tickFlak(m,p,pos,q,dt,runState)
    local hz=m.hazards
    local held=require("colossus_lantern").holds(m)
    local lit=false          -- one bang a frame, however long the frame was
    for i=#hz.flaks,1,-1 do
        local f=hz.flaks[i]
        f.age=f.age+dt
        -- The Hand, or any other big blow, was called after this shell had left and would land
        -- with it. The shell gives way: its fuse dies in the air.
        if (second(m) or third(m)) and f.age<H.FUSE and Threat.clash(m,H.FUSE-f.age) then
            f.tell.over=true
            if f.shell and W.valid(f.shell.actor) then W.vfx(p,"sparks",f.shell.actor:K2_GetActorLocation(),1.2) end
            stow(f)
            table.remove(hz.flaks,i)
            hz.salvo=nil
        elseif f.age>=H.FUSE and not lit and (i==1 or hz.flaks[1].age+dt<H.FUSE) then
            lit,hz.bang=true,true
            table.remove(hz.flaks,i)
            burst(m,p,pos,f,runState)
        elseif f.shell and W.valid(f.shell.actor) then
            local u=math.min(1,f.age/H.FUSE)
            local d=add(f.at,f.from,-1)
            local wp=add(add(f.from,d,u),v(0,0,1),math.min(700,.05*len(d))*4*u*(1-u))
            f.shell.actor:K2_SetActorLocationAndRotation(wp,{Pitch=(f.age*520)%360,Yaw=f.n*70,Roll=f.age*140},false,{},true)
            f.shell.actor:SetActorHiddenInGame(false)
            if f.shell.trail then f.shell.trail:show(true) f.shell.trail:run(dt,1.6) end
        end
    end
    for _,g in ipairs(hz.guns) do
        if g.flash then g.flash=g.flash-dt if g.flash<=0 then g.flash=nil flare(g,0) end end
    end
    for _,f in pairs(hz.fires or {}) do if f:age(dt) then f:vec("Shade",.03,.027,.026) f:vec("SunCol",.10,.07,.05) end end
    if held and not hz.spotted then hz.flakAt=math.max(hz.flakAt,m.time+H.FLAK_FIRST) end
    hz.spotted=held
    -- No fire without the lamp, none while the last salvo is in the air, and none that would
    -- land on top of a bigger blow. Losing you ends a salvo where it stands.
    local salvo=hz.salvo
    if not held or not pos then hz.salvo=nil return end
    if lit then return end
    if salvo then
        if m.time<salvo.at then return end
        if Threat.clash(m,H.FUSE) or not claim(m,"flak",hz) then hz.salvo=nil return end
        shoot(m,p,salvo)
        if salvo.k>=#salvo.plan then hz.salvo=nil end
        return
    end
    if #hz.flaks>0 or m.time<hz.flakAt then return end
    -- While a heart is bare the sky is mostly yours.
    local easy=bare(m)
    local plan=second(m) and H.SALVO2[(hz.salvos or 0)%2+1] or third(m) and H.SALVO3 or H.SALVO
    if third(m) and require("colossus_lantern").crowds(m,H.FUSE) then return end
    for i=0,easy and 0 or #plan-1 do if Threat.clash(m,H.FUSE+i*H.FLAK_BEAT) then return end end
    if not claim(m,"flak",hz) then return end
    hz.flakAt=m.time+(easy and H.FLAK_REST or second(m) and H.FLAK_GAP2 or third(m) and H.FLAK_GAP3 or H.FLAK_GAP)/((m.config and m.config.power) or 1)
    hz.salvos=(hz.salvos or 0)+1
    salvo={k=0,at=0,plan=plan}
    shoot(m,p,salvo)
    if not easy and #plan>1 then hz.salvo=salvo end
end

local function tickPurges(m,p,pos,q,dt)
    local dm=m.dismantle
    local coolDown=dm and dm.byId and dm.byId.cooling and dm.byId.cooling.destroyed
    local lull=(second(m) or third(m)) and H.LULL2 or 1
    for _,pg in ipairs(m.hazards.purges) do
        pg.lull=lull
        Vents.tick(m,p,pg,pos,q,dt,coolDown and pg.side==1,claim,steamHurt,H)
    end
end

local function tickCargoAndPlates(m,p,pos,dt,runState)
    local hz=m.hazards
    local hp,hr=m:getHullFrame()
    for _,cg in ipairs(hz.cargos) do
        if cg.falling then
            cg.fallT=cg.fallT+dt
            local u=clamp(cg.fallT/math.sqrt(2*(cg.startOff.Z-cg.landOff.Z)/1225))
            -- A shoulder under the hoist takes the first impact. The pod
            -- glances toward the outboard edge, then crushes the deck.
            if u>=.42 and not cg.struck then
                cg.struck=true
                local w=m.warden
                if w and w.alive and W.valid(w.actor) then
                    local center=m:getDeckPoint(cg.startOff)
                    if require("colossus_warden").splash(p,m,center,590,240,"cargo_drop") then
                        cg.restOff=add(cg.landOff,v(-110*cg.side,200*cg.side,0))
                        W.vfx(p,"sparks",add(center,v(0,0,-200)),1.6)
                    end
                end
            end
            local curOff=add(cg.startOff,add(cg.landOff,cg.startOff,-1),u*u)
            if cg.restOff then curOff=add(curOff,add(cg.restOff,cg.landOff,-1),clamp((u-.42)/.58)) end
            local wp=L.localToWorld(curOff,hp,hr)
            if W.valid(cg.actor) and cg.actor.K2_SetActorLocationAndRotation then
                local tilt=math.sin(math.pi*u)*cg.side
                if cg.restOff then tilt=tilt+2*cg.side*math.sin(math.pi*clamp((u-.42)/.58)) end
                local rot=L.composeRot(hr,{Pitch=4*tilt,Yaw=6*tilt,Roll=-3*tilt})
                cg.actor:K2_SetActorLocationAndRotation(wp,rot,false,{},false)
            end
            if u>=1 then
                cg.falling=false
                cg.bounce=m.time
                W.vfx(p,"dustWide",wp,3.4)
                W.vfx(p,"wallBreak",wp,1.8)
                W.fxAt(p,"impactLarge",wp,0.68,0.92,"cargo_slam_"..cg.id)
                H.strikeDefenders(p,m,wp,950,480,320,1350,"cargo_drop")
                if cg.plate and not cg.plate.cracked then
                    H.crackPlate(p,m,cg.plate,"cargo_drop",wp)
                end
                if pos and len(add(pos,wp,-1))<480 then
                    Threat.hit(p,m,pos,{kind="cargo",damage=24,source=wp,impulse=v(0,0,580)})
                end
                if runState and pos and len(add(pos,wp,-1))<5000 then
                    runState.dip=math.max(runState.dip or 0,3.2)
                end
            end
        elseif cg.bounce then
            local t=m.time-cg.bounce
            if t>=.85 then t=0 cg.bounce=nil end
            -- Rock about alternate edges as the suspension load comes off.
            local a=math.sin(21*t)*math.exp(-6*t)
            local q=add(cg.restOff or cg.landOff,v(0,0,24*math.abs(a)))
            local rot=L.composeRot(hr,{Pitch=cg.plate.side*8*a,Yaw=0,Roll=0})
            if W.valid(cg.actor) and cg.actor.K2_SetActorLocationAndRotation then
                cg.actor:K2_SetActorLocationAndRotation(L.localToWorld(q,hp,hr),rot,false,{},false)
            end
        end
    end
    for _,pl in ipairs(hz.plates) do
        if pl.splitAt then
            local age=m.time-pl.splitAt
            if age>=1.15 then age=4 pl.splitAt=nil end
            setSplit(pl,age)
        end
        if pl.cracked and m.time>=(pl.smokeAt or 0) then
            pl.smokeAt=m.time+1.4
            local wp=m:getDeckPoint(pl.off)
            W.vfx(p,"smoke",add(wp,v(0,0,60)),1.35)
            W.vfx(p,"sparks",add(wp,v(0,0,40)),0.9)
        end
    end
end

local function tickAtmosphere(m,p,dt)
    local hz=m.hazards
    -- One of these a frame, and none on a frame with gunfire in it: bursts that start together
    -- are a hitch you can feel.
    local columns=m.life and #m.life.stacks>0
    if hz.bang then hz.bang=nil
    -- Dark smoke from the Crown smokestacks, one stack after the other. The first puffs are
    -- stacked, so there is a full column to see from the beach.
    elseif not columns and m.time>=(hz.smokeAt or 0) then
        local n=#hz.smokestacks
        hz.smokeAt=m.time+0.68/n
        hz.smokeN=(hz.smokeN or 0)+1
        local st=hz.smokestacks[(hz.smokeN-1)%n+1]
        local sc=st.scale or 6.5
        local wp=m:getDeckPoint(st.off or st)
        W.vfx(p,"smoke",wp,sc)
        if hz.smokeSeeded then W.vfx(p,"steam",add(wp,v(0,0,460)),sc*0.58)
        else
            W.vfx(p,"smoke",add(wp,v(0,0,780)),sc*1.12)
            W.vfx(p,"smoke",add(wp,v(0,0,1520)),sc*1.22)
            hz.smokeSeeded=hz.smokeN>=n
        end
    -- Steam from the three stern cones in turn.
    elseif hz.sternVents and m.time>=(hz.sternAt or 0) then
        local n=#hz.sternVents
        hz.sternAt=m.time+1.10/n
        hz.sternN=(hz.sternN or 0)%n+1
        W.vfx(p,"steam",m:getDeckPoint(hz.sternVents[hz.sternN]),3.4)
    -- Furnace embers drifting from the hull ribs.
    elseif m.time>=(hz.emberAt or 0) then
        hz.emberAt=m.time+2.2
        W.vfx(p,"sparks",m:getDeckPoint(hz.ribs[(math.floor(m.time)%#hz.ribs)+1]),1.1)
    end
    -- Gentle breathing furnace glow on interior hull PointLights (zero whiteout).
    if m.furnaceLights then
        local purging=false
        for _,pg in ipairs(hz.purges) do
            if pg.phase=="telegraph" or pg.phase=="purge" then purging=true break end
        end
        local pulse=0.88+0.14*math.sin(m.time*(purging and 5.2 or 1.4))
        local atmScale=1.0
        if m.atmosphere and m.atmosphere.phase then
            local Atm=require("colossus_atmosphere")
            local pSpec=Atm.PHASES[m.atmosphere.phase]
            if pSpec and pSpec.furnaceScale then atmScale=pSpec.furnaceScale end
        end
        for _,fl in ipairs(m.furnaceLights) do
            if W.valid(fl.actor) and fl.actor.PointLightComponent then
                local c=fl.actor.PointLightComponent
                local want=fl.baseInt*pulse*atmScale*(m.power or 1)
                if c.SetIntensity and (not fl.sent or math.abs(want-fl.sent)>.004*fl.baseInt) then
                    fl.sent=want
                    c:SetIntensity(want)
                end
                if fl.warm and c.SetLightColor and fl.hot~=purging then
                    fl.hot=purging
                    c:SetLightColor(purging and PURGE_HOT or PURGE_WARM,false)
                end
            end
        end
    end
end

-- Everything in the air or winding up is called off, and its warnings with it.
function H.quiet(m)
    local hz=m.hazards
    if not hz then return end
    hz.salvo=nil
    for _,cr in ipairs(hz.cranes) do Crane.cancel(cr) end
    for _,pg in ipairs(hz.purges) do Vents.cancel(pg) end
    for i=#hz.flaks,1,-1 do
        hz.flaks[i].tell.over=true
        stow(hz.flaks[i])
        hz.flaks[i]=nil
    end
    for _,g in ipairs(hz.guns) do flare(g,0) end
    for _,f in pairs(hz.fires or {}) do f.left=nil f:show(false) end
end

-- A broken part or a rival salvo throws the whole ship off its stride.
function H.cancelAttacks(m)
    if not m.hazards then return end
    if m.lantern then require("colossus_lantern").cancel(m) end
    if m.shake then require("colossus_shake").cancel(m) end
    H.quiet(m)
end

function H.tick(m,p,pos,dt,runState)
    local hz=m.hazards
    if not hz or dt<=0 then return end
    if m.stage=="collapse" or m.stage=="escaped" or m.stage=="failed" then
        H.cancelAttacks(m)
        hz.spotted=false
        return
    end
    -- A new act, a crash onto a knee or standing up again: clean slate, then a breath.
    local h=m.hunt
    if h and (h.act~=hz.act or h.phase~=hz.phase) then
        if hz.phase then
            H.quiet(m)
            if m.lantern then require("colossus_lantern").cancel(m) end
        end
        hz.act,hz.phase=h.act,h.phase
    end
    local tools=p and p.BP_PlayerTools
    if tools and (tools["Current Player Health"] or 0)<=0 then
        if #hz.flaks>0 then H.quiet(m) end
        pos=nil
    end
    local q=pos and L.worldToLocal(pos,m:getHullFrame()) or nil
    local power=(m.config and m.config.power) or 1.0
    tickCranes(m,p,pos,q,dt*power)
    tickFlak(m,p,pos,q,dt,runState)
    tickPurges(m,p,pos,q,dt*power)
    tickCargoAndPlates(m,p,pos,dt,runState)
    tickAtmosphere(m,p,dt)
end

-- Impervious mode: keep the cranes swaying and the deck atmosphere alive,
-- with no crane swings at the player, flak, purges or falling cargo.
function H.tickScenery(m,p,pos,dt)
    if not m.hazards or dt<=0 then return end
    if #m.hazards.flaks>0 then H.quiet(m) end
    -- No player position: the cranes never see you, so they only idle-sway.
    tickCranes(m,p,nil,nil,dt)
    tickAtmosphere(m,p,dt)
end

return H
