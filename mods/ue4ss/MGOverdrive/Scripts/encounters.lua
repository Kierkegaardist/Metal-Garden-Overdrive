-- MGOverdrive encounters: enemy placement, pacing and cleanup for The Stack.
-- Interface: E.start(player,origin)  E.tick(player,dt)  E.stop()  E.forget()  E.restart(player,origin)
-- origin = course origin in world space (same as foundry `base`, default 0,0,32000).
--
-- Facts this relies on (sdk/CXXHeaderDump):
--  * BP_Merc_C : ACharacter, controller AI_Merc_C (DetourCrowdAIController + AIPerception).
--    Fields used: "Is Dead?", "Stay in Place no matter what", "Weapon" (Enum_EnemyWeapons 0/1),
--    "Start shooting immediatly on spotting Player?", "Spawn Point Location on Nav Mesh".
--    Functions used: "Equip Weapon", "Change Sight and Hearing Range", "Gain Notice of Player".
--  * The Stack floats 320 m up with no navmesh, so nothing can path. Every enemy is a gunner
--    pinned in place ("Stay in Place no matter what") on a ledge or rooftop that overlooks the line.
--    BP_Leo (melee) is left out for that reason: it would only stand still.
--  * Enemies are spawned directly (not through EnemySpawner), so no spawner GUID or encounter
--    state reaches the save. Their Spawner/Encounter refs stay null.
--  * Blueprint classes load in ExecuteInGameThread, never synchronously inside ReceiveTick.
local W=require("world")
local v=W.v
local E={}
local Pit=require("pitcombat")
local Guns=require("arsenal")

local MERC="/Game/CustomContent/Blueprints/Enemies/BP_Merc"
local AI_MERC="/Game/CustomContent/Blueprints/Enemies/AI_Merc"
local cfg={
    SIGHT=6500,HEARING=4500,     -- perception ranges (cm)
    NOTICE=3800,                 -- force "Gain Notice of Player" inside this range
    MAX_ALIVE=6,                 -- live gunners at once, oldest-zone-first culling
    SPAWN_GAP=0.12,              -- seconds between spawns (spreads spawn cost over frames)
    CORPSE_TIME=7,               -- seconds a body stays before cleanup
    FALL_LIMIT=-950,             -- below origin.Z + this: destroyed (fell off)
    LOAD_TIMEOUT=8,
}
E.cfg=cfg

-- Zones, course-local cm (feet positions on deck tops; see course.lua). A zone wakes when the
-- player's feet come within `r` of `at` (and within 400 of its height). Each gunner:
-- {x,y,z feet, yaw, weapon 0/1}. Yaw faces the stretch of route it covers.
local zones={
    {name="dock",at={0,0,0},r=1400,enemies={
        {6100,500,580,190,0},                  -- deck B far corner, covers the slide and vault run
    }},
    {name="deck B",at={5700,0,580},r=1000,enemies={
        {8600,500,1400,180,0},                 -- canyon exit, shoots down the kick shaft
        {14600,500,3100,180,1},                -- swing gantry beam, rifle over the dash islands
    }},
    {name="canyon exit",at={8100,0,1400},r=900,enemies={
        {10800,200,1330,180,0},                -- island A: land on him or hook-vault him
        {16900,800,1500,185,0},                -- deck C, faces the swing
    }},
    {name="deck C",at={16600,300,1500},r=1000,enemies={
        {18700,-1350,2370,160,0},              -- south ledge, round the terraces
        {18400,-480,5400,200,1},               -- core roof edge, long shot down the west face
    }},
    {name="SE balcony",at={21000,-1100,2300},r=900,enemies={
        {21300,1700,3600,-100,0},              -- NE balcony, waits at the top of the pull
        {21700,600,4600,-120,1},               -- anchor arm tip
    }},
    {name="NW ledge",at={17700,1500,3200},r=900,enemies={
        {18900,-750,7400,0,0},                 -- crown lintels over the finish
        {18900,750,7400,0,0},
        {19700,500,5400,180,1},                -- roof east edge
    }},
    {name="finish",at={18900,0,6000},r=700,enemies={}},
}
E.zones=zones

