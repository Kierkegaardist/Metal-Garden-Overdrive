-- Temporary loadout for the isolated challenge pawn. The native magazine
-- and reload animation remain authoritative for both conventional weapons.
local W=require("world")
local M=require("motion")
local L=require("colossus_loco")
local v,add=W.v,W.add
local A={}
-- Knee locks are shot from a swing, 30 to 60 m out, and the spent round is only seen a
-- frame after the trigger. That is about a degree of drift at 30 FPS. The revolver forgives
-- this much past the lock's own edge, on knee locks only, and only when it hit nothing better.
A.KNEE_AIM=1.5
A.KNEE_HALF={X=260,Y=120,Z=260}
local mag=" Current Amount of Bullets in Magazine"
local reserve=" Current Total Ammo Count"
local delay="Is Sniper in Recoil Delay?"
local maxCharge=1.15
local function refill(t)
    t["Pistol"..reserve]=120
    t["Shotgun"..reserve]=60
    t["Sniper"..reserve]=40
end

function A.start(p,s)
    local t=p.BP_PlayerTools
    -- The session guard restores the campaign's modifier on exit. Infinite
    -- ammo in the base game can skip magazine depletion altogether.
    local gi=FindFirstOf("BP_GameInstance_C")
    if W.valid(gi) then gi["Is Infinite Ammo On?"]=false end
    local gun={tools=t,shells=2,beam={},cooldown=0}
    s.gun=gun
    t["Pistol Magazine Size"]=6
    t["Shotgun Magazine Size"]=2
    t["Pistol"..mag]=6
    t["Shotgun"..mag]=2
    t["Sniper"..mag]=t["Sniper Magazine Size"]
    refill(t)
    -- Native pistol still consumes a round and plays the trigger animation.
    -- Only the single ray below owns its damage. Suppress stock sniper hits too.
    t["Pistol Range"]=1
    t["Pistol Damage Amount"]=0
    t["Pistol HipFire Bullets Angle"]=0
    t["Sniper Range"]=1
    t["Sniper Damage Amount"]=0
    -- Keep native shell consumption, firing animation and movement kick.
    -- The horizontal fan below owns all pellet hits.
    t["Shotgun Range"]=1
    t["Shotgun Number of Pellets in Shot"]=1
    t["Shotgun Damage Amount"]=0
    t["Update Ammo Counter"](t)
    gun.rounds=6
end
local function cancel(g)
    if W.valid(g.hum) then g.hum:Stop() end
    g.hum,g.start=nil,nil
end
function A.stop(s)
    local g=s.gun
    if not g then return end
    cancel(g)
    W.destroy(g.beam.rope)
    W.destroy(g.odLight)
    if W.valid(g.tools) then
        g.tools[delay]=false
    end
end

local function sight(p)
    local cam=p.Controller.PlayerCameraManager
    local r=cam:GetCameraRotation()
    local pitch,yaw=math.rad(r.Pitch),math.rad(r.Yaw)
    return W.copy(cam:GetCameraLocation()),
        v(math.cos(pitch)*math.cos(yaw),math.cos(pitch)*math.sin(yaw),math.sin(pitch)),yaw,pitch
end

