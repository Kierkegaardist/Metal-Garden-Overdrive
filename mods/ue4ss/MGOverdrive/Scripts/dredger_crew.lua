-- The Dredger: deck-bound boarding defenders (no navmesh, verified clear of all legs/braces).
-- Five roles: harpooner, climber, shield (with pierceable front riot plate), tech, marksman.
local W=require("world")
local v,add,len,unit=W.v,W.add,W.len,W.unit
local Crew={}

local MAX_ALIVE=6

-- Verified safe stable deck spawn pads (>= 60 cm clear of twin legs, braces & subsystems).
local PADS={
    apronE={580,-1740,2045,90},
    apronW={-560,-1840,2045,75},
    viaduct={1520,-2420,2045,155},
    midC={0,-2500,3210,90},
    midE={780,-1880,3210,100},
    midW={-780,-1880,3210,80},
    upperW={-680,-1420,4730,85},
    upperE={680,-1420,4730,95},
    crown={0,-1820,6250,90},
}

local function destroyExtras(e,machine)
    if e.shield then
        if machine and machine.shields and W.valid(e.shield) then
            machine.shields[e.shield:GetAddress()]=nil
        end
        W.destroy(e.shield)
        e.shield=nil
    end
    if e.repairLine then
        W.destroy(e.repairLine.rope)
        e.repairLine.rope=nil
    end
    W.destroy(e.rope)
    e.rope=nil
end

function Crew.start(p,st,machine)
    st.crew={
        machine=machine,
        stage=0,
        nextReinforce=16,
        reinforceIndex=0,
        garrisoned=false,
    }
end

function Crew.stop(st)
    local c=st.crew
    local machine=c and c.machine
    for _,e in ipairs(st.enemies or {}) do
        destroyExtras(e,machine)
    end
    if machine then machine.shields={} end
    st.crew=nil
end

function Crew.kill(p,st,e,pos)
    local machine=st.crew and st.crew.machine
    destroyExtras(e,machine)
    if machine and machine.report then
        machine.report.defendersKilled=(machine.report.defendersKilled or 0)+1
    end
end

local function aliveCount(st)
    local n=0
    for _,e in ipairs(st.enemies or {}) do if not e.dead then n=n+1 end end
    return n
end

local function deploy(p,st,spawnFn,padName,role)
    if aliveCount(st)>=MAX_ALIVE then return end
    local pad=PADS[padName]
    if not pad then return end
    local hound=role=="climber"
    local d={pad[1],pad[2],pad[3],pad[4],role=="marksman" and 1 or 0,hound=hound,role=role}
    local z={name="Dredger_"..padName,order=1}
    local e=spawnFn(p,st,z,d)
    if not e or not W.valid(e.actor) then return end
    local a=e.actor
    e.dredger=true
    e.role=role
    e.pad=padName
    e.side=(st.spawned%2==0) and 1 or -1
    e.attack=st.time+1.6
    e.repairLine={}
    local hpMap={climber=48,harpooner=85,shield=155,tech=75,marksman=90}
    a["Total Health"]=hpMap[role] or 90
    e.startHealth=a["Total Health"]
    if role=="shield" then
        a:SetActorScale3D(v(1.18,1.18,1.18))
        local ep=W.copy(a:K2_GetActorLocation())
        local shield=W.box(p,add(ep,v(0,75,0)),v(118,20,168),"hullDark",true)
        e.shield=shield
        local m=st.crew and st.crew.machine
        if m then
            m.shields=m.shields or {}
            m.shields[shield:GetAddress()]=e
        end
    elseif role=="marksman" then
        a["Weapon"]=1
        if a["Equip Weapon"] then pcall(a["Equip Weapon"],a) end
    end
    return e
end

-- Called when a shield actor is hit by player weapons. Returns true if a charged coil pierces it.
function Crew.hitShield(p,m,shieldActor,dmg,kind,point,eye,charge)
    local e=m.shields and W.valid(shieldActor) and m.shields[shieldActor:GetAddress()]
    if not e or e.dead or not W.valid(e.actor) then return false end
    if kind=="coil" and (charge or 0)>=0.4 then
        W.fxAt(p,"blast",point,1.15,0.68,"shield_pierce")
        W.vfx(p,"sparks",point,1.3)
        e.shieldHits=(e.shieldHits or 0)+1
        if e.shieldHits>=1 then
            m.shields[shieldActor:GetAddress()]=nil
            W.destroy(shieldActor)
            e.shield=nil
            if m.report then m.report.pierceHits=(m.report.pierceHits or 0)+1 end
        end
        return true
    end
    W.fxAt(p,"ring",point,1.65,0.45,"shield_block")
    W.vfx(p,"sparks",point,0.65)
    if kind=="shotgun" and eye and e.actor.LaunchCharacter then
        local away=unit(v(point.X-eye.X,point.Y-eye.Y,0))
        e.actor:LaunchCharacter(v(away.X*520,away.Y*520,180),true,true)
    end
    return false
