-- Overdrive: The Colossus (M5) — Zone-Tailored Fortress Garrison & Defenders.
-- Five archetypes (harpooner, climber, shield, tech, marksman) deployed onto
-- moving hull-local fortress decks, with reinforcements tied to two destructible
-- dorsal garrisons (fore & aft) and both M4 boiler crossings kept clear.
local W=require("world")
local L=require("colossus_loco")
local Threat=require("colossus_threat")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Crew={}

Crew.MAX_ALIVE=8
Crew.ACTOR_BUDGET=4
-- A shot goes where your course will be when it gets there, give or take this many seconds
-- of your own speed. Standing still, they do not miss.
Crew.ERROR=0.14
Crew.LULL2=1.4         -- Act 2 on: seconds between their shots, times this
Crew.BOLT={marksman=4000,harpooner=2500,shield=2100}

-- Hull-local spawn pads (cm relative to hullRoot, roof Z = 0, +X fore).
-- Every pad sits on a verified walkable deck clear of boiler crossings & ramps.
Crew.PADS={
    z1_cross_fore={off=v(2190,-1100,-4000),yaw=90,zone=1,side=1},
    z1_cross_aft={off=v(-2190,1100,-4000),yaw=-90,zone=1,side=-1},
    z3_quay_fore={off=v(1100,2700,355),yaw=-90,zone=3,side=1},
    z3_quay_aft={off=v(-1100,-2700,355),yaw=90,zone=3,side=-1},
    z3_yard_fore={off=v(3800,1100,355),yaw=180,zone=3,side=1},
    z3_yard_aft={off=v(-3800,-1100,355),yaw=0,zone=3,side=-1},
    z3_ruins_fore={off=v(4900,-1400,805),yaw=90,zone=3,side=1},
    z3_ruins_aft={off=v(-4900,1400,805),yaw=-90,zone=3,side=-1},
    z3_nest_fore={off=v(4500,2700,2755),yaw=-120,zone=3,side=1},
    z3_nest_aft={off=v(-4500,-2700,2755),yaw=60,zone=3,side=-1},
    z4_summit_e={off=v(200,-700,6805),yaw=180,zone=4,side=1},
    z4_summit_w={off=v(-1000,-700,6805),yaw=0,zone=4,side=-1},
}

local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function enableCol(a,flag)
    if W.valid(a) and a.SetActorEnableCollision then a:SetActorEnableCollision(flag) end
end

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

