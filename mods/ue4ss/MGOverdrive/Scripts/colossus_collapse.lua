-- Overdrive: The Colossus (M7) — The Great Collapse (Playable ~45–55 s Escape),
-- Cascading Multi-Zone Structural Failure, Coastal Escape Zones & Telemetry Report.
-- Adds 6 static coastal beacon/lamp actors (0 extra moving roots); temporary falling
-- debris chunks are strictly tracked and destroyed on reset/clear (zero actor leaks).
local W=require("world")
local L=require("colossus_loco")
local Records=require("records")
local Fall=require("colossus_fall")
local v,add,len=W.v,W.add,W.len

local Collapse={}

Collapse.DURATION=55.0
Collapse.ACTOR_BUDGET=6

local RED_LIGHT={R=0.95,G=0.06,B=0.02,A=1}
local EXIT_LIGHT={R=0.72,G=0.88,B=1.0,A=1}
local WARM_FURNACE={R=1.0,G=0.45,B=0.12,A=1}
local COOL_SLIT={R=0.42,G=0.70,B=0.92,A=1}

-- Verified Breakwater coastal landmarks from notes/colossus_bay_survey.md (rel to origin).
Collapse.EXITS={
    {name="beach",   rel=v(0, 0, 0),          radius=2200, minZ=-120},
    {name="viaduct", rel=v(-10000, -7000, 2498), radius=2200, minZ=2100},
    {name="cliff",   rel=v(-45000, 6000, 1392),  radius=2200, minZ=1050},
}

local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function enableCol(a,flag)
    if W.valid(a) and a.SetActorEnableCollision then a:SetActorEnableCollision(flag) end
end
local function place(a,pos,rot)
    if W.valid(a) and a.K2_SetActorLocationAndRotation then
        a:K2_SetActorLocationAndRotation(pos,rot or {Pitch=0,Yaw=0,Roll=0},false,{},false)
    end
end

local function setFurnaceLights(m,color,scaleInt)
    for _,fl in ipairs(m.furnaceLights or {}) do
        if W.valid(fl.actor) and W.valid(fl.actor.PointLightComponent) then
            local c=fl.actor.PointLightComponent
            local col=color or (fl.warm and WARM_FURNACE or COOL_SLIT)
            fl.sent,fl.hot=nil,nil
            if c.SetLightColor then c:SetLightColor(col,false) end
            if c.SetIntensity then c:SetIntensity((fl.baseInt or 12000)*(scaleInt or 1.0)) end
        end
    end
end

