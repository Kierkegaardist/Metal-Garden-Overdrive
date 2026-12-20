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
function W.valid(a) return a and a:IsValid() end
local cache={}
local function asset(path,load)
    if W.valid(cache[path]) then return cache[path] end
    local name=path.."."..path:match("[^/]+$")
    local a=StaticFindObject(name)
    if load and not W.valid(a) then a=LoadAsset(name) end
    cache[path]=a
    return a
end
local materials={amber="Emissive_Orange",white="Emissive_White",iron="MetalRusted_02",
    deck="Metal_Floor_01",brace="MetalSupport"}
local industrial={concrete="ConcreteBuilding_04",oxide="Pipe_Orange_02",water="Water_01",grate="Metal_Floor_02",
    rust1="MetalRusted_01",rust3="MetalRusted_03",rust5="RustedMetal_05",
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
    cargoPod="/Game/CustomContent/Assets/Models/SM_CargoPod",
    cargoClaw="/Game/CustomContent/Assets/Models/SM_CargoPod_Claw_01",
    pipeComplex="/Game/CustomContent/Assets/LevelSections/SM_Bunker_Pipes_Complex",
    bigArray="/Game/CustomContent/Assets/Models/SM_BigArray_01",
    antenna="/Game/CustomContent/Assets/Models/SM_Antenna_Structure",
    beaconMesh="/Game/CustomContent/Assets/Models/SM_Beacon",
    lightHood="/Game/CustomContent/Assets/Models/SM_Light_01",
}
-- Loading a package synchronously from ReceiveTick can stall level streaming.
local dust="/Game/CustomContent/Assets/Particles/Environment/P_GroundDust"
local vfx={
    dust=dust,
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
local audio="/Game/CustomContent/Assets/Audio/"
-- Movement, grapple and nearby attackers share cues. Mix identical events once.
local last={}
local function soundPath(key) return sounds[key] or heavySounds[key] end
function W.fx(p,key,pitch,volume,channel)
    local path=soundPath(key)
    if not path then return end
    local id=channel or key
    local now=W.audioTime or 0
    if last[id] and now>=last[id] and now-last[id]<0.20 then return end
    last[id]=now
    local cue=asset(audio..path)
    if W.valid(cue) then
        StaticFindObject("/Script/Engine.Default__GameplayStatics"):PlaySound2D(p,cue,volume,pitch,0,nil,nil,false)
    end
end
function W.fxAt(p,key,pos,pitch,volume,channel)
    local path=soundPath(key)
    if not path then return end
    local id=channel or key
    local now=W.audioTime or 0
    if last[id] and now>=last[id] and now-last[id]<0.20 then return end
    last[id]=now
    local cue=asset(audio..path)
    if not W.valid(cue) then return end
    local gs=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local att=asset(attenuation)
    if not W.valid(att) then att=asset(wideAttenuation) end
    if pos and gs and gs.PlaySoundAtLocation then
        local ok=pcall(gs.PlaySoundAtLocation,gs,p,cue,pos,{},volume or 0.7,pitch or 1,0,W.valid(att) and att or nil,nil,nil,nil)
        if ok then return end
    end
    if gs and gs.PlaySound2D then
        gs:PlaySound2D(p,cue,volume or 0.7,pitch or 1,0,nil,nil,false)
    end
end
function W.vfx(p,key,pos,scale,rot)
    local path=vfx[key]
    if not path or not pos then return end
    local particle=asset(path)
    if not W.valid(particle) then return end
    local sc=scale or 1
    local gs=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    if not gs or not gs.SpawnEmitterAtLocation then return end
    local ok,comp=pcall(gs.SpawnEmitterAtLocation,gs,p,particle,pos,rot or {},v(sc,sc,sc),true,0,true)
    if ok then return comp end
end
function W.loopVfx(p,key,pos,scale,rot)
    local path=vfx[key]
    if not path or not pos then return end
    local particle=asset(path)
    if not W.valid(particle) then return end
    local sc=scale or 1
    local gs=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    if not gs or not gs.SpawnEmitterAtLocation then return end
    local ok,comp=pcall(gs.SpawnEmitterAtLocation,gs,p,particle,pos,rot or {},v(sc,sc,sc),false,0,true)
    if ok then return comp end
end
function W.stopVfx(comp)
    if not W.valid(comp) then return end
    if comp.Deactivate then pcall(comp.Deactivate,comp) end
    if comp.K2_DestroyComponent then pcall(comp.K2_DestroyComponent,comp,comp) end
end
function W.charge(p)
    local cue=asset(audio..sounds.charge)
    if W.valid(cue) then
        return StaticFindObject("/Script/Engine.Default__GameplayStatics"):SpawnSound2D(p,cue,0.06,0.65,0,nil,false,true)
    end
end
function W.wind(p)
    local cue=asset(audio..sounds.wind)
    if W.valid(cue) then
        return StaticFindObject("/Script/Engine.Default__GameplayStatics"):SpawnSound2D(p,cue,0.12,1.3,0,nil,false,true)
    end
end
function W.dust(p,s,pos,power)
    local floor=W.hit(p,pos,W.add(pos,v(0,0,-180)))
    local particle=asset(dust)
    if not floor or not W.valid(particle) then return end
    if W.valid(s.dust) then s.dust:K2_DestroyComponent(s.dust) end
    s.dust=StaticFindObject("/Script/Engine.Default__GameplayStatics"):SpawnEmitterAtLocation(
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
        for key,name in pairs(materials) do
            if course or key=="amber" or key=="brace" then asset("/Game/CustomContent/Assets/MaterialInstances/MI_"..name,true) end
        end
        asset("/Game/CustomContent/Assets/Audio/PlayerControllerSounds/AdditionalJumps_Cue",true)
        asset("/Game/CustomContent/Assets/Audio/EnvironmentSounds/Implant_click_Cue",true)
        for _,name in pairs(sounds) do asset(audio..name,true) end
        if course then s.ready=true end
    end)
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
    return b
end
function W.destroy(b) if W.valid(b) then b:K2_DestroyActor() end end
function W.line(p,s,a,b,width,mat)
    local d=W.add(b,a,-1)
    local mid=W.add(a,d,0.5)
    if not W.valid(s.rope) then s.rope=W.box(p,mid,v(1,1,1),mat or "amber",false) end
    local rot={Yaw=math.deg(math.atan(d.Y,d.X)),Pitch=math.deg(math.atan(d.Z,math.sqrt(d.X^2+d.Y^2))),Roll=0}
    s.rope:K2_SetActorLocationAndRotation(mid,rot,false,{},true)
    s.rope:SetActorScale3D(v(W.len(d)/100,width/100,width/100))
end
function W.hit(p,a,b,ignore,ignoredActors)
    local hit={}
    local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    if sys:LineTraceSingle(p,a,b,0,false,ignoredActors or (ignore and {p,ignore} or {p}),0,hit,true,{},{},0) then
        local component=hit.Component and hit.Component:get()
        return W.copy(hit.ImpactPoint),W.copy(hit.ImpactNormal),W.valid(component) and component:GetOwner() or nil,component
    end
end
function W.sound(p,pitch,boost)
    local cue=asset("/Game/CustomContent/Assets/Audio/"..(boost and
        "PlayerControllerSounds/AdditionalJumps_Cue" or "EnvironmentSounds/Implant_click_Cue"))
    if W.valid(cue) then
        StaticFindObject("/Script/Engine.Default__GameplayStatics"):PlaySound2D(p,cue,boost and 0.28 or 0.14,pitch,0,nil,nil,false)
    end
end
return W