-- Build 2 destructible dorsal garrison bunkers on Zone 3 outer ruin terraces (0 moving roots).
function Crew.buildGarrisons(m,p,fixed)
    m.garrisons={}
    for _,s in ipairs({1,-1}) do
        local tag=s==1 and "_fore" or "_aft"
        local off=v(s*5600,-s*2200,960)
        local body=fixed(off,v(540,460,320),"hullDark","garrison"..tag)
        local beacon=fixed(v(s*5600,-s*2200,1170),v(160,160,120),"beacon")
        local info=m.tracked[body:GetAddress()]
        info.hp=220
        info.maxHp=220
        info.kind="garrison"
        local g={
            id="garrison"..tag,side=s,off=off,actor=body,beacon=beacon,
            info=info,hp=220,maxHp=220,destroyed=false,smokeAt=0,
        }
        info.obj=g
        m.garrisons[#m.garrisons+1]=g
    end
end

function Crew.resetGarrisons(m)
    local hpScale=(m.config and m.config.hpScale) or 1.0
    for _,g in ipairs(m.garrisons or {}) do
        local gHp=math.floor(220*hpScale+0.5)
        g.maxHp=gHp
        g.hp=gHp
        g.destroyed=false
        g.smokeAt=0
        if g.info then g.info.hp=gHp g.info.maxHp=gHp end
        hide(g.actor,false)
        enableCol(g.actor,true)
        hide(g.beacon,false)
        enableCol(g.beacon,true)
    end
end

function Crew.damageGarrison(p,m,g,dmg,weapon,point,charge)
    if not g or g.destroyed then return false end
    g.hp=math.max(0,g.hp-dmg)
    if g.info then g.info.hp=g.hp end
    local wp=point or m:getDeckPoint(g.off)
    W.vfx(p,"sparks",wp,1.1)
    W.fxAt(p,"mechDamage",wp,0.95,0.65,"gar_hit_"..g.id)
    if g.hp<=0 then
        g.destroyed=true
        if g.info then g.info.revision=(g.info.revision or 0)+1 end
        hide(g.actor,true)
        enableCol(g.actor,false)
        hide(g.beacon,true)
        enableCol(g.beacon,false)
        W.vfx(p,"mechBoom",wp,2.2)
        W.vfx(p,"wallBreak",wp,1.6)
        W.fxAt(p,"explosion",wp,0.82,0.88,"gar_boom_"..g.id)
        if m.stats then m.stats.garrisonsDestroyed=(m.stats.garrisonsDestroyed or 0)+1 end
        print("[Colossus] dorsal garrison destroyed: ",g.id,"\n")
    end
    return weapon=="coil" and (charge or 0)>=0.45
end

function Crew.start(p,st,machine)
    st.crew={
        machine=machine,
        stage=0,
        nextReinforce=18,
        reinforceIndex=0,
        z1Spawned=false,
        z3ForeSpawned=false,
        z3AftSpawned=false,
        z4Spawned=false,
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
    if machine and machine.stats then
        machine.stats.defendersKilled=(machine.stats.defendersKilled or 0)+1
    end
end

local function aliveCount(st)
    local n=0
    for _,e in ipairs(st.enemies or {}) do if not e.dead then n=n+1 end end
    return n
end

function Crew.deploy(p,st,spawnFn,padName,role)
    if aliveCount(st)>=Crew.MAX_ALIVE then return nil end
    local c=st.crew
    local m=c and c.machine
    local pad=Crew.PADS[padName]
    if not m or not pad then return nil end
    local wp=m:getDeckPoint(pad.off)
    local rel=add(wp,st.origin,-1)
    local _,hr=m:getHullFrame()
    local yaw=(hr and hr.Yaw or 0)+pad.yaw
    local hound=role=="climber"
    local d={rel.X,rel.Y,rel.Z,yaw,role=="marksman" and 1 or 0,hound=hound,role=role}
    local z={name="Colossus_"..padName,order=pad.zone or 1}
    local e=spawnFn(p,st,z,d)
    if not e or not W.valid(e.actor) then return nil end
    local a=e.actor
    m.crewUp=(m.crewUp or 0)+1          -- radio_scrape.lua listens in
    e.dredger=true
    e.colossus=true
    e.role=role
    e.pad=padName
    e.side=(st.spawned%2==0) and 1 or -1
    e.attack=st.time+1.5
    e.repairLine={}
    local hpMap={climber=55,harpooner=90,shield=165,tech=80,marksman=95}
    a["Total Health"]=hpMap[role] or 90
    e.startHealth=a["Total Health"]
    if role=="shield" then
        a:SetActorScale3D(v(1.18,1.18,1.18))
        local ep=W.copy(a:K2_GetActorLocation())
        local shield=m.spawnTransient and m.spawnTransient("riotShield",add(ep,v(0,75,0)),{Pitch=0,Yaw=yaw+90,Roll=0},v(118,22,168),"hullDark",true)
            or W.box(p,add(ep,v(0,75,0)),v(118,20,168),"hullDark",true)
        e.shield=shield
        m.shields=m.shields or {}
        m.shields[shield:GetAddress()]=e
    elseif role=="marksman" then
        a["Weapon"]=1
        if a["Equip Weapon"] then pcall(a["Equip Weapon"],a) end
    end
    return e
end

-- Shieldbearer riot plate hit routing: charged coil gun pierces & shatters; shotgun knocks back.
function Crew.hitShield(p,m,shieldActor,dmg,kind,point,eye,charge)
    local e=m.shields and W.valid(shieldActor) and m.shields[shieldActor:GetAddress()]
    if not e or e.dead or not W.valid(e.actor) then return false end
    if kind=="coil" and (charge or 0)>=0.4 then
        W.fxAt(p,"blast",point,1.15,0.68,"col_shield_pierce")
        W.vfx(p,"sparks",point,1.3)
        m.shields[shieldActor:GetAddress()]=nil
        W.destroy(shieldActor)
        e.shield=nil
        if m.stats then m.stats.pierceHits=(m.stats.pierceHits or 0)+1 end
        return true
    end
    W.fxAt(p,"ring",point,1.65,0.45,"col_shield_block")
    W.vfx(p,"sparks",point,0.65)
    if kind=="shotgun" and eye and e.actor.LaunchCharacter then
        local away=unit(v(point.X-eye.X,point.Y-eye.Y,0))
        e.actor:LaunchCharacter(v(away.X*560,away.Y*560,190),true,true)
    end
    return false
end

local function findDamagedTarget(m,ep)
    local best,bestPos,bestDist=nil,nil,4200
    for _,g in ipairs(m.garrisons or {}) do
        if not g.destroyed and g.hp>0 and g.hp<g.maxHp then
            local wp=m:getDeckPoint(g.off)
            local d=len(add(wp,ep,-1))
            if d<bestDist then best,bestPos,bestDist=g,wp,d end
        end
    end
    if best then return best,bestPos end
    if m.hazards then
        for _,pl in ipairs(m.hazards.plates or {}) do
            if not pl.cracked and pl.hp>0 and pl.hp<pl.maxHp then
                local wp=m:getDeckPoint(pl.off)
                local d=len(add(wp,ep,-1))
                if d<bestDist then best,bestPos,bestDist=pl,wp,d end
            end
        end
    end
    return best,bestPos
end

function Crew.tick(p,st,dt,pos,spawnFn,destroyFn)
    local c=st.crew
    if not c or not c.machine then return end
    local m=c.machine
    if m.stage=="collapse" or m.stage=="escaped" or m.stage=="failed" then return end
    if m.hunt and m.hunt.phase=="won" then return end      -- nobody else comes out
    local q=L.worldToLocal(pos,m:getHullFrame())

    -- Smoking wreckage on destroyed dorsal garrisons.
    for _,g in ipairs(m.garrisons or {}) do
        if g.destroyed and m.time>=(g.smokeAt or 0) then
            g.smokeAt=m.time+1.8
            W.vfx(p,"smoke",m:getDeckPoint(g.off),1.6)
        end
    end

    -- Zone-tailored wake triggers as the player boards & climbs the Colossus.
    local onHull=math.abs(q.X)<8200 and math.abs(q.Y)<6600
    if not c.z1Spawned and onHull and q.Z>-6800 then
        c.z1Spawned=true
        Crew.deploy(p,st,spawnFn,"z1_cross_fore","harpooner")
        Crew.deploy(p,st,spawnFn,"z1_cross_aft","harpooner")
    end
    if not c.z3ForeSpawned and onHull and q.Z>-500 and q.X>-1000 then
        c.z3ForeSpawned=true
        Crew.deploy(p,st,spawnFn,"z3_nest_fore","marksman")
        Crew.deploy(p,st,spawnFn,"z3_yard_fore","shield")
        Crew.deploy(p,st,spawnFn,"z3_ruins_fore","tech")
    end
    if not c.z3AftSpawned and onHull and q.Z>-500 and q.X<1000 then
        c.z3AftSpawned=true
        Crew.deploy(p,st,spawnFn,"z3_nest_aft","marksman")
        Crew.deploy(p,st,spawnFn,"z3_yard_aft","climber")
    end
    if not c.z4Spawned and onHull and q.Z>3200 then
        c.z4Spawned=true
        Crew.deploy(p,st,spawnFn,"z4_summit_e","shield")
        Crew.deploy(p,st,spawnFn,"z4_summit_w","harpooner")
    end

    -- Reinforcements tied to intact dorsal garrisons (halved when Garrison Hoists are dismantled).
    local hoistDown=m.dismantle and m.dismantle.byId and m.dismantle.byId.hoist and m.dismantle.byId.hoist.destroyed
    if onHull and q.Z>-1200 and m.time>=c.nextReinforce and aliveCount(st)<Crew.MAX_ALIVE-1 then
        local intact={}
        for _,g in ipairs(m.garrisons or {}) do
            if not g.destroyed and g.hp>0 and not (hoistDown and g.side==-1) then intact[#intact+1]=g end
        end
        if #intact>0 then
            c.nextReinforce=m.time+(hoistDown and 38 or 20)
            c.reinforceIndex=c.reinforceIndex+1
            local g=intact[((c.reinforceIndex-1)%#intact)+1]
            local suffix=g.side==1 and "_fore" or "_aft"
            local wave=c.reinforceIndex%3
            if wave==1 then
                Crew.deploy(p,st,spawnFn,"z3_yard"..suffix,"climber")
                Crew.deploy(p,st,spawnFn,"z3_quay"..suffix,"harpooner")
            elseif wave==2 then
                Crew.deploy(p,st,spawnFn,"z3_yard"..suffix,"shield")
                Crew.deploy(p,st,spawnFn,"z3_ruins"..suffix,"tech")
            else
                Crew.deploy(p,st,spawnFn,"z3_nest"..suffix,"marksman")
                Crew.deploy(p,st,spawnFn,"z3_yard"..suffix,"climber")
            end
            W.fxAt(p,"horn",m:getDeckPoint(g.off),1.25,0.52,"col_reinf_"..g.id)
        end
    end
end

local function stepSafe(p,e,ep,move,t)
    local a=e.actor
    if t>=(e.edgeAt or 0) then
        local probe=add(ep,move,220)
        e.edge=not W.hit(p,probe,add(probe,v(0,0,-420)),a)
        if e.edge then e.side=-e.side end
        e.edgeAt=t+0.18
    end
    if not e.edge then a:AddMovementInput(move,1,true) end
end

-- Where to point a shot that leaves in wait seconds and then flies at speed.
function Crew.aim(m,e,muzzle,pos,wait,speed)
    if not m or not m.path then return W.copy(pos) end
    local at=pos
    for _=1,2 do at=Threat.forecast(m,wait+len(add(at,muzzle,-1))/speed) or pos end
    e.shots=(e.shots or 0)+1
    local n=e.shots+13*(e.side or 1)+(e.actor.GetAddress and e.actor:GetAddress()%97 or 0)
    local a,b=n*2.399963,(n*0.618034)%1
    local miss=len(Threat.velocity(m))*Crew.ERROR*b
    return add(at,v(math.cos(a)*miss,math.sin(a)*miss,math.sin(a*1.7)*miss*.6))
end

-- A blocked view is looked at again a tenth of a second later, not every frame.
local function sees(p,e,from,to,t)
    if t<(e.blindUntil or 0) then return false end
    if not W.hit(p,from,to,e.actor) then return true end
    e.blindUntil=t+.1
    return false
end

function Crew.drive(p,st,e,ep,pos,dir,dist,ground,detour,damage)
    local a,t=e.actor,st.time
    local m=st.crew and st.crew.machine
    local cm=a.CharacterMovement
    local role=e.role or "harpooner"
    local spotted=m and m.hazards and m.hazards.spotted
    local delta=add(pos,ep,-1)
    local dist3=len(delta)
    local muzzle=add(add(ep,v(0,0,48)),dir,72)

    if role=="shield" and W.valid(e.shield) then
        local yaw=math.deg(math.atan(dir.Y,dir.X))
        local sPos=add(ep,v(dir.X*76,dir.Y*76,4))
        W.place(e.shield,sPos,{Pitch=0,Roll=0,Yaw=yaw+90})
    end
    -- The bell is down. They have seen what you do, and stop shooting.
    if m and m.hunt and m.hunt.phase=="won" then return end
    local second=m and m.hunt and (m.hunt.act or 1)>=2

    local hp=a["Total Health"]
    if hp<(e.hp or hp) then
        if e.lock then W.destroy(e.rope) e.rope,e.lock=nil,nil end
        e.attack=math.max(e.attack,t+0.95)
        e.interruptedUntil=t+1.6
    end
    e.hp=hp

    if role=="climber" then
        if e.bite then
            if t>=e.bite then
                if dist3<250 and not W.hit(p,ep,pos,a) then
                    if m then Threat.hit(p,m,pos,{kind="crew",damage=12,source=ep,cut=false}) else damage(p,pos,ep,12,1) end
                end
                e.bite=nil
                a:LaunchCharacter(v(-dir.X*360,-dir.Y*360,180),true,true)
            end
            return
        end
        if t>=e.attack and dist3<215 then
            e.bite=t+0.26
            e.attack=t+1.1
            if a["Play Melee Anim"] then a["Play Melee Anim"](a,false) end
            return
        end
        if ground then
            cm.MaxWalkSpeed=1040
            if delta.Z>160 and delta.Z<1550 and dist<1600 and t>=(e.leap or 0) and sees(p,e,ep,pos,t) then
                local spd=math.min(1250,dist*0.95)
                a:LaunchCharacter(v(dir.X*spd,dir.Y*spd,math.min(1280,760+delta.Z*0.45)),true,true)
                e.leap=t+2.1
                return
            end
            local mv=detour(p,e,ep,dir,t) or dir
            stepSafe(p,e,ep,mv,t)
        end
        return
    end

    if role=="tech" then
        local targetObj,targetPos=nil,nil
        if m and t>=(e.interruptedUntil or 0) then
            targetObj,targetPos=findDamagedTarget(m,ep)
        end
        if targetObj and targetPos and ground then
            cm.MaxWalkSpeed=320
            local toObj=add(targetPos,ep,-1)
            local objDist=len(toObj)
            if objDist>1150 then
                stepSafe(p,e,ep,unit(v(toObj.X,toObj.Y,0)),t)
                W.destroy(e.repairLine.rope) e.repairLine.rope=nil
            else
                cm:StopMovementImmediately()
                W.line(p,e.repairLine,add(ep,v(0,0,50)),targetPos,2.2,"amber")
                if t>=(e.repairTickAt or 0) then
                    e.repairTickAt=t+0.25
                    targetObj.hp=math.min(targetObj.maxHp,targetObj.hp+2.2)
                    if targetObj.info then targetObj.info.hp=targetObj.hp end
                    W.vfx(p,"sparks",targetPos,0.45)
                end
            end
            return
        else
            W.destroy(e.repairLine.rope) e.repairLine.rope=nil
        end
    end

    local isMarksman=role=="marksman"
    local isHarpooner=role=="harpooner"
    local rangeLimit=isMarksman and 9800 or 5400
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
            local hurts=isMarksman and 16 or (isHarpooner and 11 or 9)
            local bolt={
                pos=muzzle,source=ep,owner=a,dir=boltDir,
                speed=Crew.BOLT[role] or Crew.BOLT.shield,
                amount=0,           -- the harm goes through Threat.hit, below
                width=isHarpooner and 14 or 10,
                material=mat,expire=t+3.0,
            }
            -- A bullet spares the line. A harpoon takes you off it and drags you in.
            bolt.onHit=function(pl,ppos)
                Threat.hit(pl,m,ppos,{kind="crew",damage=hurts,source=ep,cut=isHarpooner,
                    impulse=isHarpooner and add(v(0,0,220),unit(add(ep,ppos,-1)),480) or nil})
            end
            st.bolts[#st.bolts+1]=bolt
            W.fxAt(p,"air",ep,isMarksman and 1.45 or 1.15,0.22,"col_crew_shot")
        end
        e.lock=nil
        -- In Act 2 the ship has an arm in the air, and they give it room.
        e.attack=t+(isMarksman and (spotted and 2.3 or 3.4) or (isHarpooner and 2.6 or 2.1))*(second and Crew.LULL2 or 1)
        return
    end

    if ground then
        cm.MaxWalkSpeed=role=="shield" and 290 or (isMarksman and 210 or 410)
        local stand=isMarksman and 3600 or (role=="shield" and 1200 or 1900)
        local push=math.max(-1.2,math.min(1.4,(dist-stand)/600))
        local move=unit(add(v(-dir.Y*e.side,dir.X*e.side,0),dir,push))
        stepSafe(p,e,ep,detour(p,e,ep,move,t) or move,t)
    end

    if t>=e.attack and dist3<rangeLimit and sees(p,e,muzzle,pos,t) then
        cm:StopMovementImmediately()
        local wait=isMarksman and (spotted and 1.0 or 1.55) or (isHarpooner and 0.78 or 0.62)
        if second and (m.hunt.phase=="turn" or Threat.clash(m,wait+dist3/(Crew.BOLT[role] or Crew.BOLT.shield))) then return end
        if m then m.crewSaw=(m.crewSaw or 0)+1 end
        e.lock=Crew.aim(m,e,muzzle,pos,wait,Crew.BOLT[role] or Crew.BOLT.shield)
        e.attack=t+wait
    end
end

return Crew
