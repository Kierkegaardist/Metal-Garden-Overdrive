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

-- A single hull-mounted flash follows the latest armor impact. Reuse
-- the light across pellets and leave enough decay for a sheared rack.
local function flash(m,w,wp,broken)
    local lamp=m.zone3 and m.zone3.hitLamp
    if not W.valid(lamp) or not W.valid(lamp.PointLightComponent) then return end
    local c=lamp.PointLightComponent
    local q=L.worldToLocal(wp,m:getHullFrame())
    c:K2_SetRelativeLocation(q,false,{},true)
    local power=broken and 125000 or 48000
    w.flashPower=math.max(w.flashPower or 0,power)
    c:SetIntensity(w.flashPower)
end

local function fade(m,w,dt)
    if not w.flashPower then return end
    local lamp=m.zone3 and m.zone3.hitLamp
    local power=w.flashPower*math.exp(-dt*12)
    if power<120 then power=0 end
    if W.valid(lamp) and W.valid(lamp.PointLightComponent) then
        lamp.PointLightComponent:SetIntensity(power)
    end
    w.flashPower=power>0 and power or nil
end

-- The right rack charges a direct salvo. The left raises its tubes
-- for a vertical strike. Use the actual Blueprint phases, including
-- attacks the Warden starts on its own after recovering from a stagger.
local function coolRack(m,w)
    if not w.hotRack then return end
    local lamp=m.zone3 and m.zone3.rackLamp
    if W.valid(lamp) and W.valid(lamp.PointLightComponent) then
        lamp.PointLightComponent:SetIntensity(0)
    end
    w.hotRack=nil
end

local function rackHeat(p,m,w,boss)
    local lamp=m.zone3 and m.zone3.rackLamp
    if not W.valid(lamp) or not W.valid(lamp.PointLightComponent) then return end
    local c=lamp.PointLightComponent
    local side
    if not boss["Is Staggered?"] then
        if not w.partsSeen.right and boss["Is Currently Updating Charge?"] then side="right"
        elseif not w.partsSeen.left and boss["Is Firing Vertical Missiles?"] then side="left" end
    end
    local hot=w.hotRack
    if not side then
        if hot then
            if hot.last and (w.partsSeen[hot.side] or boss["Is Staggered?"]) then
                W.vfx(p,"steam",L.localToWorld(hot.last,m:getHullFrame()),1.05)
            end
            coolRack(m,w)
        end
        return
    end
    if not hot or hot.side~=side then
        hot={side=side,start=m.time,sample=0,socket=FName(side=="right" and "MissleLauncher_R_01" or "MissleLauncher_L_01")}
        w.hotRack=hot
        c:SetLightColor(side=="right" and {R=1,G=.21,B=.035,A=1} or {R=1,G=.61,B=.16,A=1},false)
    end
    if m.time<hot.sample then return end
    hot.sample=m.time+.03
    local age=m.time-hot.start
    if age>9 then
        if hot.power then c:SetIntensity(0) hot.power=nil end
        return
    end
    local mesh=boss.Mesh
    if not W.valid(mesh) then coolRack(m,w) return end
    local wp=W.copy(mesh:GetSocketLocation(hot.socket))
    local q=L.worldToLocal(wp,m:getHullFrame())
    if len(add(q,w.off,-1))>2400 then c:SetIntensity(0) return end
    hot.last=q
    c:K2_SetRelativeLocation(q,false,{},true)
    local u
    if side=="right" then
        local duration=boss["Charge Time"] or 0
        u=duration>0 and (boss["Current Charge Time"] or 0)/duration or age/4
    else
        u=age/1.1
    end
    u=math.max(0,math.min(1,u))
    hot.power=12500+98000*u*u
    c:SetIntensity(hot.power)
end