-- One ray per horizontal slice. Stagger the heights to avoid gaps between
-- rows, with small per-shot variation that cannot bunch all pellets together.
local function fan(p,resolve,machine)
    local eye,forward,yaw,pitch=sight(p)
    local right=v(-math.sin(yaw),math.cos(yaw),0)
    local up=v(-math.sin(pitch)*math.cos(yaw),-math.sin(pitch)*math.sin(yaw),math.cos(pitch))
    local width,height=math.tan(math.rad(13)),math.tan(math.rad(3))
    local hits,partHits={},{}
    for i=0,17 do
        local x=(i-8.5+0.55*(math.random()-0.5))/9
        local z=((i*7)%18-8.5+0.7*(math.random()-0.5))/9
        local dir=W.unit(add(add(forward,right,width*x),up,height*z))
        local point,_,actor,comp=W.hit(p,eye,add(eye,dir,1650))
        if machine and W.valid(actor) then
            if machine.resolve then actor=machine:resolve(actor,point) end
            local target=machine.isTarget and machine:isTarget(actor)
                or (W.valid(machine.pin) and actor:GetAddress()==machine.pin:GetAddress())
            if target then
                local id=actor:GetAddress()
                -- Native Warden armor has multiple damage boxes on one actor.
                -- Do not credit an entire shell to the first pellet's box.
                local wd=machine.warden
                if wd and wd.alive and W.valid(wd.actor) and id==wd.actor:GetAddress() and W.valid(comp) then
                    id=comp:GetAddress()
                end
                local h=partHits[id] or {actor=actor,point=point,comp=comp,count=0}
                h.count=h.count+1
                partHits[id]=h
            end
        end
        local e=actor and resolve(actor)
        if e then
            local hit=hits[e] or {point=point,damage=0,pellets=0}
            hit.damage=hit.damage+11
            hit.pellets=hit.pellets+1
            hits[e]=hit
        end
    end
    -- Aimed shells can ring the Summit casting across the flying bridges.
    -- Only the first surface on the sight line can resonate. The normal
    -- pellet fan still owns all damage to enemies and other machinery.
    if machine and machine.traceBell and p.BP_PlayerTools["Is Aiming?"] then
        local point,actor,comp=machine:traceBell(p,eye,forward)
        if actor then
            local id=actor:GetAddress()
            partHits[id]=partHits[id] or {actor=actor,point=point,comp=comp,count=1}
        end
    end
    local odMult=(machine and machine.boss and (machine.time or 0)<(machine.boss.overdriveUntil or 0)) and (machine.boss.overdriveMult or 1.35) or 1.0
    local dmgMult=((machine and machine.damageDealtMult) or 1.0)*odMult
    for _,h in pairs(partHits) do
        if odMult>1 then W.vfx(p,"sparks",h.point,1.3) end
        machine:hit(p,h.actor,11*h.count*dmgMult,"shotgun",h.point,eye,nil,h.comp)
    end
    -- Resolve the whole shell before a death can open a path behind a target.
    for e,hit in pairs(hits) do
        local a=e.actor
        if W.valid(a) and not a["Is Dead?"] then
            a["Take Damage"](a,hit.damage*dmgMult,hit.point,eye,3,a.Mesh,false,false,false)
            -- Horizontal shotgun displaces groups on Dredger decks.
            if e.dredger and W.valid(a) and not a["Is Dead?"] and a.LaunchCharacter then
                local away=W.unit(v(hit.point.X-eye.X,hit.point.Y-eye.Y,0))
                local push=math.min(1180,320+hit.pellets*68)
                a:LaunchCharacter(v(away.X*push,away.Y*push,260+hit.pellets*18),true,true)
            end
        end
    end
end

local function headshot(a,origin,dir)
    local mesh=a.Mesh
    local head=mesh:GetSocketLocation(FName("Head"))
    local d=add(head,origin,-1)
    local along=M.dot(d,dir)
    return along>0 and W.len(add(d,dir,-along))<=19
end

-- The direction that meets a living knee lock, if the shot passes within KNEE_AIM of one in
-- plain view. nil leaves the shot alone.
function A.knee(p,machine,eye,dir,range,resolve)
    local legs=machine and machine.legActors
    if not legs or not machine.isTarget then return end
    local best,close=nil,math.cos(math.rad(A.KNEE_AIM))
    for _,leg in pairs(legs) do
        local a=leg.knee and leg.knee.actor
        if W.valid(a) and machine:isTarget(a) then
            local at=W.copy(a:K2_GetActorLocation())
            local rel=add(at,eye,-1)
            local along=M.dot(rel,dir)
            -- Cheap test first: nowhere near the line of fire.
            if along>0 and along<range+400 and W.len(add(rel,dir,-along))<400+along*0.03 then
                local r=a.K2_GetActorRotation and a:K2_GetActorRotation() or {}
                local rot={Pitch=r.Pitch or 0,Yaw=r.Yaw or 0,Roll=r.Roll or 0}
                local q=L.worldToLocal(add(eye,dir,along),at,rot)
                for axis,half in pairs(A.KNEE_HALF) do q[axis]=math.max(-half+15,math.min(half-15,q[axis])) end
                local to=add(L.localToWorld(q,at,rot),eye,-1)
                local n=W.len(to)
                local c=n>0 and n<=range and M.dot(to,dir)/n or -1
                if c>close then best,close={dir=v(to.X/n,to.Y/n,to.Z/n),actor=a},c end
            end
        end
    end
    if not best then return end
    local function struck(d)
        local point,_,actor=W.hit(p,eye,add(eye,d,range))
        if point and W.valid(actor) and machine.resolve then actor=machine:resolve(actor,point) end
        return actor
    end
    -- A true shot is never bent, nor is one at the crew or any other part that counts.
    local first=struck(dir)
    if W.valid(first) and (machine:isTarget(first) or resolve(first)) then return end
    local there=struck(best.dir)
    if W.valid(there) and there:GetAddress()==best.actor:GetAddress() then return best.dir end
end

