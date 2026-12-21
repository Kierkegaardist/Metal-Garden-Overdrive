-- Overdrive: The Colossus (M9) — The Iron Warden (Stock BP_MechaBoss Guardian).
-- Preloaded & pinned inside ExecuteInGameThread during C.preload (D-004, D-010).
-- Deploys on the broad Zone 3 Fore Crane Yard (clear of M4/M8 traversal routes)
-- once 2/4 fortress systems fall (or immediately under the `titan` mutator).
-- Rides the moving deck natively via CharacterMovement walking base (0 extra movers).
local W=require("world")
local L=require("colossus_loco")
local v,add,len=W.v,W.add,W.len

local Warden={}

Warden.BOSS_PATH="/Game/CustomContent/Blueprints/Boss/BP_MechaBoss.BP_MechaBoss_C"
Warden.AI_PATH="/Game/CustomContent/Blueprints/Boss/AI_MechaBoss.AI_MechaBoss_C"
Warden.PAD_OFF=v(3950,1040,355)
Warden.BASE_HP=900

local bossClass=nil

local function lookup(path)
    if not StaticFindObject then return nil end
    local obj=StaticFindObject(path)
    if not W.valid(obj) and LoadAsset then
        pcall(function() obj=LoadAsset(path) end)
        obj=StaticFindObject(path)
    end
    if W.valid(obj) then W.pin(obj) return obj end
    return nil
end

function Warden.preload()
    lookup(Warden.AI_PATH)
    bossClass=lookup(Warden.BOSS_PATH)
    W.flushPins()
    print("[Colossus] Iron Warden class ",W.valid(bossClass) and "ready" or "unavailable","\n")
    return W.valid(bossClass)
end

function Warden.setClassForTest(cls)
    bossClass=cls
end

local function destroyBoss(actor)
    if not W.valid(actor) then return end
    if ExecuteInGameThread then
        ExecuteInGameThread(function()
            if W.valid(actor) then
                pcall(function()
                    if actor["Disable Boss Fight"] then actor["Disable Boss Fight"](actor) end
                    actor:K2_DestroyActor()
                end)
            end
        end)
    else
        pcall(actor.K2_DestroyActor,actor)
    end
end

function Warden.build(m)
    local w={
        spawned=false,
        alive=false,
        defeated=false,
        actor=nil,
        hp=Warden.BASE_HP,
        maxHp=Warden.BASE_HP,
        nextAttack=0,
        attackIdx=0,
        partsBroken=0,
        partsSeen={},
        off=Warden.PAD_OFF,
        spawnedAt=nil,
    }
    m.warden=w
    return w
end

function Warden.reset(m)
    local w=m and m.warden
    if not w then return end
    if w.actor then destroyBoss(w.actor) w.actor=nil end
    local hpScale=(m.config and m.config.hpScale) or 1.0
    local titanMult=(m.mutator=="titan") and 1.25 or 1.0
    w.maxHp=math.floor(Warden.BASE_HP*hpScale*titanMult+0.5)
    w.hp=w.maxHp
    w.spawned=false
    w.alive=false
    w.defeated=false
    w.nextAttack=0
    w.attackIdx=0
    w.partsBroken=0
    w.partsSeen={}
    w.spawnedAt=nil
end

function Warden.clear(m)
    local w=m and m.warden
    if not w then return end
    if w.actor then destroyBoss(w.actor) w.actor=nil end
    m.warden=nil
end

function Warden.isActor(m,actor)
    local w=m and m.warden
    if not w or not w.alive or not W.valid(w.actor) or not W.valid(actor) then return false end
    return w.actor:GetAddress()==actor:GetAddress()
end