function Warden.reset(m)
    local w=m and m.warden
    if not w then return end
    if w.actor then destroyBoss(w.actor) w.actor=nil end
    fade(m,w,10)
    coolRack(m,w)
    local hpScale=(m.config and m.config.hpScale) or 1.0
    local titanMult=(m.mutator=="titan") and 1.25 or 1.0
    w.maxHp=math.floor(Warden.BASE_HP*hpScale*titanMult+0.5)
    w.hp=w.maxHp
    w.spawned=false
    w.rackControl=nil
    w.alive=false
    w.defeated=false
    w.nextAttack=0
    w.attackIdx=0
    w.salvo=nil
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
    -- Stock launchers each have 650 HP. Shared body damage would kill
    -- the 900 HP guardian before the second rack can be disarmed.
    w.launcherMax={}
    for _,side in ipairs({"Left","Right"}) do
        local key=side.." Missile Launchers Health"
        local hp=boss[key]
        if type(hp)=="number" and hp>0 then
            w.launcherMax[side]=math.min(hp,math.floor(w.maxHp*.28+.5))
            boss[key]=w.launcherMax[side]
        end
    end
    -- AnimBP_Mecha starts in a pre-landing state. Its left-launcher state, whose
    -- Fire Missle notify spawns the vertical strike, is only reachable after the
    -- jump and landing states have played. Replay them in place.
    pcall(function()
        local an=boss.Mesh:GetAnimInstance()
        if W.valid(an) and an["Begin Jump Anim"] then
            an["Begin Jump Anim"](an)
            w.landAnimAt=(m.time or 0)+1.2
        end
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
    -- The high spawn point is only for collision clearance.
    W.vfx(p,"dustWide",feet,2.6)
    W.vfx(p,"steam",feet,1.8)
    flash(m,w,feet,true)
    W.fxAt(p,"roar",placePos,0.78,0.96,"col_warden_roar")
    W.fxAt(p,"foghorn2",feet,0.72,0.92,"col_warden_horn")
    if m.announce then m:announce("IRON WARDEN DEPLOYED ON DORSAL YARD",4.0) end
    print(string.format("[Colossus] IRON WARDEN DEPLOYED (hp=%d, capH=%.0f, mutator=%s)\n",w.maxHp,w.capH or 180,m.mutator or "none"))
    return true
end

local function finishDefeat(p,m,w,wp)
    if not w or w.defeated then return end
    coolRack(m,w)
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
    local loss=0
    if dm and dm.crownCore and not dm.crownCore.destroyed then
        local core=dm.crownCore
        -- Leave the finishing shot to the player. Never raise a wounded core.
        loss=math.min(math.max(0,core.hp-40),math.floor(core.maxHp*.25+.5))
        core.hp=core.hp-loss
        if core.info then core.info.hp=core.hp end
        if loss>0 and dm.crownExposed then
            local at=m:getDeckPoint(core.off)
            W.vfx(p,"sparks",at,2.1)
            W.vfx(p,"steam",at,2.6)
            W.fxAt(p,"stoneShake",at,.72,.74,"warden_crown")
            if m.zone4 then
                local rock=m.zone4.coreRock or {pitch=0,roll=0,pv=0,rv=0}
                rock.pv=math.min(80,rock.pv+72)
                m.zone4.coreRock=rock
            end
        end
    end
    if dm then
        dm.splits=dm.splits or {}
        dm.splits.warden=m.time or 0
    end
    if m.stats then
        m.stats.wardenDefeated=true
        m.stats.defendersKilled=(m.stats.defendersKilled or 0)+1
    end
    local payoff=loss>0 and string.format("CROWN -%.0f HP",loss) or "FULL REPAIR"
    if m.announce then m:announce("WARDEN FELLED  /  "..payoff.."  /  AMMO RESTORED",4.5) end
    print(string.format("[Colossus] IRON WARDEN FELLED at %.1fs, Crown damage %.2f\n",m.time or 0,loss))
end

local function checkParts(p,m,w,boss,impact)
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
                if (key=="right" or key=="left") and not w.rackControl
                    and boss["Use Missle Launcher"] and boss["Start using Missle Launchers"] then
                    -- After a rack breaks, the native recovery retriggers a
                    -- random timer in parallel with the director. A zero-time
                    -- SetTimer clears that delegate on this guardian alone.
                    boss["Missle launcher Min Firerate"]=0
                    boss["Missle launcher Max Firerate"]=0
                    boss["Start using Missle Launchers"](boss)
                    w.rackControl=true
                end
                local pos=impact or (boss.K2_GetActorLocation and W.copy(boss:K2_GetActorLocation())) or m:getDeckPoint(w.off)
                W.vfx(p,"sparks",pos,1.35)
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

    -- Take Damage destroys the hit box on the last shot. Identify it first.
    local rack
    if W.valid(component) and w.launcherMax then
        for side in pairs(w.launcherMax) do
            local box=boss["Collision Missile Launcher "..side]
            if W.valid(box) and box:GetAddress()==component:GetAddress() then rack=side break end
        end
    end
    -- Route into BP_MechaBoss native armor-part Take Damage for real hit flashes & part breaks.
    local dmgType=(weapon=="shotgun" and 3) or ((weapon=="slam" or weapon=="ordnance" or weapon=="cargo_drop") and 2) or (weapon=="kick" and 1) or 0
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
    if (coilPiercing or weapon=="slam" or weapon=="ordnance" or weapon=="cargo_drop") and boss["Become Staggered"] then
        pcall(boss["Become Staggered"],boss)
    end
    local previous=w.partsBroken
    checkParts(p,m,w,boss,wp)
    flash(m,w,wp,w.partsBroken>previous)
    if rack and w.hp>0 then
        local remaining=boss[rack.." Missile Launchers Health"]
        local label=string.upper(rack).." LAUNCHER"
        if remaining<=0 then
            label=w.partsSeen.left and w.partsSeen.right and "MISSILES OFFLINE" or label.." DESTROYED"
        else
            label=string.format("%s %d%%",label,math.ceil(100*remaining/w.launcherMax[rack]))
        end
        m.targetText=label
        m.targetUntil=m.time+2.5
    end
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

-- BP_MechaBoss traces strike markers against WorldStatic only, so on the Colossus
-- they land on the seabed (or at 0,0,0 when nothing static is below). Lift each new
-- marker onto the deck inside its 2 s fuse: its falling round spawns 10 000 above it.
-- The round then falls for about 3 s while the Colossus walks on, so carry it in the
-- hull frame to land on the marker the player was shown.
-- Destroyed actors stay in FindAllOf and pass IsValid until the next garbage
-- collection (up to a minute). A destroyed actor's root is unregistered.
local killed={}
local function live(a)
    if not W.valid(a) or killed[a:GetAddress()] then return false end
    local ok,reg=pcall(function()
        local root=a.RootComponent
        if not W.valid(root) or not root.IsRegistered then return true end
        return root:IsRegistered()
    end)
    return not ok or reg==true
end
local function kill(a)
    killed[a:GetAddress()]=true
    return pcall(function() a:K2_DestroyActor() end)
end
Warden.liveStrike=live

local function seatStrikes(p,m,w,boss,pos)
    local now=m.time or 0
    if boss["Is Firing Vertical Missiles?"]==true then w.strikeScanUntil=now+12 end
    if not w.strikeScanUntil or now>w.strikeScanUntil then w.seated=nil w.born=nil w.prevHull=nil return end
    if not FindAllOf or not pos then return end
    local hp,hr=m:getHullFrame()
    local prev=w.prevHull
    w.prevHull={W.copy(hp),hr and {Pitch=hr.Pitch,Yaw=hr.Yaw,Roll=hr.Roll}}
    w.born=w.born or {}
    local found,seen={},{}
    for _,d in ipairs(FindAllOf("BP_VerticalMissile_Damaging_C") or {}) do
        if W.valid(d) then seen[d:GetAddress()]=true end
        if live(d) then
            found[d:GetAddress()]=true
            local id=d:GetAddress()
            if not w.born[id] then
                w.born[id]=now
                -- The round only blocks WorldStatic and would fall through the
                -- deck (BlockAllDynamic) into the sea. Let it detonate on the hull.
                pcall(function() d.Box:SetCollisionResponseToChannel(1,2) end)
            end
            w.strikeScanUntil=math.max(w.strikeScanUntil,now+1)
            if now-w.born[id]>8 then
                local okD,errD=kill(d)
                if not w.destroyLogged then w.destroyLogged=true print(string.format("[Colossus] Warden clears spent strike round ok=%s %s\n",tostring(okD),tostring(errD))) end
            elseif prev then
                local q=L.worldToLocal(W.copy(d:K2_GetActorLocation()),prev[1],prev[2])
                d:K2_SetActorLocation(L.localToWorld(q,hp,hr),false,{},true)
            end
        end
    end
    -- Forget gone rounds so a new actor at a reused address starts fresh.
    for id in pairs(w.born) do if not found[id] then w.born[id]=nil end end
    w.seated=w.seated or {}
    found={}
    for _,mk in ipairs(FindAllOf("BP_MissileStrike_C") or {}) do
        if W.valid(mk) then seen[mk:GetAddress()]=true end
        if not live(mk) then mk=nil end
        if mk then
            found[mk:GetAddress()]=true
            w.strikeScanUntil=math.max(w.strikeScanUntil,now+1)
        end
        if mk and w.seated[mk:GetAddress()] and now-w.seated[mk:GetAddress()]>9 then
            -- A round that never hit anything leaves its marker behind.
            local okD,errD=kill(mk)
            if not w.markLogged then w.markLogged=true print(string.format("[Colossus] Warden clears stale strike marker ok=%s %s\n",tostring(okD),tostring(errD))) end
        elseif mk and not w.seated[mk:GetAddress()] then
            w.seated[mk:GetAddress()]=now
            local at=W.copy(mk:K2_GetActorLocation())
            if math.abs(at.X)<1 and math.abs(at.Y)<1 then
                at=add(pos,v(math.random(-700,700),math.random(-700,700),0))
            end
            local pt=W.hit(p,v(at.X,at.Y,pos.Z+600),v(at.X,at.Y,pos.Z-3000),nil,{p,boss,mk})
            if pt then
                pcall(function()
                    if mk.RootComponent and mk.RootComponent.SetMobility then mk.RootComponent:SetMobility(2) end
                    mk:K2_SetActorLocation(add(pt,v(0,0,2)),false,{},true)
                    if W.valid(m.hullRoot) then mk:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false) end
                end)
            end
        end
    end
    for id in pairs(w.seated) do if not found[id] then w.seated[id]=nil end end
    -- Once collected, an address can come back as a new strike.
    for id in pairs(killed) do if not seen[id] then killed[id]=nil end end
