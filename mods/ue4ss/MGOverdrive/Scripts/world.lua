-- Runtime scenery. Never save actor handles across world transitions.
local W={}
function W.v(x,y,z) return {X=x,Y=y,Z=z} end
local v=W.v
function W.copy(a) return v(a.X,a.Y,a.Z) end
function W.add(a,b,k) k=k or 1 return v(a.X+k*b.X,a.Y+k*b.Y,a.Z+k*b.Z) end
function W.len(a) return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) end
function W.unit(a)
    local n=W.len(a)
    if n<0.001 then return v(0,0,0) end
    return v(a.X/n,a.Y/n,a.Z/n)
end
function W.valid(a) return a~=nil and a.IsValid~=nil and a:IsValid() end
local cache={}
local pinnedList,pinnedSet={},{}
function W.pin(obj)
    if not W.valid(obj) or not obj.GetAddress then return end
    local addr=obj:GetAddress()
    if pinnedSet[addr] then return end
    pinnedSet[addr]=true
    pinnedList[#pinnedList+1]=obj
end
function W.flushPins()
    if #pinnedList==0 or not FindFirstOf then return 0 end
    local gi=FindFirstOf("BP_GameInstance_C") or FindFirstOf("GameInstance")
    if not W.valid(gi) then return 0 end
    local merged,seen={},{}
    local okRead=pcall(function()
        local cur=gi.ReferencedObjects
        if cur and cur.ForEach then
            cur:ForEach(function(_,elem)
                local o=elem and elem:get()
                if W.valid(o) and o.GetAddress then
                    local a=o:GetAddress()
                    if not seen[a] then seen[a]=true merged[#merged+1]=o end
                end
            end)
        end
    end)
    for _,o in ipairs(pinnedList) do
        if W.valid(o) and o.GetAddress then
            local a=o:GetAddress()
            if not seen[a] then seen[a]=true merged[#merged+1]=o end
        end
    end
    local okWrite=pcall(function() gi.ReferencedObjects=merged end)
    if okWrite then return #merged end
    return okRead and 0 or -1
end
local function asset(path,load)
    if W.valid(cache[path]) then return cache[path] end
    if not StaticFindObject then return nil end
    local name=path.."."..path:match("[^/]+$")
    local a=StaticFindObject(name)
    if load and not W.valid(a) then a=LoadAsset(name) end
    if W.valid(a) then W.pin(a) end
    cache[path]=a
    return a
end
-- Unreal's own default objects live as long as the game does, so look each up once.
local lookup,engine
local function default(name)
    if lookup~=StaticFindObject then lookup,engine=StaticFindObject,{} end
    local o=engine[name]
    if o then return o end
    o=StaticFindObject("/Script/Engine.Default__"..name)
    if o and (not o.IsValid or o:IsValid()) then engine[name]=o end
    return o
end
-- Moving parts every frame. Any engine setter that can report a hit costs 40-60 us
-- to call from Lua, even for a part that stays put. Writing the relative transform and
-- letting SetAbsolute refresh the component is the same non-teleport move (same pose
-- for everything attached, same collision) for 10-25 us. See lab:perfglide.
local slots=setmetatable({},{__mode="k"})
local function glide(c,pos,rot)
    if pos then c.RelativeLocation=pos end
    if rot then c.RelativeRotation=rot end
    c:SetAbsolute(false,false,false)
end
-- World pose of a loose actor. A teleport always takes the engine's own road, and
-- anything attached to a parent does too.
function W.place(a,pos,rot,teleport)
    if not W.valid(a) then return end
    if teleport then slots[a]=nil
    else
        local s=slots[a]
        if not s then
            local c=a.RootComponent
            s={c=c}
            s.loose=W.valid(c) and c.SetAbsolute~=nil and not W.valid(c.AttachParent)
            slots[a]=s
        end
        if s.loose then return glide(s.c,pos,rot) end
    end
    if a.K2_SetActorLocationAndRotation then a:K2_SetActorLocationAndRotation(pos,rot,false,{},teleport==true) end
end
-- Pose of an attached mesh in its parent's frame. pos or rot may be nil to leave it.
-- A pose that has not visibly changed since the last one sent is not sent again.
local function near(a,b,x,y,z,by)
    return a and math.abs(a[x]-b[x])<by and math.abs(a[y]-b[y])<by and math.abs(a[z]-b[z])<by
end
function W.pose(a,pos,rot,force)
    if not W.valid(a) then return end
    local s=slots[a]
    if not s then
        local c=a.StaticMeshComponent
        s={c=c,quick=W.valid(c) and c.SetAbsolute~=nil}
        slots[a]=s
    end
    local c=s.c
    if s.quick then
        if not force and (not pos or near(s.pos,pos,"X","Y","Z",.02)) and (not rot or near(s.rot,rot,"Pitch","Yaw","Roll",.002)) then return end
        if pos then s.pos=W.copy(pos) end
        if rot then s.rot={Pitch=rot.Pitch,Yaw=rot.Yaw,Roll=rot.Roll} end
        return glide(c,pos,rot)
    end
    if not c then return end
    if pos and c.K2_SetRelativeLocation then c:K2_SetRelativeLocation(pos,false,{},true) end
    if rot and c.K2_SetRelativeRotation then c:K2_SetRelativeRotation(rot,false,{},true) end
end
-- A light under a parent, in its frame.
function W.poseLight(c,pos)
    if c.SetAbsolute then return glide(c,pos) end
    c:K2_SetRelativeLocation(pos,false,{},true)
end
local materials={amber="Emissive_Orange",white="Emissive_White",iron="MetalRusted_02",
    deck="Metal_Floor_01",brace="MetalSupport"}
local industrial={concrete="ConcreteBuilding_04",cement="Cement_71",cementDark="Cement_127",
    cementMoss="Cement+Moss_01",cementRust="Cement_143",cementBurn="Cement_55_burn",cementSlab="Cement_12",
    cementLight="Cement_06",metalBlack="Metal_18",
    oxide="Pipe_Orange_02",water="Water_01",grate="Metal_Floor_02",
    rust1="MetalRusted_01",rust3="MetalRusted_03",rust5="RustedMetal_05",
    metalAged="Metal_30",metalPatina="Metal_31",metalBeam="Metal_29",
    support2="MetalSupport_02",hullDark="Metal_04_Abs",hullLight="Metal_02_Abs",
    yellow="Metal_Yellow_01",yellowAbs="Metal_Yellow_Abs",stripes="IndustrialStripes_01",
    pipe="Pipe_Bunker",cable="Cable_01",mecha="Mecha",beacon="Beacon",godray="FakeGodray_01"}
local meshes={
    pillar="/Game/CustomContent/Assets/Models/SM_Megastructure_Pillar_01",
    triPillar="/Game/CustomContent/Assets/Models/SM_Triangle_Pillar",
    support="/Game/CustomContent/Assets/Models/SM_MetalSupport",
    beam="/Game/CustomContent/Assets/LevelSections/SM_MetalSupportBeam_01",
    tower="/Game/CustomContent/Assets/Models/SM_ElectricalTower_01",
    bridge="/Game/CustomContent/Assets/Models/SM_Bridge_Part_03",
    walkway="/Game/CustomContent/Assets/Models/SM_Walkway_01",
    railing="/Game/CustomContent/Assets/LevelSections/SM_Terrain_16_02_Railing",
    elevFrame="/Game/CustomContent/Assets/LevelSections/SM_ElevatorFrame",
    drill="/Game/CustomContent/Assets/Models/SM_Wall_Drill",
    gearLarge="/Game/CustomContent/Assets/Models/SM_Gear_Large",
    gearAncient="/Game/CustomContent/Assets/LevelSections/SM_Elevator_Ancient_Gear",
    engine="/Game/CustomContent/Assets/LevelSections/SM_LargeEngine",
    mechaEngine="/Game/CustomContent/Assets/Models/SM_Mecha_Engine",
    coreHatch="/Game/CustomContent/Assets/Enemies/Boss/SM_CoreHatch",
    ventBase="/Game/CustomContent/Assets/Models/SM_VentMachine_Base",
    ventFan="/Game/CustomContent/Assets/Models/SM_VentMachine_Fan",
    pump="/Game/CustomContent/Assets/Models/SM_Pump_Base",
    chimney="/Game/CustomContent/Assets/Models/SM_Chimney_01",
    chimney2="/Game/CustomContent/Assets/Models/SM_Chimney_02",
    cargoPod="/Game/CustomContent/Assets/Models/SM_CargoPod",
    cargoClaw="/Game/CustomContent/Assets/Models/SM_CargoPod_Claw_01",
    pipeComplex="/Game/CustomContent/Assets/LevelSections/SM_Bunker_Pipes_Complex",
    megaPipe1="/Game/CustomContent/Assets/Models/SM_Megastructure_Pipe_01",
    bunkerVent="/Game/CustomContent/Assets/Models/SM_BunkerVent_Outer_01",
    bunkerWires="/Game/CustomContent/Assets/LevelSections/SM_Bunker_Wires_Complex",
    ivy1="/Game/CustomContent/Assets/Foliage/SM_Ivy_01",
    ivy3="/Game/CustomContent/Assets/Foliage/SM_Ivy_03",
    ivy5="/Game/CustomContent/Assets/Foliage/SM_Ivy_05",
    moss1="/Game/CustomContent/Assets/Foliage/SM_Moss_01",
    cypress1="/Game/CustomContent/Assets/Foliage/SM_Tree_Cypress_01",
    cypress5="/Game/CustomContent/Assets/Foliage/SM_Tree_Cypress_05",
    cypress7="/Game/CustomContent/Assets/Foliage/SM_Tree_Cypress_07",
    shrub1="/Game/CustomContent/Assets/Foliage/SM_Shrub_01",
    shrub4="/Game/CustomContent/Assets/Foliage/SM_Shrub_04",
    wallStruct1="/Game/CustomContent/Assets/Models/SM_WallStructure_01",
    oldArch="/Game/CustomContent/Assets/LevelSections/SM_OldArch",
    bunkerFence="/Game/CustomContent/Assets/LevelSections/SM_Bunker_Fence_01",
    bigArray="/Game/CustomContent/Assets/Models/SM_BigArray_01",
    antenna="/Game/CustomContent/Assets/Models/SM_Antenna_Structure",
    beaconMesh="/Game/CustomContent/Assets/Models/SM_Beacon",
    lightHood="/Game/CustomContent/Assets/Models/SM_Light_01",
}
-- Loading a package synchronously from ReceiveTick can stall level streaming.
local dust="/Game/CustomContent/Assets/Particles/Environment/P_GroundDust"
local vfx={
    dust=dust,
    bayMist=dust.."_Waterfall",
    vapor=dust.."_Waterfall",
    plume=dust.."_Wider_Lighter",
    dustWide="/Game/CustomContent/Assets/Particles/Environment/P_GroundDust_Wider",
    excavate="/Game/CustomContent/Assets/Particles/Excavation/P_Excavation",
    fallingDirt="/Game/CustomContent/Assets/Particles/Excavation/P_FallingDirt",
    wallBreak="/Game/CustomContent/Assets/Particles/Excavation/P_WallBreakDown",
    mechDmg="/Game/CustomContent/Assets/Realistic_Starter_VFX_Pack_Vol2/Particles/Destruction/P_Damage_Mech",
    mechBoom="/Game/CustomContent/Assets/Realistic_Starter_VFX_Pack_Vol2/Particles/Explosion/P_MechDeathExplosion",
    megaBoom="/Game/CustomContent/Assets/Realistic_Starter_VFX_Pack_Vol2/Particles/Destruction/P_DestructionMegastructure",
    smoke="/Game/CustomContent/Assets/Realistic_Starter_VFX_Pack_Vol2/Particles/Smoke/P_Smoke_DamagedCore",
    steam="/Game/CustomContent/Assets/Realistic_Starter_VFX_Pack_Vol2/Particles/Smoke/P_Smoke_Stagger",
    sparks="/Game/CustomContent/Assets/Realistic_Starter_VFX_Pack_Vol2/Particles/Sparks/P_Sparks_BrokenFan",
}
local attenuation="/Game/CustomContent/Assets/Audio/EnemySounds/Horn_Attenuation"
local wideAttenuation="/Game/CustomContent/Assets/Audio/PlayerWeaponSounds/GrenadeExplosion_Attenuation"
local sounds={
    charge="EnvironmentSounds/Magic_Bonus_ElectricityLoop33",
    cylinder="PlayerWeaponSounds/GunshotRevolver_BW_57369",
    coil="PlayerWeaponSounds/ESM_Battle_Game_Weapon_Sniper_Rifle_Gunshot_2_Close_Short_One_Shot",
    ring="PlayerWeaponSounds/ESM_SG_fx_guns_gunshot_sniper_rifle_blast_metal_ring_03",
    skim="EnvironmentSounds/Cloth_Whoosh_A",air="EnvironmentSounds/Wind_Gust_Short",
    wind="EnvironmentSounds/WindTunnel_Cue",
    land="PlayerControllerSounds/Landed_Cue",reward="PlayerControllerSounds/Pickup_Cue"}
local heavySounds={
    horn="EnemySounds/Horn_Cue",alarm="EnvironmentSounds/Alarm_Cue",
    foghorn="EnvironmentSounds/Horn_Mountain_Call_A",
    foghorn2="EnvironmentSounds/Horn_Mountain_Call_B",
    bell="EnvironmentSounds/Bluezone_BC0251_heavy_metal_impact_factory_door_vibrating_02_03",
    thunder="EnvironmentSounds/Distant_Thunder",
    storm="EnvironmentSounds/Storm_Cue",
    musicPart1="Music/Lesser_Titanomachy_Part_1",
    musicPart2="Music/Lesser_Titanomachy_Part_2",
    stoneShake="EnvironmentSounds/Stone_Shake_Cue",
    machineFar="EnvironmentSounds/Machine_2_Movement_Cue_FarAway",
    heavyDoor="EnvironmentSounds/Heavy_Industrial_Door_Cue",
    metalScreech="EnvironmentSounds/METLFric_Screeching_Metal_Rub-11_MWSFX_TM",
    hoist="EnvironmentSounds/Cargo_Elevator_Cue",
    steamValve="EnvironmentSounds/Steam_Valve_Close_B",
    gear="EnvironmentSounds/Gear_Large_Cue",creak="EnvironmentSounds/Metal_Creak_01_Cue",
    creak2="EnvironmentSounds/Metal_Creak_02_Cue",creak3="EnvironmentSounds/Metal_Creak_03_Cue",
    impactLarge="EnvironmentSounds/Metal_Impact_Large_Cue",
    distantImpact="EnvironmentSounds/Metal_Impact_Distant_Cue",
    distantCannon="EnvironmentSounds/Distant_Cannon_Cue",
    explosion="EnvironmentSounds/Underground_Explosion_Cue",
    debris="EnvironmentSounds/Underground_Debris_Cue",
    hiss="EnvironmentSounds/Hiss_Cue",spark="EnvironmentSounds/Spark_Cue",
    blast="EnvironmentSounds/Electrical_Blast_Cue",
    mechStep="EnemySounds/Mech_Footsteps_Cue",waterSplash="EnemySounds/Mech_Water_Splash_Cue",
    roar="EnemySounds/Roar_Cue",
    mechDamage="EnemySounds/Mech_Damage_Cue",mechDeath="EnemySounds/Mech_Death_Cue",
    mechTrack="EnemySounds/Mech_Tracking_Cue",
    missileFire="EnemySounds/Missile_Launcher_Cue",missileHit="EnemySounds/Missile_Explosion_Cue",
}
local colossalWide={
    foghorn=true,foghorn2=true,horn=true,bell=true,thunder=true,
    mechStep=true,waterSplash=true,roar=true,mechDeath=true,explosion=true,
    distantCannon=true,distantImpact=true,stoneShake=true,machineFar=true,
    heavyDoor=true,metalScreech=true,alarm=true,
}
-- The ship's own noise: engines, steel and weather. It steps back while a heart is open, so
-- the beat carries. Warnings, blows and guns are never in here.
local bed={thunder=true,storm=true,machineFar=true,stoneShake=true,creak=true,creak2=true,creak3=true,
    metalScreech=true,gear=true,hoist=true,foghorn=true,foghorn2=true,horn=true,
    distantImpact=true}
W.duck=1
local audio="/Game/CustomContent/Assets/Audio/"
-- Movement, grapple and nearby attackers share cues. Mix identical events once.
local last={}
local function soundPath(key) return sounds[key] or heavySounds[key] end
function W.resetAudio() last={} W.duck=1 end
-- Preserve 3D directionality across the 200+ m Breakwater bay without stock
-- enemy attenuation cutting off distant colossal foghorns, bells, or footfalls.
function W.spatializeColossal(playerPos,soundPos,volume,wide)
    local vol=volume or 0.7
    if not wide or not playerPos or not soundPos then return soundPos,vol end
    local d=W.add(soundPos,playerPos,-1)
    local dist=W.len(d)
    if dist<=4500 then return soundPos,vol end
    local dir=W.unit(d)
    local projDist=math.min(5200,3200+(dist-4500)*0.08)
    local projPos=W.add(playerPos,dir,projDist)
    local falloff=dist>38000 and 0.15 or math.max(0.24,1-(dist-4500)/34000)
    return projPos,vol*falloff
end
function W.auditAudio()
    local loaded,missing,total=0,{},0
    for k,rel in pairs(heavySounds) do
        total=total+1
        if W.valid(asset(audio..rel)) then loaded=loaded+1 else missing[#missing+1]=k end
    end
    for k,rel in pairs(sounds) do
        total=total+1
        if W.valid(asset(audio..rel)) then loaded=loaded+1 else missing[#missing+1]=k end
    end
    table.sort(missing)
    return {
        loaded=loaded,total=total,missing=missing,
        attOk=W.valid(asset(attenuation)),
        wideAttOk=W.valid(asset(wideAttenuation)),
    }
end
function W.fx(p,key,pitch,volume,channel,cooldown)
    local path=soundPath(key)
    if not path then return end
    local id=channel or key
    local now=W.audioTime or 0
    local cd=cooldown or 0.20
    if last[id] and now>=last[id] and now-last[id]<cd then return end
    last[id]=now
    local cue=asset(audio..path)
    if W.valid(cue) then
        if W.duck<1 and bed[key] then volume=(volume or 0.7)*W.duck end
        default("GameplayStatics"):PlaySound2D(p,cue,volume,pitch,0,nil,nil,false)
    end
end
-- far=true carries any cue across the bay like the horns. far="tell" does the same and is never
-- turned down: that is for warnings and hearts.
function W.fxAt(p,key,pos,pitch,volume,channel,cooldown,far)
    local path=soundPath(key)
    if not path then return end
    local id=channel or key
    local now=W.audioTime or 0
    local cd=cooldown or 0.20
    if last[id] and now>=last[id] and now-last[id]<cd then return end
    last[id]=now
    local cue=asset(audio..path)
    if not W.valid(cue) then return end
    local gs=default("GameplayStatics")
    local wide=colossalWide[key]==true or far~=nil and far~=false
    local att=wide and asset(attenuation) or asset(wideAttenuation)
    if not W.valid(att) then att=wide and asset(wideAttenuation) or asset(attenuation) end
    local playPos,playVol=pos,volume or 0.7
    if W.duck<1 and far~="tell" and bed[key] then playVol=playVol*W.duck end
    if wide and pos and p and p.K2_GetActorLocation then
        local okLoc,pLoc=pcall(p.K2_GetActorLocation,p)
        if okLoc and pLoc then
            playPos,playVol=W.spatializeColossal(pLoc,pos,playVol,true)
        end
    end
    if playPos and gs and gs.PlaySoundAtLocation then
        local ok=pcall(gs.PlaySoundAtLocation,gs,p,cue,playPos,{},playVol,pitch or 1,0,W.valid(att) and att or nil,nil,nil,nil)
        if ok then return end
    end
    if gs and gs.PlaySound2D then
        gs:PlaySound2D(p,cue,playVol,pitch or 1,0,nil,nil,false)
    end
end
-- These stock effects can remain registered long after a burst,
-- especially off screen. Keep a bounded set owned by the current run.
-- The mist ring has its own lifetime and must never borrow these slots.
local limits={steam={36,2.1},vapor={30,1.6},plume={24,1.0},smoke={28,5.4},dustWide={24,1.9},excavate={8,2.4},
    sparks={36,1.25},mechDmg={14,1.15},wallBreak={10,2.4},mechBoom={10,2.6}}
local owner,pools
function W.scrapeBursts(m,active)
    if active and owner==m then return end
    if not active and owner~=m then return end
    if pools then
        for _,slots in pairs(pools) do
            for _,slot in ipairs(slots) do W.stopVfx(slot.comp) end
        end
    end
    owner=active and m or nil
    pools=active and {} or nil
end
function W.ageBursts(m)
    if owner~=m or m.time<(m.burstAt or 0) then return end
    m.burstAt=m.time+.12
    for _,slots in pairs(pools) do
        for _,slot in ipairs(slots) do
            if slot.untilTime and slot.untilTime<=m.time then
                slot.untilTime=nil
                if W.valid(slot.comp) then slot.comp:Deactivate() end
            end
        end
    end
end
local function burst(p,key,pos,scale,rot)
    local limit=limits[key]
    local slots=pools[key] or {}
    pools[key]=slots
    local oldest,slot
    for _,item in ipairs(slots) do
        if not item.untilTime then slot=item break end
        if not oldest or item.untilTime<oldest.untilTime then oldest=item end
    end
    if not slot and #slots>=limit[1] then slot=oldest end
    if not slot then slot={} slots[#slots+1]=slot end
    local c=slot.comp
    if W.valid(c) then
        if slot.untilTime then c:Deactivate() end
        c:K2_SetWorldLocationAndRotation(pos,rot or {},false,{},true)
        local k=scale or 1
        c:SetWorldScale3D(v(k,k,k))
        c.CustomTimeDilation=1
        c:Activate(true)
    else
        slot.comp=W.loopVfx(p,key,pos,scale,rot)
    end
    slot.untilTime=owner.time+limit[2]
    return slot.comp
end
-- The bay is one translucent sheet that sorts by its middle, far away. Left
-- alone it paints over any spray or fire that stands in front of it.
function W.overWater(c)
    if W.valid(c) and c.SetTranslucentSortPriority then c:SetTranslucentSortPriority(2) end
    return c
end
-- The stock dust blooms over more than a second. Run it fast for a jet.
function W.jet(p,key,pos,scale,rate)
    local c=W.vfx(p,key,pos,scale)
    if W.valid(c) then c.CustomTimeDilation=rate end
end
function W.vfx(p,key,pos,scale,rot)
    if owner and limits[key] and pos then return burst(p,key,pos,scale,rot) end
    local path=vfx[key]
    if not path or not pos then return end
    local particle=asset(path)
    if not W.valid(particle) then return end
    local sc=scale or 1
    local gs=default("GameplayStatics")
    if not gs or not gs.SpawnEmitterAtLocation then return end
    local ok,comp=pcall(gs.SpawnEmitterAtLocation,gs,p,particle,pos,rot or {},v(sc,sc,sc),true,0,true)
    if ok then return owner and W.overWater(comp) or comp end
end
function W.loopVfx(p,key,pos,scale,rot)
    local path=vfx[key]
    if not path or not pos then return end
    local particle=asset(path)
    if not W.valid(particle) then return end
    local sc=scale or 1
    local gs=default("GameplayStatics")
    if not gs or not gs.SpawnEmitterAtLocation then return end
    local ok,comp=pcall(gs.SpawnEmitterAtLocation,gs,p,particle,pos,rot or {},v(sc,sc,sc),false,0,true)
    if ok then return owner and W.overWater(comp) or comp end
end
function W.stopVfx(comp)
    if not W.valid(comp) then return end
    if comp.Deactivate then pcall(comp.Deactivate,comp) end
    if comp.K2_DestroyComponent then pcall(comp.K2_DestroyComponent,comp,comp) end
end
function W.charge(p)
    local cue=asset(audio..sounds.charge)
    if W.valid(cue) then
        return default("GameplayStatics"):SpawnSound2D(p,cue,0.06,0.65,0,nil,false,true)
    end
end
function W.wind(p)
    local cue=asset(audio..sounds.wind)
    if W.valid(cue) then
        return default("GameplayStatics"):SpawnSound2D(p,cue,0.12,1.3,0,nil,false,true)
    end
end
function W.spawnLoop(p,key,volume,pitch)
    local path=soundPath(key)
    if not path then return nil end
    local cue=asset(audio..path)
    if not W.valid(cue) then return nil end
    local gs=default("GameplayStatics")
    if not gs or not gs.SpawnSound2D then return nil end
    local ok,comp=pcall(gs.SpawnSound2D,gs,p,cue,volume or 0.28,pitch or 1.0,0,nil,false,true)
    if ok and W.valid(comp) then return comp end
    return nil
end
function W.dust(p,s,pos,power)
    local floor=W.hit(p,pos,W.add(pos,v(0,0,-180)))
    local particle=asset(dust)
    if not floor or not W.valid(particle) then return end
    if W.valid(s.dust) then s.dust:K2_DestroyComponent(s.dust) end
    s.dust=default("GameplayStatics"):SpawnEmitterAtLocation(
        p,particle,floor,{},v(power,power,power),true,0,true)
    s.dustEnd=s.time+0.38
end
function W.prepare(s,course)
    ExecuteInGameThread(function()
        asset("/Engine/BasicShapes/Cube",true)
        if s.arena and s.arena.industrial then
            asset("/Engine/BasicShapes/Cylinder",true)
            for _,name in pairs(industrial) do asset("/Game/CustomContent/Assets/MaterialInstances/MI_"..name,true) end
            for _,path in pairs(meshes) do asset(path,true) end
            for _,name in pairs(heavySounds) do asset(audio..name,true) end
            for _,path in pairs(vfx) do asset(path,true) end
            asset(attenuation,true)
            asset(wideAttenuation,true)
        end
        asset(dust,true)
        asset(vfx.steam,true)
        asset(audio..heavySounds.waterSplash,true)
        asset(audio..heavySounds.horn,true)
        asset(audio..heavySounds.impactLarge,true)
        asset(attenuation,true)
        asset(wideAttenuation,true)
        for key,name in pairs(materials) do
            if course or key=="amber" or key=="brace" then asset("/Game/CustomContent/Assets/MaterialInstances/MI_"..name,true) end
        end
        asset("/Game/CustomContent/Assets/Audio/PlayerControllerSounds/AdditionalJumps_Cue",true)
        asset("/Game/CustomContent/Assets/Audio/EnvironmentSounds/Implant_click_Cue",true)
        for _,name in pairs(sounds) do asset(audio..name,true) end
        local nPinned=W.flushPins()
        if nPinned>0 then print(string.format("[OD] pinned %d assets to GameInstance.ReferencedObjects\n",nPinned)) end
        if course then s.ready=true end
    end)
end
-- A lit slot of our own on somebody's mesh. The stock ember is far too bright, so the colour is
-- set through its tint. Returns the material, or nil when the kit has none.
function W.glow(comp,slot,r,g,b)
    local base=asset("/Game/CustomContent/Assets/MaterialInstances/MI_"..materials.amber)
    if not W.valid(base) or not comp.CreateDynamicMaterialInstance then return end
    local mid=comp:CreateDynamicMaterialInstance(slot,base,FName("None"))
    if not W.valid(mid) or not mid.SetVectorParameterValue then return end
    W.tint(mid,r,g,b)
    return mid
end
function W.tint(mid,r,g,b)
    if W.valid(mid) then mid:SetVectorParameterValue(FName("Color Tint"),{R=r,G=g,B=b,A=1}) end
end
-- The game's renderer pays for every lamp on every pixel it reaches, at four samples each. Two
-- dozen of them overlap under the keel, and that corner took 60 ms and more a frame. So near the
-- eye only the few that matter most burn. Lamps built dark (flashes, warnings) are never touched.
local steady={}
W.LAMPS_NEAR=8
function W.budgetLamps(pos,now)
    if not pos or now<(steady.at or 0) and now>=(steady.last or 0) then return end
    steady.at,steady.last=now+.2,now
    local near=steady.near or {} steady.near=near
    local n=0
    for i=#steady,1,-1 do
        local l=steady[i]
        if not W.valid(l.c) then table.remove(steady,i)
        else
            local at=l.c:K2_GetComponentLocation()
            local d=math.sqrt((at.X-pos.X)^2+(at.Y-pos.Y)^2+(at.Z-pos.Z)^2)
            -- What is burning keeps its place a little longer, so none flickers at the edge.
            l.key=(d/l.radius)*(l.off and 1.15 or 1)
            if d<l.radius+4500 then n=n+1 near[n]=l
            elseif l.off then l.off=nil l.c:SetVisibility(true,false) end
        end
    end
    for i=n+1,#near do near[i]=nil end
    table.sort(near,function(a,b) return a.key<b.key end)
    for i,l in ipairs(near) do
        local off=i>W.LAMPS_NEAR
        if off~=(l.off==true) then l.off=off or nil l.c:SetVisibility(not off,false) end
    end
end
function W.lamp(p,pos,warm,radius,intensity)
    local b=p:GetWorld():SpawnActor(StaticFindObject("/Script/Engine.PointLight"),pos,{})
    local c=b.PointLightComponent
    c:SetMobility(2)
    c:SetCastShadows(false)
    c:SetAttenuationRadius(radius or 2550)
    local color=type(warm)=="table" and warm
        or (warm and {R=1,G=0.46,B=0.16,A=1} or {R=0.48,G=0.78,B=1,A=1})
    c:SetLightColor(color,false)
    c:SetIntensity(intensity or 90000)
    if (intensity or 90000)>0 and c.SetVisibility then steady[#steady+1]={c=c,radius=radius or 2550} end
    return b
end
function W.spot(p,pos,rot,color,radius,intensity,outer,inner)
    local cls=StaticFindObject("/Script/Engine.SpotLight")
    if not W.valid(cls) or not p.GetWorld then
        return W.lamp(p,pos,color or true,radius,intensity)
    end
    local ok,b=pcall(function() return p:GetWorld():SpawnActor(cls,pos,rot or {}) end)
    if not ok or not W.valid(b) or not W.valid(b.SpotLightComponent) then
        return W.lamp(p,pos,color or true,radius,intensity)
    end
    local c=b.SpotLightComponent
    c:SetMobility(2)
    c:SetCastShadows(false)
    c:SetOuterConeAngle(outer or 14)
    c:SetInnerConeAngle(inner or 6)
    c:SetAttenuationRadius(radius or 7500)
    if c.SetVolumetricScatteringIntensity then pcall(c.SetVolumetricScatteringIntensity,c,3.5) end
    c:SetLightColor(color or {R=1,G=0.85,B=0.55,A=1},false)
    c:SetIntensity(intensity or 38000)
    return b
end
function W.mesh(p,key,pos,scale,rot,solid,mat)
    local path=meshes[key]
    local m=path and asset(path)
    local cls=W.valid(m) and p.GetWorld and StaticFindObject("/Script/Engine.StaticMeshActor")
    local ok,b=false,nil
    if W.valid(cls) then ok,b=pcall(function() return p:GetWorld():SpawnActor(cls,pos,rot or {}) end) end
    if not ok or not W.valid(b) or not W.valid(b.StaticMeshComponent) then
        if W.valid(b) then W.destroy(b) end
        local sz=type(scale)=="table" and v(scale.X*100,scale.Y*100,scale.Z*100) or v(100,100,100)
        return W.box(p,pos,sz,mat or "iron",solid,false,rot)
    end
    local c=b.StaticMeshComponent
    c:SetMobility(2)
    c:SetCollisionEnabled(solid and 3 or 0)
    c:SetStaticMesh(m)
    c:SetGenerateOverlapEvents(false)
    if mat then
        local matName=materials[mat] or industrial[mat]
        local mi=matName and asset("/Game/CustomContent/Assets/MaterialInstances/MI_"..matName)
        if W.valid(mi) then c:SetMaterial(0,mi) end
    end
    local sc=type(scale)=="table" and scale or v(scale or 1,scale or 1,scale or 1)
    b:SetActorScale3D(sc)
    return b
end
function W.box(p,pos,size,mat,solid,cylinder,pitch)
    local mesh=cylinder and asset("/Engine/BasicShapes/Cylinder") or asset("/Engine/BasicShapes/Cube")
    assert(W.valid(mesh),"Unreal primitive unavailable")
    local m=asset("/Game/CustomContent/Assets/MaterialInstances/MI_"..(materials[mat] or industrial[mat]))
    local rot=type(pitch)=="table" and pitch or (pitch and {Pitch=pitch,Yaw=0,Roll=0} or {})
    local b=p:GetWorld():SpawnActor(StaticFindObject("/Script/Engine.StaticMeshActor"),pos,rot)
    assert(W.valid(b),"spawn failed")
    local c=b.StaticMeshComponent
    c:SetMobility(2)
    c:SetCollisionEnabled(solid and 3 or 0)
    c:SetStaticMesh(mesh)
    c:SetGenerateOverlapEvents(false)
    if W.valid(m) then c:SetMaterial(0,m) end
    b:SetActorScale3D(v(size.X/100,size.Y/100,size.Z/100))
    if W.skin and not cylinder then W.skin(c,materials[mat] or industrial[mat],size) end
    return b
end
function W.destroy(b) if W.valid(b) then b:K2_DestroyActor() end end
function W.line(p,s,a,b,width,mat)
    local d=W.add(b,a,-1)
    local mid=W.add(a,d,0.5)
    if not W.valid(s.rope) then s.rope=W.box(p,mid,v(1,1,1),mat or "amber",false) end
    local rot={Yaw=math.deg(math.atan(d.Y,d.X)),Pitch=math.deg(math.atan(d.Z,math.sqrt(d.X^2+d.Y^2))),Roll=0}
    W.place(s.rope,mid,rot)
    s.rope:SetActorScale3D(v(W.len(d)/100,width/100,width/100))
end
function W.hit(p,a,b,ignore,ignoredActors)
    local hit={}
    local sys=default("KismetSystemLibrary")
    if sys:LineTraceSingle(p,a,b,0,false,ignoredActors or (ignore and {p,ignore} or {p}),0,hit,true,{},{},0) then
        local component=hit.Component and hit.Component:get()
        return W.copy(hit.ImpactPoint),W.copy(hit.ImpactNormal),W.valid(component) and component:GetOwner() or nil,component
    end
end
function W.sound(p,pitch,boost)
    local cue=asset("/Game/CustomContent/Assets/Audio/"..(boost and
        "PlayerControllerSounds/AdditionalJumps_Cue" or "EnvironmentSounds/Implant_click_Cue"))
    if W.valid(cue) then
        default("GameplayStatics"):PlaySound2D(p,cue,boost and 0.28 or 0.14,pitch,0,nil,nil,false)
    end
end
return W