end

local function findDamagedTarget(m,ep)
    if not m or not m.subsystems then return nil end
    local best,bestDist=nil,2600
    for _,sub in pairs(m.subsystems) do
        if sub.id~="core" and sub.hp>0 and sub.hp<sub.maxHp and sub.pos then
            local d=len(add(sub.pos,ep,-1))
            if d<bestDist then best,bestDist=sub,d end
        end
    end
    return best
end

function Crew.tick(p,st,dt,pos,spawnFn,destroyFn)
    local c=st.crew
    if not c or not c.machine then return end
    local m=c.machine
    if m.stage=="collapse" or m.stage=="escaped" then
        for _,e in ipairs(st.enemies) do
            if not e.dead and W.valid(e.actor) then destroyExtras(e,m) end
        end
        return
    end
    local q=add(pos,m.origin,-1)
    if not c.garrisoned and (m.time>=5.5 or q.Z>1100) then
        c.garrisoned=true
        deploy(p,st,spawnFn,"apronE","harpooner")
        deploy(p,st,spawnFn,"midW","marksman")
    end
    local broken=m.brokenCount or 0
    if c.stage<1 and (q.Z>1850 or broken>=1) then
        c.stage=1
        deploy(p,st,spawnFn,"apronW","climber")
        deploy(p,st,spawnFn,"midC","shield")
    end
    if c.stage<2 and (q.Z>3000 or broken>=1) then
        c.stage=2
        deploy(p,st,spawnFn,"midE","tech")
        deploy(p,st,spawnFn,"upperW","marksman")
    end
    if c.stage<3 and (q.Z>4500 or broken>=2) then
        c.stage=3
        deploy(p,st,spawnFn,"upperE","shield")
        deploy(p,st,spawnFn,"crown","harpooner")
    end
    local reinforceAlive=m.subsystems.reinforce and m.subsystems.reinforce.hp>0
    if reinforceAlive and m.time>=c.nextReinforce and aliveCount(st)<MAX_ALIVE-1 then
        c.nextReinforce=m.time+(m.config and m.config.overclocked and 14 or 19)
        c.reinforceIndex=c.reinforceIndex+1
        local wave=c.reinforceIndex%3
        if wave==1 then
            deploy(p,st,spawnFn,"viaduct","climber")
            deploy(p,st,spawnFn,"viaduct","harpooner")
        elseif wave==2 then
            deploy(p,st,spawnFn,"viaduct","shield")
            deploy(p,st,spawnFn,"viaduct","tech")
        else
            deploy(p,st,spawnFn,"viaduct","marksman")
            deploy(p,st,spawnFn,"viaduct","climber")
        end
        W.fxAt(p,"horn",add(m.origin,v(1520,-2420,2200)),1.42,0.48,"reinf_horn")
    end
end

-- Safe edge-checked deck movement (prevents walking off ledges unless launched by player/machine).
local function stepSafe(p,e,ep,move,t)
    local a=e.actor
    if t>=(e.edgeAt or 0) then
        local probe=add(ep,move,210)
        e.edge=not W.hit(p,probe,add(probe,v(0,0,-380)),a)
        if e.edge then e.side=-e.side end
        e.edgeAt=t+0.18
    end
    if not e.edge then a:AddMovementInput(move,1,true) end
end