end
Warden.seatStrikes=seatStrikes

-- The campaign Blueprint can begin a charge outside our requested turn.
-- Sample motion rather than counting actors: spent rounds linger in the world.
function Warden.missilesActive(m)
    local w=m.warden
    if not w then return false end
    local now=m.time
    local a=w.alive and w.actor
    local valid=a and W.valid(a)
    local launch=valid and a["Is using Missle Launcher?"]==true
    local charging=valid and a["Is Currently Updating Charge?"]==true
    local vertical=valid and a["Is Firing Vertical Missiles?"]==true
    local s=w.salvo
    if not s then
        if not launch and not charging and not vertical then return false end
        s={positions={},sampleAt=0,untilTime=0}
        w.salvo=s
    end
    -- A damaged launcher can stay flagged after the attack has ended.
    s.launchAt=launch and (s.launchAt or now) or nil
    s.verticalAt=vertical and (s.verticalAt or now) or nil
    s.chargeAt=charging and (s.chargeAt or now) or nil
    -- The strike markers drop 2 s after the launch animation clears the flag.
    if s.wasVertical and not vertical then s.untilTime=math.max(s.untilTime,now+3.0) end
    s.wasVertical=vertical
    local busy=(charging and now-s.chargeAt<9) or (vertical and now-s.verticalAt<9)
        or (launch and now-s.launchAt<9)
    -- Charged volleys clear both flags at round one. Bridge the observed
    -- 0.5 s spacing plus a sampling interval and frame jitter.
    local quiet=0.85
    -- Only ever extend: motion samples must not cut short a longer hold.
    if busy then s.untilTime=math.max(s.untilTime,now+quiet) end
    if now>=s.sampleAt and FindAllOf then
        s.sampleAt=now+0.10
        local positions={}
        local function sample(class)
            for _,shot in ipairs(FindAllOf(class) or {}) do
                if W.valid(shot) then
                    local id=shot:GetAddress()
                    local pos=W.copy(shot:K2_GetActorLocation())
                    local prev=s.positions[id]
                    if not prev or len(add(pos,prev,-1))>1 then s.untilTime=math.max(s.untilTime,now+quiet) end
                    positions[id]=pos
                end
            end
        end
        sample("BP_Missile_Projectile_C")
        if vertical then s.vertical=true end
        if s.vertical then
            sample("BP_VerticalMissile_C")
            sample("BP_VerticalMissile_Damaging_C")
            -- Strike markers sit still for 2 s before the damaging rounds drop.
            -- A spent marker and stationary round can remain registered
            -- until cleanup. Hold each fuse separately, then let measured
            -- round motion above carry the reservation through impact.
            local markers={}
            for _,a in ipairs(FindAllOf("BP_MissileStrike_C") or {}) do
                if live(a) then
                    local id=a:GetAddress()
                    local born=s.markers and s.markers[id] or now
                    markers[id]=born
                    if now-born<3 then s.untilTime=math.max(s.untilTime,now+quiet) end
                end
            end
            s.markers=markers
        end
        s.positions=positions
    end
    if now<s.untilTime then return true end
    if not launch and not charging and not vertical then w.salvo=nil end
    return false