function Warden.spawn(p,m)
    local w=m and m.warden
    if not w or w.spawned or w.defeated then return false end
    if not W.valid(bossClass) or not p or not p.GetWorld then return false end
    local hp,hr=m:getHullFrame()
    -- Spawn 32 m above the Fore Crane Yard in crystal-clear open sky (well above crane gantry & cargo)
    -- so BP_MechaBoss's 10 m capsule never collides during SpawnActor, then seat cleanly onto the deck.
    local wp=L.localToWorld(add(w.off,v(0,0,3200)),hp,hr)
    local rot={Pitch=0,Yaw=(hr and hr.Yaw or 0)+180,Roll=0}
    local ok,boss=pcall(function() return p:GetWorld():SpawnActor(bossClass,wp,rot) end)
    if not ok or not W.valid(boss) then
        print("[Colossus] Iron Warden spawn failed ok=",ok,"\n")
        return false
    end
    pcall(function()
        local nm=boss.GetFullName and boss:GetFullName() or "?"
        local rc=boss.RootComponent
        local rnm=(rc and rc.IsValid and rc:IsValid() and rc.GetFullName) and rc:GetFullName() or "NIL"
        local p0=boss.K2_GetActorLocation and boss:K2_GetActorLocation()
        print(string.format("[Colossus] Warden spawned name=%s root=%s p0=(%.0f,%.0f,%.0f)\n",
            nm,rnm,p0 and p0.X or 0,p0 and p0.Y or 0,p0 and p0.Z or 0))
    end)
    -- Disable BP_MechaBoss's campaign Initial Jump Timeline (whose nil spline snaps to 0,0,0 every tick)
    -- and anchor it cleanly to hullRoot so it rides the moving Zone 3 Fore Yard with 0 drift & 0 extra movers!
    local okSetup,errSetup=pcall(function()
        local tl=boss["Initial Jump Timeline"]
        if W.valid(tl) then
            if tl.Stop then tl:Stop() end
            if tl.Deactivate then tl:Deactivate() end
            if tl.SetComponentTickEnabled then tl:SetComponentTickEnabled(false) end
        end
        if W.valid(boss.RootComponent) and boss.RootComponent.SetMobility then
            boss.RootComponent:SetMobility(2)
        end
        if W.valid(boss.CharacterMovement) then
            boss.CharacterMovement:StopMovementImmediately()
            boss.CharacterMovement.GravityScale=0
            if boss.CharacterMovement.SetMovementMode then boss.CharacterMovement:SetMovementMode(5,0) end
        end
    end)
    if not okSetup then print("[Colossus] Warden setup warn: ",errSetup,"\n") end
    local capH=320
    pcall(function()
        local ch=boss.CapsuleComponent and boss.CapsuleComponent:GetScaledCapsuleHalfHeight() or 0
        if ch>50 then capH=ch end
    end)
    w.capH=capH
    local feet=L.localToWorld(w.off,hp,hr)
    local placePos=add(feet,v(0,0,capH+20))
    local okPlace,errPlace=pcall(function()
        boss:K2_SetActorLocationAndRotation(placePos,rot,false,{},true)
    end)
    if not okPlace then print("[Colossus] Warden place warn: ",errPlace,"\n") end
    pcall(function()
        if W.valid(m.hullRoot) and boss.K2_AttachToActor then
            boss:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
        end
    end)
    pcall(function()
        if not W.valid(boss.Controller) and boss.SpawnDefaultController then
            boss:SpawnDefaultController()
        end
    end)
    -- Note: do NOT call "Begin Fighting Player" — in campaign it launches Initial Jump Timeline toward nil spline (0,0,0)!
    pcall(function()
        boss["Has Finished Initial Jump?"]=true
        boss["Is Boss Fight Disabled?"]=false
        boss["Starting Health"]=w.maxHp
        boss["Total Health"]=w.maxHp
        if boss["Enable Boss Fight"] then boss["Enable Boss Fight"](boss) end
        if boss["Start Fighting Player"] then boss["Start Fighting Player"](boss) end
    end)
    pcall(function()
        local tl=boss["Initial Jump Timeline"]
        if W.valid(tl) then
            if tl.Stop then tl:Stop() end
            if tl.SetComponentTickEnabled then tl:SetComponentTickEnabled(false) end
        end
        boss:K2_SetActorLocationAndRotation(placePos,rot,false,{},true)
    end)
    local actualLoc=boss.K2_GetActorLocation and boss:K2_GetActorLocation()
    if actualLoc then
        print(string.format("[Colossus] Warden seated at (%.0f,%.0f,%.0f) target=(%.0f,%.0f,%.0f)\n",
            actualLoc.X,actualLoc.Y,actualLoc.Z,placePos.X,placePos.Y,placePos.Z))
    end
    w.actor=boss
    w.spawned=true
    w.alive=true
    w.hp=w.maxHp
    w.spawnedAt=m.time or 0
    w.nextAttack=(m.time or 0)+2.2
    W.vfx(p,"megaBoom",wp,2.0)
    W.vfx(p,"dustWide",wp,3.2)
    W.fxAt(p,"roar",wp,0.78,0.96,"col_warden_roar")
    W.fxAt(p,"foghorn2",wp,0.72,0.92,"col_warden_horn")
    if m.announce then m:announce("IRON WARDEN DEPLOYED ON DORSAL YARD",4.0) end
    print(string.format("[Colossus] IRON WARDEN DEPLOYED (hp=%d, capH=%.0f, mutator=%s)\n",w.maxHp,w.capH or 180,m.mutator or "none"))
    return true
end