function Crew.drive(p,st,e,ep,pos,dir,dist,ground,detour,damage)
    local a,t=e.actor,st.time
    local m=st.crew and st.crew.machine
    local cm=a.CharacterMovement
    local role=e.role or "harpooner"
    local tracked=m and m.subsystems.tracker and m.subsystems.tracker.hp>0
    local delta=add(pos,ep,-1)
    local dist3=len(delta)
    local muzzle=add(add(ep,v(0,0,48)),dir,72)

    if role=="shield" and W.valid(e.shield) then
        local yaw=math.deg(math.atan(dir.Y,dir.X))
        local sPos=add(ep,v(dir.X*76,dir.Y*76,4))
        e.shield:K2_SetActorLocationAndRotation(sPos,{Pitch=0,Roll=0,Yaw=yaw+90},false,{},false)
    end

    local hp=a["Total Health"]
    if hp<(e.hp or hp) then
        if e.lock then W.destroy(e.rope) e.rope,e.lock=nil,nil end
        e.attack=math.max(e.attack,t+0.95)
        e.interruptedUntil=t+1.4
    end
    e.hp=hp

    if role=="climber" then
        if e.bite then
            if t>=e.bite then
                if dist3<245 and not W.hit(p,ep,pos,a) then damage(p,pos,ep,12,1) end
                e.bite=nil
                a:LaunchCharacter(v(-dir.X*360,-dir.Y*360,180),true,true)
            end
            return
        end
        if t>=e.attack and dist3<210 then
            e.bite=t+0.26
            e.attack=t+1.1
            if a["Play Melee Anim"] then a["Play Melee Anim"](a,false) end
            return
        end
        if ground then
            cm.MaxWalkSpeed=1040
            if delta.Z>160 and delta.Z<1450 and dist<1450 and t>=(e.leap or 0) and not W.hit(p,ep,pos,a) then
                local spd=math.min(1250,dist*0.95)
                a:LaunchCharacter(v(dir.X*spd,dir.Y*spd,math.min(1250,760+delta.Z*0.45)),true,true)
                e.leap=t+2.1
                return
            end
            local mv=detour(p,e,ep,dir,t) or dir
            stepSafe(p,e,ep,mv,t)
        end
        return
    end

    if role=="tech" then
        local targetSub=t>=(e.interruptedUntil or 0) and findDamagedTarget(m,ep)
        if targetSub and ground then
            cm.MaxWalkSpeed=320
            local toSub=add(targetSub.pos,ep,-1)
            local subDist=len(toSub)
            if subDist>950 then
                stepSafe(p,e,ep,unit(v(toSub.X,toSub.Y,0)),t)
                W.destroy(e.repairLine.rope) e.repairLine.rope=nil
            else
                cm:StopMovementImmediately()
                W.line(p,e.repairLine,add(ep,v(0,0,50)),targetSub.pos,2.2,"amber")
                if t>=(e.repairTickAt or 0) then
                    e.repairTickAt=t+0.25
                    targetSub.hp=math.min(targetSub.maxHp,targetSub.hp+1.8)
                    if m.updateIndicators then m:updateIndicators(targetSub) end
                    W.vfx(p,"sparks",targetSub.pos,0.45)
                end
            end
            return
        else
            W.destroy(e.repairLine.rope) e.repairLine.rope=nil
        end
    end

    local isMarksman=role=="marksman"
    local isHarpooner=role=="harpooner"
    local rangeLimit=isMarksman and 7600 or 4800
    if e.lock then
        cm.MaxWalkSpeed=0
        local wall=W.hit(p,muzzle,e.lock,a)
        local mat=isMarksman and "beacon" or "amber"
        W.line(p,e,muzzle,wall or e.lock,t>e.attack-0.2 and 2.2 or 1.1,mat)
        if t<e.attack then return end
        W.destroy(e.rope) e.rope=nil
        if not wall then
            if a["Play Gun Fire Anim"] then a["Play Gun Fire Anim"](a) end
            local boltDir=unit(add(e.lock,muzzle,-1))
            local bolt={
                pos=muzzle,source=ep,owner=a,dir=boltDir,
                speed=isMarksman and 3800 or (isHarpooner and 2450 or 2050),
                amount=isMarksman and 17 or (isHarpooner and 11 or 9),
                width=isHarpooner and 14 or 10,
                material=mat,expire=t+2.8,
            }
            if isHarpooner then
                bolt.onHit=function(pl,ppos)
                    local yank=unit(add(ep,ppos,-1))
                    pl.CharacterMovement:SetMovementMode(3,0)
                    pl.CharacterMovement.Velocity=add(v(0,0,280),yank,680)
                end
            end
            st.bolts[#st.bolts+1]=bolt
            W.fxAt(p,"air",ep,isMarksman and 1.45 or 1.15,0.22,"crew_shot")
        end
        e.lock=nil
        e.attack=t+(isMarksman and (tracked and 2.5 or 3.6) or (isHarpooner and 2.6 or 2.1))
        return
    end

    if ground then
        cm.MaxWalkSpeed=role=="shield" and 290 or (isMarksman and 210 or 410)
        local stand=isMarksman and 3200 or (role=="shield" and 1200 or 1800)
        local push=math.max(-1.2,math.min(1.4,(dist-stand)/600))
        local move=unit(add(v(-dir.Y*e.side,dir.X*e.side,0),dir,push))
        stepSafe(p,e,ep,detour(p,e,ep,move,t) or move,t)
    end

    if t>=e.attack and dist3<rangeLimit and not W.hit(p,muzzle,pos,a) then
        cm:StopMovementImmediately()
        local vel=p.CharacterMovement.Velocity
        local leadTime=isMarksman and (tracked and 0.28 or 0.08) or (isHarpooner and 0.18 or 0.10)
        e.lock=add(pos,vel,leadTime)
        e.attack=t+(isMarksman and (tracked and 1.05 or 1.65) or (isHarpooner and 0.78 or 0.62))
    end
end

return Crew
