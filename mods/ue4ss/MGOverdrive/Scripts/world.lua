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
local industrial={concrete="ConcreteBuilding_04",oxide="Pipe_Orange_02",water="Water_01",grate="Metal_Floor_02"}
-- Loading a package synchronously from ReceiveTick can stall level streaming.
local dust="/Game/CustomContent/Assets/Particles/Environment/P_GroundDust"
local sounds={
    charge="EnvironmentSounds/Magic_Bonus_ElectricityLoop33",
    cylinder="PlayerWeaponSounds/GunshotRevolver_BW_57369",
    coil="PlayerWeaponSounds/ESM_Battle_Game_Weapon_Sniper_Rifle_Gunshot_2_Close_Short_One_Shot",
    ring="PlayerWeaponSounds/ESM_SG_fx_guns_gunshot_sniper_rifle_blast_metal_ring_03",
    skim="EnvironmentSounds/Cloth_Whoosh_A",air="EnvironmentSounds/Wind_Gust_Short",
    wind="EnvironmentSounds/WindTunnel_Cue",
    land="PlayerControllerSounds/Landed_Cue",reward="PlayerControllerSounds/Pickup_Cue"}
local audio="/Game/CustomContent/Assets/Audio/"
-- Movement, grapple and nearby attackers share cues. Mix identical events once.
local last={}
function W.fx(p,key,pitch,volume)
    local now=W.audioTime or 0
    if last[key] and now>=last[key] and now-last[key]<0.20 then return end
    last[key]=now
    local cue=asset(audio..sounds[key])
    if W.valid(cue) then
        StaticFindObject("/Script/Engine.Default__GameplayStatics"):PlaySound2D(p,cue,volume,pitch,0,nil,nil,false)
    end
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
function W.lamp(p,pos,warm)
    local b=p:GetWorld():SpawnActor(StaticFindObject("/Script/Engine.PointLight"),pos,{})
    local c=b.PointLightComponent
    c:SetMobility(2)
    c:SetCastShadows(false)
    c:SetAttenuationRadius(2550)
    c:SetLightColor(warm and {R=1,G=0.46,B=0.16,A=1} or {R=0.48,G=0.78,B=1,A=1},false)
    c:SetIntensity(90000)
    return b
end
function W.box(p,pos,size,mat,solid,cylinder,pitch)
    local mesh=cylinder and asset("/Engine/BasicShapes/Cylinder") or asset("/Engine/BasicShapes/Cube")
    assert(W.valid(mesh),"Unreal primitive unavailable")
    local m=asset("/Game/CustomContent/Assets/MaterialInstances/MI_"..(materials[mat] or industrial[mat]))
    local rot=pitch and {Pitch=pitch,Yaw=0,Roll=0} or {}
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
        return W.copy(hit.ImpactPoint),W.copy(hit.ImpactNormal),W.valid(component) and component:GetOwner() or nil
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