end

function Warden.tick(p,m,pos,dt)
    if m and m.warden then fade(m,m.warden,dt) end
    local w=m and m.warden
    if not w or dt<=0 then return end
    if w.hotRack and (not w.alive or not W.valid(w.actor) or m.stage=="collapse" or m.stage=="escaped" or m.stage=="failed") then coolRack(m,w) end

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
        local wantSpawn=require("colossus_hunt").has(m,"warden") and ((m.mutator=="titan" and (m.time or 0)>=1.2) or broken>=2)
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
    rackHeat(p,m,w,boss)
    local okSeat,errSeat=pcall(seatStrikes,p,m,w,boss,pos)
    if not okSeat and not w.seatErr then
        w.seatErr=true
        print("[Colossus] Warden strike seating error: "..tostring(errSeat).."\n")
    end
    if w.landAnimAt and (m.time or 0)>=w.landAnimAt then
        w.landAnimAt=nil
        pcall(function()
            local an=boss.Mesh:GetAnimInstance()
            if W.valid(an) and an["Begin Landing Anim"] then an["Begin Landing Anim"](an) end
        end)
    end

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
            -- Native attacks reject requests during stagger. Avoid consuming a
            -- turn until the guardian can actually respond.
            if not boss["Is Staggered?"] and (m.time or 0)>=(w.nextAttack or 0)
                and require("colossus_boss").claim(m,"warden",w) then
                local pace=(m.mutator=="titan" or (m.dismantle and m.dismantle.crownExposed)) and 0.78 or 1.0
                w.nextAttack=(m.time or 0)+4.2*pace
                w.attackIdx=(w.attackIdx or 0)+1
                if dist<1400 and boss["Do Melee"] then
                    pcall(boss["Do Melee"],boss)
                elseif (w.attackIdx%3==1 or (w.partsSeen.left and w.partsSeen.right)) and boss["Start using Machine Gun"] then
                    pcall(boss["Start using Machine Gun"],boss)
                elseif (w.partsSeen.left or w.partsSeen.right) and boss["Use Missle Launcher"] then
                    -- Start using ... just resets the random campaign timer.
                    -- Use ... selects the surviving arm and plays its animation.
                    pcall(boss["Use Missle Launcher"],boss)
                elseif (w.attackIdx%3==2 or w.partsSeen.right) and boss["Start using Missle Launchers"] then
                    pcall(boss["Start using Missle Launchers"],boss)
                elseif boss["Start Charging Missile Launcher"] then
                    pcall(boss["Start Charging Missile Launcher"],boss)
                end
            end
        end
    end
end

return Warden