local function shoot(p,s,resolve,charge,overcharged)
    local eye,dir=sight(p)
    local coil=charge~=nil
    local range=coil and 2400+13600*charge or 9500
    if s.machine and s.machine.reach then range=s.machine:reach(eye,dir,range) end
    if not coil then dir=A.knee(p,s.machine,eye,dir,range,resolve) or dir end
    local limit=coil and 1+math.floor(5*charge) or 1
    local finish=add(eye,dir,range)
    local ignore={p}
    local seen={}
    local odMult=(s.machine and s.machine.boss and (s.machine.time or 0)<(s.machine.boss.overdriveUntil or 0)) and (s.machine.boss.overdriveMult or 1.35) or 1.0
    local dmgMult=((s.machine and s.machine.damageDealtMult) or 1.0)*odMult
    local styleMult=(coil and overcharged and (charge or 0)>=0.45) and 1.25 or 1.0
    if styleMult>1 and s.machine and s.machine.stats then
        s.machine.stats.overchargeShots=(s.machine.stats.overchargeShots or 0)+1
    end
    -- Trace again from the eye, ignoring only actors actually pierced.
    -- Cover between two enemies is still tested on every pass.
    for n=1,limit do
        local point,_,actor,comp=W.hit(p,eye,finish,nil,ignore)
        if not point then break end
        local pierced
        if s.machine then
            local baseDmg=coil and (55+215*charge)*styleMult or 50
            pierced=s.machine:hit(p,actor,baseDmg*dmgMult,coil and "coil" or "revolver",point,eye,charge,comp)
            if odMult>1.01 then W.vfx(p,"sparks",point,1.6) end
        end
        local e=resolve(actor)
        if not e or seen[e] then
            if pierced and coil then
                if W.valid(actor) then ignore[#ignore+1]=actor end
                if n==limit then finish=point end
            else
                finish=point
                break
            end
        else
            seen[e]=true
            ignore[#ignore+1]=actor
            local amount
            if coil then
                amount=(55+215*charge)*styleMult*(0.91^(n-1))*dmgMult
            else
                local heavy=s.arena and s.arena.pack and not e.hound
                local base=heavy and 100 or math.max(1,e.startHealth or 100)
                amount=math.ceil(base*0.5)*(headshot(actor,eye,dir) and 2 or 1)*dmgMult
            end
            actor["Take Damage"](actor,amount,point,eye,0,actor.Mesh,false,false,false)
            if n==limit then finish=point end
        end
    end
    if not coil then
        W.fx(p,"cylinder",0.86,0.44)
        return
    end
    local g=s.gun
    local muzzle=add(add(eye,dir,55),v(0,0,-12))
    W.line(p,g.beam,muzzle,finish,(styleMult>1 and 2.4 or 1.8)+3*charge,odMult>1 and "amber" or "white")
    g.fade=s.time+0.09+0.055*charge
    W.fx(p,"coil",1.14-0.31*charge,0.58)
    W.fx(p,"ring",1.36-0.42*charge,0.17+0.26*charge)
    if styleMult>1 then
        W.fx(p,"blast",1.18,0.42,"coil_overcharge")
    end
end

-- Carry the dodge reward from the firing hand toward the native flash
-- socket. Follow recoil and weapon swaps without writing to the weapon mesh.
local function illuminate(p,g,m,t,grip)
    local b=m and m.boss
    local left=b and (b.overdriveUntil or 0)-(m.time or 0) or 0
    if left<=0 and not g.odLight then return end
    local mesh=p["Current Player Mesh Ref"]
    if left<=0 or t["Is Weapon Stowed?"] or not W.valid(mesh) then
        if g.odLight then W.destroy(g.odLight) g.odLight=nil end
        return
    end
    local classic=W.valid(p.PlayerMesh_Classic) and mesh:GetAddress()==p.PlayerMesh_Classic:GetAddress()
    local flash=classic and p.MuzzleFlash_Classic or p.MuzzleFlash_New
    local hand=mesh:GetSocketLocation(FName("hand_r"))
    local tip=W.valid(flash) and flash:K2_GetComponentLocation() or hand
    local delta=add(tip,hand,-1)
    local k=math.min(1,(4-left)/0.36)
    -- Long barrels put the flash beyond the receiver. Keep the highlight
    -- near the foregrip through recoil and preserve the pistol sweep.
    local weapon=t["Current Equipped Weapon"]
    local ads=t["Is Aiming?"] and (weapon==1 or weapon==2)
    local reach=weapon==2 and 0.43 or (ads and 0.34 or 0.55)
    local long=weapon==1 or weapon==2
    local travel=long and (0.23+(reach-0.23)*k) or (0.18+0.65*k)
    local wp=add(hand,delta,W.len(delta)<145 and travel or 0)
    local yaw=math.rad(p.Controller.PlayerCameraManager:GetCameraRotation().Yaw)
    wp=add(wp,v(math.sin(yaw),-math.cos(yaw),ads and 1.15 or 0.45),12)
    -- On a taut line the pulse runs down the cable into the glove first.
    local since=4-left
    if since<0.42 and grip and grip.latched and grip.anchor then
        local glove=grip.seated or hand
        local run=math.min(1,since/0.3)
        local far=add(glove,W.unit(add(grip.anchor,glove,-1)),math.min(900,W.len(add(grip.anchor,glove,-1))))
        wp=run<1 and add(far,add(glove,far,-1),run*run) or add(glove,add(wp,glove,-1),(since-0.3)/0.12)
    end
    if not W.valid(g.odLight) then
        g.odLight=W.lamp(p,wp,{R=1,G=0.74,B=0.27,A=1},78,0)
        -- It gilds the gun. Lit fog or steam would hang there as a glowing ball.
        local bulb=g.odLight.PointLightComponent
        if W.valid(bulb) and bulb.SetVolumetricScatteringIntensity then bulb:SetVolumetricScatteringIntensity(0) end
        if W.valid(bulb) and bulb.SetAffectTranslucentLighting then bulb:SetAffectTranslucentLighting(false) end
    end
    local a=g.odLight
    if W.valid(a) then
        a:K2_SetActorLocation(wp,false,{},true)
        local power=long and (520+260*(1-k)) or (1100+900*(1-k))
        if ads then power=power*(weapon==2 and 0.32 or 0.65) end
        a.PointLightComponent:SetIntensity(power*math.min(1,left/4))
    end
end

function A.tick(p,s,player,fire,blocked,resolve)
    s.machine=player.course and player.course.machine
    local g,t=s.gun,p.BP_PlayerTools
    local now=s.time
    illuminate(p,g,s.machine,t,player.grip)
    if g.fade and now>=g.fade then
        W.destroy(g.beam.rope)
        g.beam.rope,g.fade=nil,nil
    end
    local weapon=t["Current Equipped Weapon"]
    local rounds=t["Pistol"..mag]
    local ready=not blocked and not t["Is Reloading?"] and not t["Is Weapon Stowed?"]
        and t["Current Player Health"]>0 and player.time>=(player.flow and player.flow.meleeAt or 0)
    -- The spent round is the event. Recoil and magazine writes can land
    -- on separate frames, and auto-reload may already own the final shot.
    if weapon==0 and rounds<g.rounds and not blocked and t["Current Player Health"]>0 then
        shoot(p,s,resolve)
    end
    local shells=t["Shotgun"..mag]
    if weapon==1 and shells<g.shells and not blocked and t["Current Player Health"]>0 then
        fan(p,resolve,s.machine)
    end
    g.shells=shells
    g.rounds=rounds
    if t["Pistol"..reserve]<110 or t["Shotgun"..reserve]<54 then
        refill(t)
        t["Update Ammo Counter"](t)
    end
    -- Gate the stock instant shot while this slot is selected. Read the
    -- physical trigger independently so the release owns the discharge.
    if weapon==2 then
        t[delay]=true
        if t["Sniper"..mag]~=t["Sniper Magazine Size"] then
            t["Sniper"..mag]=t["Sniper Magazine Size"]
            t["Update Ammo Counter"](t)
        end
    elseif g.weapon==2 then t[delay]=false end
    player.coilCharge=0
    if weapon~=2 or not ready or player.prev.melee then
        cancel(g)
    elseif fire and not g.held and now>=g.cooldown then
        g.start=now
        g.stage=0
        g.hum=W.charge(p)
    end
    if g.start then
        local aerial=player.airborne or (player.grip and player.grip.latched)
        if aerial then g.overcharged=true end
        local effCharge=g.overcharged and (maxCharge/1.35) or maxCharge
        local q=math.min(1,(now-g.start)/effCharge)
        player.coilCharge=q
        if W.valid(g.hum) then
            g.hum:SetPitchMultiplier(0.65+1.32*q)
            g.hum:SetVolumeMultiplier(0.06+0.12*q)
        end
        local stage=1+math.floor(q*5)
        if stage>g.stage then
            g.stage=stage
            W.sound(p,0.74+0.21*stage,false)
        end
        if not fire then
            local over=g.overcharged
            g.overcharged=nil
            cancel(g)
            g.cooldown=now+0.54
            player.coilCharge,player.coilShot=0,q
            shoot(p,s,resolve,q,over)
            t["Play Fire Weapon Animation"](t)
        end
    end
    g.held,g.weapon=fire,weapon
end
return A