local s -- live state, nil when stopped

local function world(o,a) return W.add(o,v(a[1],a[2],a[3])) end
local function find(path)
    local name=path.."."..path:match("[^/]+$").."_C"
    local c=StaticFindObject(name)
    if W.valid(c) then W.pin(c) return c end
    pcall(LoadAsset,name)
    c=StaticFindObject(name)
    if W.valid(c) then W.pin(c) W.flushPins() return c end
    return nil
end
local function call(obj,fn,...)
    local f=obj[fn]
    if not f then return false end
    return pcall(f,obj,...)
end
local function dead(e)
    if not W.valid(e.actor) then return true end
    local ok,d=pcall(function() return e.actor["Is Dead?"] end)
    return ok and d
end
local function destroy(e)
    W.destroy(e.rope)
    e.rope=nil
    local actor=e.actor
    e.actor=nil
    if not W.valid(actor) then return end
    -- Do not synchronously detach a running brain from ReceiveTick.
    -- Unreal owns the controller and releases it on pawn destruction.
    ExecuteInGameThread(function()
        if W.valid(actor) then actor:K2_DestroyActor() end
    end)
end

local function load(st)
    local gen=st.gen
    ExecuteInGameThread(function()
        if s~=st or st.gen~=gen then return end
        local ok,err=pcall(function()
            find(AI_MERC)
            st.merc=find(MERC)
            if st.arena then
                find(AI_MERC:gsub("Merc","Leo"))
                st.leo=find(MERC:gsub("Merc","Leo"))
                assert(W.valid(st.leo),"BP_Leo missing")
            end
        end)
        if not ok then print("[OD] encounters load error ",err,"\n") end
        st.ready=ok and W.valid(st.merc)
        st.failed=not st.ready
        print("[OD] encounters assets",st.ready and "ready" or "MISSING","\n")
    end)
end