local function finishDefeat(p,m,w,wp)
    if not w or w.defeated then return end
    w.defeated=true
    w.alive=false
    w.hp=0
    local boss=w.actor
    local pos=wp or (W.valid(boss) and boss.K2_GetActorLocation and W.copy(boss:K2_GetActorLocation())) or m:getDeckPoint(w.off)
    if W.valid(boss) then
        pcall(function()
            if boss["Turn Off Core"] then boss["Turn Off Core"](boss) end
            if boss["Kill Character"] then boss["Kill Character"](boss) end
        end)
    end
    W.vfx(p,"megaBoom",pos,2.8)
    W.vfx(p,"mechBoom",pos,2.4)
    W.fxAt(p,"mechDeath",pos,0.85,0.96,"col_warden_death")
    W.fx(p,"reward",1.10,0.88,"col_warden_surge")

    -- Overdrive Surge reward: full heal, ammo refill, Colossus stagger, and -25% Crown Core HP!
    local tools=p and p.BP_PlayerTools
    if tools then
        if tools["Current Player Health"]~=nil then tools["Current Player Health"]=100 end
        if tools["Pistol Current Total Ammo Count"]~=nil then tools["Pistol Current Total Ammo Count"]=120 end
        if tools["Shotgun Current Total Ammo Count"]~=nil then tools["Shotgun Current Total Ammo Count"]=60 end
        if tools["Sniper Current Total Ammo Count"]~=nil then tools["Sniper Current Total Ammo Count"]=40 end
        if tools["Update Ammo Counter"] then pcall(tools["Update Ammo Counter"],tools) end
    end
    L.stagger(m.loco,2.8,-2.5,3.0)
    local dm=m.dismantle
    if dm and dm.crownCore and not dm.crownCore.destroyed then
        local shave=math.floor((dm.crownCore.maxHp or 360)*0.25+0.5)
        dm.crownCore.hp=math.max(40,(dm.crownCore.hp or 360)-shave)
        if dm.crownCore.info then dm.crownCore.info.hp=dm.crownCore.hp end
    end
    if dm then
        dm.splits=dm.splits or {}
        dm.splits.warden=m.time or 0
    end
    if m.stats then
        m.stats.wardenDefeated=true
        m.stats.defendersKilled=(m.stats.defendersKilled or 0)+1
    end
    if m.announce then m:announce("IRON WARDEN FELLED — OVERDRIVE SURGE!",4.5) end
    print(string.format("[Colossus] IRON WARDEN FELLED at %.1fs — full heal + Crown weakened 25%%\n",m.time or 0))
end

local function checkParts(p,m,w,boss)
    local flags={
        left="Has Left Missile Launcher been Destroyed?",
        right="Has Right Missile Launcher been Destroyed?",
        top="Has Top Melee Box been Destroyed?",
        bottom="Has Bottom Melee Box been Destroyed?",
        core="Has Core been Destroyed?",
    }
    for key,prop in pairs(flags) do
        if not w.partsSeen[key] then
            local ok,val=pcall(function() return boss[prop] end)
            if ok and val==true then
                w.partsSeen[key]=true
                w.partsBroken=w.partsBroken+1
                local pos=boss.K2_GetActorLocation and W.copy(boss:K2_GetActorLocation()) or m:getDeckPoint(w.off)
                W.vfx(p,"mechBoom",pos,1.4)
                W.fxAt(p,"impactLarge",pos,1.15,0.78,"col_warden_part_"..key)
            end
        end
    end
end

function Warden.hit(p,m,actor,damage,weapon,point,eye,charge,component)
    if not Warden.isActor(m,actor) then return false end
    local w=m.warden
    local boss=w.actor
    local coilPiercing=weapon=="coil" and (charge or 0)>=0.45
    local mult=(coilPiercing and 1.35 or 1.0)*((m.damageDealtMult) or 1.0)
    local dealt=math.max(1,damage*mult)
    local wp=point or (boss.K2_GetActorLocation and W.copy(boss:K2_GetActorLocation())) or m:getDeckPoint(w.off)

    -- Route into BP_MechaBoss native armor-part Take Damage for real hit flashes & part breaks.
    local dmgType=(weapon=="shotgun" and 3) or ((weapon=="slam" or weapon=="ordnance") and 2) or (weapon=="kick" and 1) or 0
    if boss["Take Damage"] then
        pcall(boss["Take Damage"],boss,dealt,wp,eye or wp,dmgType,component or boss.Mesh,false,false,false)
    end
    w.hp=math.max(0,w.hp-dealt)
    pcall(function()
        if boss["Total Health"]~=nil and boss["Total Health"]>w.hp then
            boss["Total Health"]=w.hp
        elseif boss["Total Health"]~=nil and boss["Total Health"]<w.hp then
            w.hp=math.max(0,boss["Total Health"])
        end
    end)
    W.vfx(p,"mechDmg",wp,1.15)
    W.fxAt(p,"mechDamage",wp,0.92,0.74,"col_warden_hit")
    if (coilPiercing or weapon=="slam" or weapon=="ordnance") and boss["Become Staggered"] then
        pcall(boss["Become Staggered"],boss)
    end
    checkParts(p,m,w,boss)
    local nativeDead=false
    pcall(function() nativeDead=boss["Is Dead?"]==true end)
    if w.hp<=0 or nativeDead then
        finishDefeat(p,m,w,wp)
    end
    return coilPiercing