local function spawnDebris(p,co,pos,size,mat,vel,spin)
    local ok,actor=pcall(W.box,p,pos,size or v(280,220,160),mat or "hullDark",false,false,{Pitch=0,Yaw=0,Roll=0})
    if not ok or not W.valid(actor) then return nil end
    local d={
        actor=actor,
        pos=W.copy(pos),
        vel=vel or v(0,0,0),
        rot={Pitch=0,Yaw=0,Roll=0},
        spin=spin or v(85,60,45),
        age=0,
        ttl=8.0,
        splashed=false,
    }
    co.debris[#co.debris+1]=d
    return d
end

local function shearActor(p,m,co,actor,vel,size,mat)
    if not W.valid(actor) then return end
    hide(actor,true)
    enableCol(actor,false)
    co.sheared[#co.sheared+1]=actor
    local wp=actor.K2_GetActorLocation and W.copy(actor:K2_GetActorLocation()) or m:getDeckPoint(v(0,0,2000))
    W.vfx(p,"wallBreak",wp,2.2)
    W.vfx(p,"mechBoom",wp,2.0)
    local sp=v(9+(#co.sheared*7)%11,(#co.sheared*5)%9-4,14-(#co.sheared*13)%29)
    if Fall.loose(m,p,actor,vel or v(220,380,180),sp) then return end
    spawnDebris(p,co,wp,size or v(360,240,220),mat or "iron",vel or v(220,380,180),v(110,75,65))
end

-- A leg gives: everything drops, rolls and is caught again.
local function lurch(m,runState,k)
    local b=m.loco.suspension
    if b then b.hv=b.hv-260*k b.rv=b.rv+2.2*k b.pv=b.pv-1.1*k end
    if runState then runState.dip=math.max(runState.dip or 0,2.2*k) end
end

-- The forty-two metre load goes into the bay, falls and buckets and all, and
-- the bow springs up without it.
function Collapse.dropGrab(p,m,co)
    -- Already on the bottom: it was dropped as an anchor.
    if not W.valid(m.grab) or m.anchor and m.anchor.copy then return end
    local riders={}
    for _,j in ipairs(m.jaws or {}) do riders[#riders+1]=j.actor end
    if not Fall.loose(m,p,m.grab,v(0,0,-60),v(3,2,5),{com=v(0,0,-3700),riders=riders,force=1,radius=650,ttl=16}) then return end
    for _,a in ipairs({m.grab,table.unpack(riders)}) do
        hide(a,true)
        enableCol(a,false)
        co.sheared[#co.sheared+1]=a
    end
    local at=W.copy(m.grab:K2_GetActorLocation())
    W.vfx(p,"sparks",at,5)
    W.fxAt(p,"metalScreech",at,.5,1,"fall_grab")
    W.fxAt(p,"impactLarge",at,.5,1,"fall_grab_snap")
    local b=m.loco.suspension
    if b then b.pv=b.pv+4.5 end
end

function Collapse.build(m,p,keep)
    local co={
        active=false,
        escaped=false,
        failed=false,
        wreckage=false,
        wreckProgress=0,
        wreckSettled=false,
        wreckSmokeAt=0,
        wreckSparkAt=0,
        wreckSurfAt=0,
        duration=Collapse.DURATION,
        elapsed=0,
        left=Collapse.DURATION,
        beat=0,
        alarmAt=0,
        boomAt=0,
        groanAt=0,
        exitTaken=nil,
        exits={},
        sheared={},
        debris={},
        actorCount=0,
    }
    for _,spec in ipairs(Collapse.EXITS) do
        local wp=m:toWorld(spec.rel)
        local beacon=keep(W.mesh(p,"beaconMesh",add(wp,v(0,0,120)),v(4.2,4.2,3.6),nil,false))
        local lamp=keep(W.lamp(p,add(wp,v(0,0,340)),EXIT_LIGHT,2400,6000))
        hide(beacon,true)
        hide(lamp,true)
        co.actorCount=co.actorCount+2
        co.exits[#co.exits+1]={
            name=spec.name,
            rel=spec.rel,
            pos=wp,
            radius=spec.radius,
            minZ=spec.minZ,
            beacon=beacon,
            lamp=lamp,
        }
    end
    m.collapse=co
    return co
end

function Collapse.clearDebris(co)
    if not co then return end
    for _,d in ipairs(co.debris or {}) do
        Fall.destroy(d)
        W.destroy(d.actor)
    end
    co.debris={}
end

function Collapse.start(p,m)
    local co=m and m.collapse
    if not co or co.active or co.escaped then return false end
    local dur=(m.config and m.config.collapseTime) or Collapse.DURATION
    co.active=true
    co.escaped=false
    co.failed=false
    co.duration=dur
    co.elapsed=0
    co.left=dur
    co.beat=0
    co.alarmAt=0
    co.boomAt=2.2
    co.groanAt=1.5
    co.exitTaken=nil
    m.stage="collapse"
    L.setCollapse(m.loco,true,0)
    setFurnaceLights(m,RED_LIGHT,1.45)
    for _,ex in ipairs(co.exits) do
        hide(ex.beacon,false)
        hide(ex.lamp,false)
    end
    local crownPos=m:getDeckPoint(v(-400,-700,7450))
    W.vfx(p,"megaBoom",crownPos,3.6)
    W.vfx(p,"mechBoom",crownPos,3.0)
    W.fxAt(p,"mechDeath",crownPos,0.72,1.0,"col_collapse_death")
    W.fxAt(p,"foghorn",crownPos,0.62,1.0,"col_collapse_horn")
    W.fxAt(p,"alarm",crownPos,0.92,0.88,"col_collapse_alarm")
    print(string.format("[Colossus] GREAT COLLAPSE STARTED — %.0fs to escape to Breakwater coast/viaduct/cliffs!\n",dur))
    return true
end

function Collapse.printReport(m)
    if not m then return "" end
    local dm=m.dismantle or {}
    local co=m.collapse or {}
    local st=m.stats or {}
    local order=dm.order and #dm.order>0 and table.concat(dm.order,"->") or "none"
    local rec=m.lastRecord
    local medalStr=rec and string.format(" medal=%s pb=%.1fs%s",rec.medal,rec.bestTime or 0,rec.isNewBest and "(NEW)" or "") or ""
    local splitStr=dm.splits and (" splits="..Records.formatSplits(dm.splits)) or ""
    local line=string.format(
        "[Colossus] RUN REPORT config=%s mut=%s stage=%s time=%.1fs systems=%d(%s) legs=%d pins=%d covers=%d pierce=%d garrisons=%d plates=%d shortcuts=%d ord=%d slams=%d kicks=%d warden=%d kills=%d friendly=%d exit=%s left=%.1fs dmg=%d actors=%d movers=%d%s%s",
        (m.config and m.config.name) or "standard",
        m.mutator or "none",
        m.stage or "hunt",
        m.time or 0,
        dm.broken or 0,
        order,
        st.legsCrippled or 0,
        st.pinsSnapped or 0,
        st.coversRipped or 0,
        st.pierceHits or 0,
        st.garrisonsDestroyed or 0,
        st.platesCracked or 0,
        st.shortcutsBreached or 0,
        st.ordnanceDetonated or 0,
        st.slams or 0,
        st.reelKicks or 0,
        st.wardenDefeated and 1 or 0,
        st.defendersKilled or 0,
        st.friendlyKills or 0,
        co.exitTaken or "none",
        math.max(0,co.left or 0),
        math.floor(st.damageTaken or 0),
        m.spawnedActors or 0,
        m.lastMovingRoots or 0,
        medalStr,
        splitStr)
    print(line,"\n")
    return line
end

function Collapse.finishEscape(p,m,exitName)
    local co=m and m.collapse
    if not co or co.escaped then return false end
    co.escaped=true
    co.active=false
    co.wreckage=true
    -- From a deep roll it takes longer to come back up and lie still.
    co.wreckProgress=0
    co.wreckTime=4.5+2.5*L.lurch(m.loco.collapseProgress or 0)
    co.wreckSettled=false
    co.wreckSmokeAt=(m.time or 0)+0.6
    co.wreckSparkAt=(m.time or 0)+1.1
    co.wreckSurfAt=(m.time or 0)+2.0
    co.exitTaken=exitName or "coast"
    m.stage="escaped"
    L.setWreckage(m.loco,true,co.wreckProgress)
    setFurnaceLights(m,WARM_FURNACE,0.28)
    local hullPos=m:toWorld(m.loco.hullPos)
    W.fx(p,"reward",0.92,0.95,"col_escape_win")
    W.fxAt(p,"mechDeath",hullPos,0.62,0.92,"col_escape_boom")
    W.fxAt(p,"waterSplash",add(hullPos,v(0,0,-2400)),0.70,0.95,"col_escape_splash")
    W.vfx(p,"megaBoom",hullPos,3.8)
    local dm=m.dismantle or {}
    dm.splits=dm.splits or {}
    dm.splits.escape=m.time or 0
    local cfgName=(m.config and m.config.name) or "standard"
    m.lastRecord=Records.record("Colossus",m.time or 0,{
        variant=cfgName,
        stats=m.stats,
        order=dm.order and table.concat(dm.order,"->") or "",
        splits=dm.splits,
    })
    print("[Colossus] LIVING WRECKAGE — fallen titan settling in Breakwater bay; explore the ruins or press F8 to reset\n")
    Collapse.printReport(m)
    return true
end

function Collapse.failEscape(p,m)
    local co=m and m.collapse
    if not co or co.escaped or co.failed then return false end
    co.failed=true
    co.active=false
    co.left=0
    m.stage="failed"
    local hullPos=m:toWorld(m.loco.hullPos)
    W.vfx(p,"megaBoom",hullPos,4.0)
    W.fxAt(p,"explosion",hullPos,0.45,1.0,"col_submerge_boom")
    W.fxAt(p,"waterSplash",hullPos,0.58,1.0,"col_submerge_splash")
    print("[Colossus] GREAT COLLAPSE TIMER EXPIRED — Colossus submerged!\n")
    Collapse.printReport(m)
    local tools=p and p.BP_PlayerTools
    if tools and tools["Current Player Health"] and tools["Current Player Health"]>0 then
        tools["Current Player Health"]=0
    end
    return true
end

local function checkEscape(p,m,co,pos,ground)
    if not pos or not ground then return nil end
    -- Check if player is standing on a Colossus actor.
    local _,_,base=W.hit(p,pos,add(pos,v(0,0,-220)))
    if W.valid(base) and m.tracked and m.tracked[base:GetAddress()] then
        return nil
    end
    local relZ=pos.Z-(m.origin and m.origin.Z or 0)
    -- 1. Check the 3 lit coastal beacon zones first.
    for _,ex in ipairs(co.exits) do
        local dx=pos.X-ex.pos.X
        local dy=pos.Y-ex.pos.Y
        if dx*dx+dy*dy<=ex.radius*ex.radius and relZ>=ex.minZ then
            return ex.name
        end
    end
    -- 2. Any grounded Breakwater coastline/viaduct/cliff >= 120 m from hull center above water.
    local hullPos=m:toWorld(m.loco.hullPos)
    local hdx=pos.X-hullPos.X
    local hdy=pos.Y-hullPos.Y
    if relZ>=-150 and (hdx*hdx+hdy*hdy)>=12000*12000 then
        local bestName,bestDist="coast",1e18
        for _,ex in ipairs(co.exits) do
            local d=(pos.X-ex.pos.X)^2+(pos.Y-ex.pos.Y)^2
            if d<bestDist then bestDist,bestName=d,ex.name end
        end
        return bestName
    end
    return nil
end

function Collapse.tick(p,m,pos,ground,dt,runState)
    local co=m and m.collapse
    if not co or dt<=0 then return end

    -- Always update falling debris chunks even right after escape so they settle cleanly.
    local waterZ=(m.origin and m.origin.Z or 0)+L.SEABED_Z
    for i=#co.debris,1,-1 do
        local d=co.debris[i]
        d.age=d.age+dt
        if d.age>=d.ttl or not W.valid(d.actor) then
            Fall.destroy(d)
            W.destroy(d.actor)
            table.remove(co.debris,i)
        elseif d.real then
            Fall.tumble(m,p,d,pos,dt)
        else
            d.vel.Z=d.vel.Z-980*dt
            d.pos=add(d.pos,d.vel,dt)
            d.rot.Pitch=d.rot.Pitch+d.spin.X*dt
            d.rot.Yaw=d.rot.Yaw+d.spin.Y*dt
            d.rot.Roll=d.rot.Roll+d.spin.Z*dt
            if not d.splashed and d.pos.Z<=waterZ then
                d.splashed=true
                d.vel=v(d.vel.X*0.2,d.vel.Y*0.2,0)
                W.vfx(p,"dustWide",d.pos,2.6)
                W.fxAt(p,"waterSplash",d.pos,0.85,0.72,"col_debris_splash")
            end
            place(d.actor,d.pos,d.rot)
        end
    end

    if not co.active then
        -- Post-Collapse Living Wreckage: smoothly settle the capsized hull into the bay and
        -- keep smoking ruins, crackling sparks, and coastal surf alive while the player explores.
        if co.wreckage then
            if co.wreckProgress<1 then
                co.wreckProgress=math.min(1,co.wreckProgress+dt/(co.wreckTime or 4.5))
                L.setWreckage(m.loco,true,co.wreckProgress)
                if co.wreckProgress>=1 and not co.wreckSettled then
                    co.wreckSettled=true
                    local wp=m:toWorld(m.loco.hullPos)
                    W.vfx(p,"dustWide",v(wp.X,wp.Y,waterZ+60),5.2)
                    W.fxAt(p,"waterSplash",v(wp.X,wp.Y,waterZ+40),0.66,0.88,"col_wreck_settle_splash")
                    W.fxAt(p,"creak3",wp,0.46,0.82,"col_wreck_settle_groan")
                end
            end
            local tNow=m.time or 0
            if tNow>=(co.wreckSmokeAt or 0) then
                co.wreckSmokeAt=tNow+1.5
                local slot=(math.floor(tNow)%3)
                local off=(slot==0) and v(3200,-600,600) or ((slot==1) and v(-3200,800,700) or v(-400,-400,2600))
                W.vfx(p,"smoke",m:getDeckPoint(off),3.2)
            end
            if tNow>=(co.wreckSparkAt or 0) then
                co.wreckSparkAt=tNow+2.3
                local slot=(math.floor(tNow)%2)
                local off=(slot==0) and v(1600,1400,450) or v(-1800,-1200,520)
                W.vfx(p,"sparks",m:getDeckPoint(off),1.5)
            end
            if tNow>=(co.wreckSurfAt or 0) then
                co.wreckSurfAt=tNow+6.5
                local hp=m:toWorld(m.loco.hullPos)
                if not pos or len(add(pos,hp,-1))<28000 then
                    W.fxAt(p,"creak2",hp,0.52,0.45,"col_wreck_creak")
                    W.fxAt(p,"waterSplash",v(hp.X,hp.Y,waterZ+30),0.95,0.42,"col_wreck_surf")
                end
            end
        end
        return
    end

    co.elapsed=co.elapsed+dt
    co.left=math.max(0,co.duration-co.elapsed)
    local u=math.max(0,math.min(1,co.elapsed/math.max(1,co.duration)))
    L.setCollapse(m.loco,true,u)

    local hullPos=m:toWorld(m.loco.hullPos)
    -- Periodic alarm, hull groan & cascading structural explosions.
    if co.elapsed>=co.alarmAt then
        co.alarmAt=co.elapsed+4.2
        W.fxAt(p,"alarm",m:getDeckPoint(v(0,0,3200)),0.92+0.12*u,0.78,"col_col_alarm")
    end
    if co.elapsed>=co.groanAt then
        co.groanAt=co.elapsed+3.4
        local creakKey=(math.floor(co.elapsed)%3==0) and "creak2" or ((math.floor(co.elapsed)%3==1) and "creak3" or "creak")
        W.fxAt(p,creakKey,hullPos,0.52-0.12*u,0.86,"col_col_groan")
        if u>0.35 then W.fxAt(p,"metalScreech",hullPos,0.72-0.14*u,0.68,"col_col_screech") end
    end
    if co.elapsed>=co.boomAt then
        co.boomAt=co.elapsed+math.max(1.4,3.2-1.5*u)
        local rx=((math.floor(co.elapsed*17)%9)-4)*1100
        local ry=((math.floor(co.elapsed*11)%7)-3)*700
        local rz=400+((math.floor(co.elapsed*7)%4)*1400)
        local bp=m:getDeckPoint(v(rx,ry,rz))
        W.vfx(p,"mechBoom",bp,2.2+u)
        Fall.blast(m,p,bp,.8+u)
        W.fxAt(p,"explosion",bp,0.68-0.15*u,0.85,"col_col_boom")
        if runState and pos and len(add(pos,bp,-1))<22000 then
            runState.dip=math.max(runState.dip or 0,2.2+1.8*u)
        end
    end

    -- 5 Cascading Multi-Zone Structural Failure Beats (scaled to duration).
    local t1,t2,t3,t4,t5=co.duration*0.09,co.duration*0.25,co.duration*0.44,co.duration*0.64,co.duration*0.84
    if co.beat<1 and co.elapsed>=t1 then
        co.beat=1
        if W.valid(m.lens) then
            -- The lamp house goes over the side with its own glass still in it.
            local out=m:getDeckPoint(v(-920,3000,14860))
            local d=add(out,m:getDeckPoint(v(-920,-20,14860)),-1)
            Fall.loose(m,p,m.lens,v(d.X*.36,d.Y*.36,520),v(24,7,31),{force=1})
        end
        if m.zone4 and m.zone4.spire then
            shearActor(p,m,co,m.zone4.spire,v(180,520,260),v(420,420,1600),"iron")
        end
        W.fxAt(p,"debris",m:getDeckPoint(v(-400,-700,7600)),0.68,0.95,"col_beat1")
        W.fxAt(p,"foghorn",hullPos,0.56,0.95,"col_beat1_horn")
        W.fxAt(p,"thunder",hullPos,0.76,0.86,"col_beat1_thunder")
        print(string.format("[Colossus] collapse beat 1: Crown spire shearing off (%.0fs left)\n",co.left))
    elseif co.beat<2 and co.elapsed>=t2 then
        co.beat=2
        lurch(m,runState,1)
        Collapse.dropGrab(p,m,co)
        if m.zone4 and m.zone4.routes then
            for _,s in ipairs({1,-1}) do
                local rt=m.zone4.routes[s]
                if rt and rt.bridge then
                    shearActor(p,m,co,rt.bridge,v(s*340,420,120),v(900,500,120),"deck")
                end
            end
        end
        W.fxAt(p,"impactLarge",m:getDeckPoint(v(0,-1750,6800)),0.55,0.95,"col_beat2")
        W.fxAt(p,"metalScreech",m:getDeckPoint(v(0,-1750,6800)),0.78,0.82,"col_beat2_screech")
        print(string.format("[Colossus] collapse beat 2: Zone 4 flying bridges snapped (%.0fs left)\n",co.left))
    elseif co.beat<3 and co.elapsed>=t3 then
        co.beat=3
        lurch(m,runState,1.3)
        if m.zone4 and m.zone4.routes then
            for _,s in ipairs({1,-1}) do
                local rt=m.zone4.routes[s]
                if rt and rt.pads and rt.pads[5] then
                    shearActor(p,m,co,rt.pads[5],v(s*480,360,80),v(1100,600,140),"yellow")
                end
                if rt and rt.flights and rt.flights[4] then
                    shearActor(p,m,co,rt.flights[4],v(s*420,-340,60),v(1400,600,120),"grate")
                end
            end
        end
        W.fxAt(p,"roar",hullPos,0.62,0.95,"col_beat3_roar")
        W.fxAt(p,"stoneShake",hullPos,0.66,0.92,"col_beat3_stone")
        W.fxAt(p,"creak3",hullPos,0.48,0.92,"col_beat3_creak")
        print(string.format("[Colossus] collapse beat 3: Upper bell towers buckling & legs giving way (%.0fs left)\n",co.left))
    elseif co.beat<4 and co.elapsed>=t4 then
        co.beat=4
        lurch(m,runState,1.7)
        if m.zone and m.zone.routes then
            for _,s in ipairs({1,-1}) do
                local rt=m.zone.routes[s]
                if rt and rt.bridge and rt.bridge.actor then
                    shearActor(p,m,co,rt.bridge.actor,v(s*240,s*480,-120),v(1800,600,120),"grate")
                end
            end
        end
        W.fxAt(p,"waterSplash",add(hullPos,v(0,0,-2200)),0.64,0.95,"col_beat4_splash")
        W.fxAt(p,"distantImpact",hullPos,0.62,0.88,"col_beat4_impact")
        print(string.format("[Colossus] collapse beat 4: Undercarriage suspension bridges snapped (%.0fs left)\n",co.left))
    elseif co.beat<5 and co.elapsed>=t5 then
        co.beat=5
        lurch(m,runState,2.4)
        Fall.chain(m)
        W.vfx(p,"megaBoom",m:getDeckPoint(v(3200,0,800)),3.2)
        W.vfx(p,"megaBoom",m:getDeckPoint(v(-3200,0,800)),3.2)
        W.fxAt(p,"foghorn2",hullPos,0.44,1.0,"col_beat5_horn")
        W.fxAt(p,"bell",m:toWorld(m.loco.bellHinge),0.56,0.95,"col_beat5_bell")
        W.fxAt(p,"thunder",hullPos,0.62,0.95,"col_beat5_thunder")
        print(string.format("[Colossus] collapse beat 5: Boiler chain detonation — hull capsizing into bay! (%.0fs left)\n",co.left))
    end

    -- Check if player reached Breakwater coast / viaduct / cliffs.
    local exitName=checkEscape(p,m,co,pos,ground)
    if exitName then
        Collapse.finishEscape(p,m,exitName)
        return
    end

    if co.left<=0 then
        Collapse.failEscape(p,m)
    end
end

function Collapse.reset(m)
    local co=m and m.collapse
    if not co then return end
    Collapse.clearDebris(co)
    for _,actor in ipairs(co.sheared or {}) do
        hide(actor,false)
        enableCol(actor,true)
    end
    co.sheared={}
    for _,ex in ipairs(co.exits or {}) do
        hide(ex.beacon,true)
        hide(ex.lamp,true)
    end
    setFurnaceLights(m,nil,1.0)
    co.active=false
    co.escaped=false
    co.failed=false
    co.wreckage=false
    co.wreckProgress=0
    co.wreckSettled=false
    co.wreckSmokeAt=0
    co.wreckSparkAt=0
    co.wreckSurfAt=0
    co.duration=(m.config and m.config.collapseTime) or Collapse.DURATION
    co.elapsed=0
    co.left=co.duration
    co.beat=0
    co.alarmAt=0
    co.boomAt=0
    co.groanAt=0
    co.exitTaken=nil
    m.lastRecord=nil
    L.setCollapse(m.loco,false,0)
    L.setWreckage(m.loco,false,0)
end

function Collapse.clear(m)
    if m and m.collapse then
        Collapse.clearDebris(m.collapse)
        m.collapse=nil
    end
end

return Collapse