local function spawn(p,st,z,d)
    local feet=world(st.origin,d)
    local rot={Pitch=0,Yaw=d[4],Roll=0}
    local a=p:GetWorld():SpawnActor(d.hound and st.leo or st.merc,W.add(feet,v(0,0,140)),rot)
    if not W.valid(a) then print("[OD] enemy spawn failed in ",z.name,"\n") return end
    local e={actor=a,zone=z,born=st.time}
    -- Scale before reading capsule height to keep the feet on the floor.
    if st.arena and st.arena.pack and not d.hound then
        a:SetActorScale3D(v(1.16,1.16,1.16))
    end
    pcall(function()
        local h=a.CapsuleComponent:GetScaledCapsuleHalfHeight()
        a:K2_SetActorLocation(W.add(feet,v(0,0,h+4)),false,{},true)
    end)
    pcall(function() if not W.valid(a.Controller) then a:SpawnDefaultController() end end)
    if st.arena then
        Pit.spawn(st,e,d)
    else
        pcall(function()
            a["Stay in Place no matter what"]=true
            a["Start shooting immediatly on spotting Player?"]=true
            a["Spawn Point Location on Nav Mesh"]=W.copy(feet)
            a["Weapon"]=d[5] or 0
        end)
        call(a,"Equip Weapon")
        call(a,"Change 'Start Shooting Immediatly on Spotting the Player' Property",true)
        call(a,"Change Sight and Hearing Range",cfg.SIGHT,cfg.HEARING)
    end
    e.startHealth=a["Total Health"]
    st.enemies[#st.enemies+1]=e
    st.spawned=st.spawned+1
    return e
end

local function alive(st)
    local n=0
    for _,e in ipairs(st.enemies) do if not e.dead then n=n+1 end end
    return n
end

-- Over the cap: retire living gunners from the earliest zones first.
local function cull(st)
    local over=alive(st)-(st.arena and st.arena.maxAlive or cfg.MAX_ALIVE)
    if over<=0 then return end
    table.sort(st.enemies,function(a,b) return a.zone.order<b.zone.order end)
    for _,e in ipairs(st.enemies) do
        if over<=0 then break end
        if not e.dead then destroy(e) e.dead=true e.retired=true over=over-1 end
    end
end

function E.start(p,origin,arena)
    if s then E.stop() end
    for i,z in ipairs(zones) do z.order=i end
    s={origin=origin and W.copy(origin) or v(0,0,32000),gen=(E.gen or 0)+1,time=0,
        enemies={},queue={},woken={},spawnAt=0,spawned=0,kills=0,ready=false,
        loadStart=0,cleared=false}
    if arena then Pit.start(p,s,arena) end
    if arena and arena.crewStart then arena.crewStart(p,s) end
    Guns.start(p,s)
    E.gen=s.gen
    if arena and not arena.wave and not arena.crew then s.ready=true else load(s) end
    if not arena then print("[OD] encounters armed,",#zones,"zones\n") end
end

function E.stop()
    if not s then return end
    local st=s
    s=nil
    Guns.stop(st)
    if st.arena and st.arena.crewStop then st.arena.crewStop(st) end
    if st.arena then Pit.stop(st) end
    for _,e in ipairs(st.enemies) do destroy(e) end
    st.enemies,st.queue={},{}
    print("[OD] encounters cleared (",st.kills,"kills of",st.spawned,")\n")
end

-- Drop every handle without touching actors. Used when the world is about to
-- be (or has been) torn down: a stale pointer could alias a new object.
function E.forget()
    if s then print("[OD] encounters forgotten (",s.kills,"kills of",s.spawned,")\n") end
    s=nil
end

function E.restart(p,origin,arena)
    local o=origin or (s and s.origin)
    E.stop()
    E.start(p,o,arena)
end

function E.member(actor)
    if not s or not W.valid(actor) then return end
    for _,e in ipairs(s.enemies) do
        if not e.retired and W.valid(e.actor) and e.actor:GetAddress()==actor:GetAddress() then return e end
    end
end
function E.resolve(actor)
    local e=E.member(actor)
    if e and not e.dead and not dead(e) then return e end
end
function E.status()
    if not s then return nil end
    return {alive=alive(s),kills=s.kills,spawned=s.spawned,ready=s.ready,cleared=s.cleared,wave=s.wave,lastRecord=s.lastRecord}
end
function E.state() return s end

function E.weapons(p,player,fire,blocked)
    if s then Guns.tick(p,s,player,fire,blocked,E.resolve) end
end

function E.rush(p,player,dt)
    if s and s.ready and not s.failed and s.arena and s.arena.pack then
        Pit.rush(p,s,player,dt)
    end
end
function E.tick(p,dt)
    local st=s
    if not st or not W.valid(p) then return end
    st.time=st.time+(dt or 0)
    if st.failed then return end
    if not st.ready then
        if st.time>cfg.LOAD_TIMEOUT then st.failed=true print("[OD] encounters load timed out\n") end
        return
    end
    local pos=W.copy(p:K2_GetActorLocation())
    local feetZ=pos.Z
    pcall(function() feetZ=pos.Z-p.CapsuleComponent:GetScaledCapsuleHalfHeight() end)

    -- Pacing: wake zones as the player reaches them. Skipped zones stay asleep, so alt lines
    -- that bypass a section also bypass its gunners. Checkpoint resets never re-wake a zone.
    if st.arena then Pit.tick(p,st,dt,pos) end
    if st.arena and st.arena.crewTick then st.arena.crewTick(p,st,dt,pos,spawn,destroy) end
    for i,z in ipairs(st.arena and {} or zones) do
        if not st.cleared and not st.woken[i] then
            local a=world(st.origin,z.at)
            local dx,dy=pos.X-a.X,pos.Y-a.Y
            if dx*dx+dy*dy<z.r*z.r and math.abs(feetZ-a.Z)<400 then
                st.woken[i]=true
                for _,d in ipairs(z.enemies) do st.queue[#st.queue+1]={z,d} end
                if i==#zones and math.abs(feetZ-a.Z)<45 and p.CharacterMovement.MovementMode==1 then
                    st.cleared=true
                    for _,e in ipairs(st.enemies) do if not e.dead then destroy(e) e.dead=true e.retired=true end end
                    st.queue={}
                    pcall(W.sound,p,1.8,false)
                    print("[OD] encounters: finish reached,",st.kills,"kills\n")
                elseif i==#zones then st.woken[i]=nil
                elseif #z.enemies>0 then
                    print("[OD] encounter zone",z.name,"\n")
                end
            end
        end
    end

    if #st.queue>0 and st.time>=st.spawnAt then
        local q=table.remove(st.queue,1)
        st.spawnAt=st.time+cfg.SPAWN_GAP+(q[2].pause or 0)
        spawn(p,st,q[1],q[2])
        cull(st)
    end

    -- Upkeep: deaths, falls, noticing, corpse cleanup.
    local roam=st.arena and st.arena.nearby
    local limit=roam and -15500 or st.origin.Z+cfg.FALL_LIMIT
    for i=#st.enemies,1,-1 do
        local e=st.enemies[i]
        if e.actor and not e.dead then
            if dead(e) then
                e.dead=true
                e.diedAt=st.time
                st.kills=st.kills+1
                if st.arena and st.arena.crewKill then st.arena.crewKill(p,st,e,pos) end
                -- On The Scrape a kill by itself heals nothing: only cuts and kick kills do.
                local hunted=st.crew and st.crew.machine and st.crew.machine.hunt
                if hunted then W.destroy(e.rope) e.rope=nil
                elseif st.arena then Pit.kill(p,st,e,pos) end
                if not st.arena then pcall(W.sound,p,0.75,true) end
            else
                local ok,ep=pcall(function() return W.copy(e.actor:K2_GetActorLocation()) end)
                if not ok or ep.Z<limit then
                    destroy(e) e.dead=true e.retired=true
                elseif st.arena then
                    -- A player can cross the whole viaduct in one swing.
                    -- Bring stranded attackers along without awarding a kill.
                    if roam and st.time>=(e.checkAt or e.born+2) then
                        e.checkAt=st.time+1
                        local distance=W.len(W.add(ep,pos,-1))
                        local hidden=distance>8500 or (distance>600 and W.hit(p,ep,pos,e.actor))
                        if hidden then e.lost=e.lost or st.time else e.lost=nil end
                        if e.lost and st.time-e.lost>=(distance>8500 and 2 or 9)
                                and st.time>=(st.regroupAt or 0) and p.CharacterMovement.MovementMode==1 then
                            st.regroupAt=st.time+0.65
                            local occupied={}
                            for _,other in ipairs(st.enemies) do
                                if not other.dead and W.valid(other.actor) then
                                    occupied[#occupied+1]=W.copy(other.actor:K2_GetActorLocation())
                                end
                            end
                            local d=roam(p,pos,st.time,1,occupied)[1]
                            if d then
                                ep=W.add(world(st.origin,d),v(0,0,e.actor.CapsuleComponent:GetScaledCapsuleHalfHeight()+5))
                                e.actor.CharacterMovement:StopMovementImmediately()
                                e.actor:K2_SetActorLocation(ep,false,{},true)
                                Pit.regroup(e)
                                e.lost=nil
                                e.born,e.attack=st.time,st.time+1.35
                            end
                        end
                    end
                    Pit.drive(p,st,e,ep,pos)
                elseif not e.noticed and st.time-e.born>0.6 then
                    local d=W.len(W.add(ep,pos,-1))
                    if d<cfg.NOTICE then
                        e.noticed=true
                        call(e.actor,"Gain Notice of Player")
                    end
                end
            end
        end
        if e.dead and e.throw then Pit.toss(st,e) end
        if e.dead and (e.retired or not e.actor or st.time-(e.diedAt or st.time)>cfg.CORPSE_TIME) then
            destroy(e)
            table.remove(st.enemies,i)
        end
    end
end

return E