end

function Warden.splash(p,m,center,radius,damage,source)
    local w=m and m.warden
    if not w or not w.alive or not W.valid(w.actor) then return false end
    local bp=w.actor.K2_GetActorLocation and W.copy(w.actor:K2_GetActorLocation())
    if not bp then return false end
    local d=add(bp,center,-1)
    if (d.X*d.X+d.Y*d.Y)<=radius*radius and math.abs(d.Z)<=1400 then
        Warden.hit(p,m,w.actor,damage,source or "ordnance",bp,center,0,w.actor.Mesh)
        return true
    end
    return false
end

function Warden.tick(p,m,pos,dt)
    local w=m and m.warden
    if not w or dt<=0 then return end

    -- Clear Warden cleanly if Collapse starts.
    if m.stage=="collapse" or m.stage=="escaped" or m.stage=="failed" then
        if w.alive and W.valid(w.actor) then
            destroyBoss(w.actor)
            w.actor=nil
            w.alive=false
        end
        return
    end

    -- Trigger condition: 2+ fortress systems destroyed OR immediate under `titan` mutator.
    if not w.spawned and not w.defeated then
        local dm=m.dismantle
        local broken=(dm and dm.broken) or 0
        local wantSpawn=(m.mutator=="titan" and (m.time or 0)>=1.2) or (broken>=2)
        if wantSpawn then
            Warden.spawn(p,m)
        end
        return
    end

    if not w.alive then return end
    local boss=w.actor
    if not W.valid(boss) then
        w.alive=false
        return
    end
    local nativeDead=false
    pcall(function() nativeDead=boss["Is Dead?"]==true end)
    if nativeDead or w.hp<=0 then
        finishDefeat(p,m,w)
        return
    end
    checkParts(p,m,w,boss)

    -- Keep Warden safely anchored on the broad Zone 3 Fore Crane Yard if its timeline/AI nudges it.
    local hp,hr=m:getHullFrame()
    local bp=boss.K2_GetActorLocation and W.copy(boss:K2_GetActorLocation())
    if bp then
        local q=L.worldToLocal(bp,hp,hr)
        if math.abs(q.X-w.off.X)>900 or math.abs(q.Y-w.off.Y)>900 or q.Z<120 or q.Z>2400 then
            pcall(function()
                if W.valid(boss["Initial Jump Timeline"]) and boss["Initial Jump Timeline"].Stop then
                    boss["Initial Jump Timeline"]:Stop()
                end
                if W.valid(boss.CharacterMovement) then
                    boss.CharacterMovement:StopMovementImmediately()
                    boss.CharacterMovement.GravityScale=0
                end
                local h=w.capH or 320
                local home=L.localToWorld(add(w.off,v(0,0,h+20)),hp,hr)
                boss:K2_SetActorLocationAndRotation(home,{Pitch=0,Yaw=(hr and hr.Yaw or 0)+180,Roll=0},false,{},true)
                if W.valid(m.hullRoot) and boss.K2_AttachToActor then
                    boss:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
                end
                bp=home
            end)
        end
    end

    -- Face player and fire native MechaBoss weapon salvos when in combat range.
    if pos and bp then
        local dist=len(add(pos,bp,-1))
        if dist<14500 then
            if boss["Orient Rotation to Player"] then
                pcall(boss["Orient Rotation to Player"],boss)
            end
            if (m.time or 0)>=(w.nextAttack or 0) then
                local pace=(m.mutator=="titan" or (m.dismantle and m.dismantle.crownExposed)) and 0.78 or 1.0
                w.nextAttack=(m.time or 0)+4.2*pace
                w.attackIdx=(w.attackIdx or 0)+1
                if dist<1400 and boss["Do Melee"] then
                    pcall(boss["Do Melee"],boss)
                elseif w.attackIdx%3==1 and boss["Start using Machine Gun"] then
                    pcall(boss["Start using Machine Gun"],boss)
                elseif w.attackIdx%3==2 and boss["Start using Missle Launchers"] then
                    pcall(boss["Start using Missle Launchers"],boss)
                elseif boss["Start Charging Missile Launcher"] then
                    pcall(boss["Start Charging Missile Launcher"],boss)
                end
            end
        end
    end
end

return Warden
