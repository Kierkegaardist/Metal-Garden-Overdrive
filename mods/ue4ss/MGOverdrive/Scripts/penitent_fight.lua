-- The Penitent's fight. It wants to end itself and its own firmware will not let it.
--   pylons   four of them feed the interlock. While one stands the clamps cannot be hurt
--   clamps   three, on the chest. They shrug most of it off, except while the blade
--            grinds and in the seconds after the surge, when they are spent and the arm is away
--   drones   fly in and weld a lost clamp back on. Shoot them down
--   turrets  a line finds you, stops where your course leads, and fires along itself. Change course
--   slag     close in, its own chest hides you from the turrets, so the open core spits at you
--   surge    every attempt ends with the interlock discharging, through the hull and the lake it
--            stands in. Be in the air
--   mercy    with no clamp left nothing stops the blade
-- penitent_arena.lua owns the body and calls in here; every blow goes through Threat.hit.
local W=require("world")
local Threat=require("colossus_threat")
local Records=require("records")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local F={}
F.PYLON_HP,F.TURRET_HP,F.DRONE_HP=240,260,90
F.TURRET={first=7,every=1.5,aim=1.25,lock=.45,range=12500,width=160,damage=13}
F.SLAG={stood=.6,blind=2.6,every=3.6,fly=1.3,radius=430,damage=16,range=9800}
F.DRONE={wait=11,weld=6,speed=1900,back=24,mended=.5}
F.SURGE={damage=28,out=1500,up=750,reach=12500,tell=1.4,spent=7.5}
F.SAW={reach=690,damage=26,rpm=100}
F.GRIND_MULT,F.SHUT_MULT=1.5,.12
F.CYCLE=15            -- seconds between attempts once the pylons are down

local function targets(m,kind)
    local out={}
    for _,t in pairs(m.tracked) do if t.kind==kind then out[#out+1]=t end end
    table.sort(out,function(a,b) return a.id<b.id end)
    return out
end
function F.pylonsLeft(m)
    local n=0
    for _,t in ipairs(m.pylons or {}) do if t.hp>0 then n=n+1 end end
    return n
end

-- Thin and amber while it follows you, thick and white once it has stopped.
local function show(m,which)
    for i,c in ipairs(m.sight) do if W.valid(c.rope) then c.rope:SetActorHiddenInGame(i~=which) end end
end

-- Once, when everything stands.
function F.attach(m)
    m.pylons,m.turrets=targets(m,"pylon"),targets(m,"turret")
    m.cords,m.sight,m.arcLines={},{{},{}},{}
end

-- What glows on a machine goes dark when it dies, and comes back on a restart.
local function glow(t,on)
    pcall(function()
        local c=t.actor.StaticMeshComponent
        if not t.lit then
            t.lit={}
            for i=0,c:GetNumMaterials()-1 do
                local mat=c:GetMaterial(i)
                local name=mat:GetFName():ToString()
                if name:find("Ember") or name:find("Amber") or name:find("Emissive") or name:find("Crimson") then t.lit[#t.lit+1]={i,mat} end
            end
        end
        local dead=c:GetMaterial(0)
        for _,x in ipairs(t.lit) do c:SetMaterial(x[1],on and x[2] or dead) end
    end)
end

-- The fires in the body itself: core, blade, eyes.
function F.body(m,on)
    for _,name in ipairs({"core","saw","foR","head","torso","brow","jaw"}) do
        local j=m.joints[name]
        local t=j and m.tracked[j.actor:GetAddress()]
        if t then glow(t,on) end
    end
end

function F.reset(m)
    m.stage="hunt"                     -- Threat only hurts anybody during one
    m.softUntil=nil
    m.graceUntil,m.finale,m.fellAt,m.record=0,nil,nil,nil
    m.stats={damageTaken=0}
    m.shotNext,m.shot,m.turretTurn=F.TURRET.first,nil,0
    for _,t in ipairs(m.pylons) do glow(t,true) end
    for _,t in ipairs(m.turrets) do glow(t,true) end
    for _,d in ipairs(m.drones) do
        d.job,d.clamp,d.deadAt,d.idleUntil=nil,nil,nil,0
        d.pos,d.sparkAt=nil,nil
        glow(d.t,true)
        d.t.hp=F.DRONE_HP
        d.actor:SetActorHiddenInGame(false)
        d.actor:SetActorEnableCollision(true)
    end
    F.body(m,true)
    F.hideLines(m)
    F.objective(m,"pylon")
end
function F.hideLines(m)
    F.dropSlag(m)
    m.slagNext,m.seenAt=nil,m.time+F.TURRET.first
    for _,c in pairs(m.cords or {}) do if W.valid(c.rope) then c.rope:SetActorHiddenInGame(true) end end
    if m.sight then show(m) end
    for _,c in ipairs(m.arcLines or {}) do if W.valid(c.rope) then c.rope:SetActorHiddenInGame(true) end end
    m.arcsOn,m.surgedAt,m.farAt,m.farOff,m.struck=nil,nil,nil,nil,nil
    m.hullHeat,m.burning,m.heatAt,m.hungAt,m.stoodAt=0,nil,nil,nil,nil
end
function F.clear(m)
    F.dropSlag(m)
    for _,c in pairs(m.cords or {}) do W.destroy(c.rope) end
    for _,c in ipairs(m.sight or {}) do W.destroy(c.rope) end
    for _,c in ipairs(m.arcLines or {}) do W.destroy(c.rope) end
    m.arcLines={}
    m.cords,m.sight={},{{},{}}
end
function F.objective(m,name)
    m.triggers:beginObjective({id=name,tier1Slot="nudge_penitent_"..name.."_t1",tier2Slot="nudge_penitent_"..name.."_t2",allowEmpty=true})
end

-- The hint that fits right now: a drone at work first, then pylons, then clamps.
function F.goal(m)
    if m.finale or m.fellAt then m.triggers:completeObjective() return end
    for _,d in ipairs(m.drones) do if d.clamp then return F.objective(m,"drone") end end
    F.objective(m,F.pylonsLeft(m)>0 and "pylon" or "clamp")
end

function F.soft(m) return m.grinding or m.time<(m.softUntil or 0) end
-- Can this be hurt right now, and how much of a blow gets through?
function F.multiplier(m,t)
    if m.fellAt or m.finale then return 0 end
    if t.kind=="clamp" then
        if F.pylonsLeft(m)>0 then return 0 end
        return F.soft(m) and F.GRIND_MULT or F.SHUT_MULT
    end
    return 1
end

-- Something other than a clamp ran out of health.
function F.down(m,p,t,at)
    W.vfx(p,"mechBoom",at,t.kind=="drone" and .7 or 1.5)
    W.vfx(p,"sparks",at,2)
    W.fxAt(p,"explosion",at,t.kind=="drone" and 1.5 or .9,.9,"pen_down",.05)
    if t.kind=="drone" then
        local d=t.drone
        d.deadAt,d.job,d.clamp=m.time,nil,nil
        d.actor:SetActorHiddenInGame(true)
        d.actor:SetActorEnableCollision(false)
        m.triggers:completeObjective("drone")
        F.goal(m)
        Threat.heal(p,m,12)
    elseif t.kind=="turret" then
        glow(t,false)
        W.vfx(p,"smoke",at,1.4)
        if m.shot and m.shot.t==t then m.shot=nil show(m) end
        Threat.heal(p,m,15)
    elseif t.kind=="pylon" then
        glow(t,false)
        local c=m.cords[t.id]
        if c and W.valid(c.rope) then c.rope:SetActorHiddenInGame(true) end
        Threat.heal(p,m,12)
        W.fxAt(p,"blast",at,.7,.9,"pen_power")
        if F.pylonsLeft(m)==0 then
            m.triggers:completeObjective("pylon")
            F.goal(m)
            m.radio:transmit("penitent_phase_shift",{allowEmpty=true},p)
            m.radio:transmit("op_next_objective",nil,p)
            m.hurtUntil=m.time+3
            m.nextAttempt=math.min(m.nextAttempt,m.time+5)
        end
    end
end

-- A clamp has just come off.
function F.sheared(m,p,t)
    t.lostAt=m.time
    Threat.heal(p,m,25)
    if m.soul:clampsRemaining()==0 then
        m.finale,m.nextAttempt=m.time,m.time+4
        m.shot=nil
        F.hideLines(m)
        for _,d in ipairs(m.drones) do d.job,d.clamp=nil,nil end
        F.goal(m)
        m.radio.queue={}                -- whatever was waiting was about a fight that is over
        m.radio:transmit("firmware_override_err",nil,p)
    end
end

-- Is the player holding on to the body, or standing on it?
F.FEET={v(0,0,0),v(55,0,0),v(-55,0,0),v(0,55,0),v(0,-55,0)}
function F.onHull(m,p,pos,ground)
    if m.hookedPart and not m.hookedPart.fixed then return true end
    if not ground then return false end
    -- At the lip of a ledge there is nothing right under you, so look round your feet too.
    for _,o in ipairs(F.FEET) do
        local from=add(pos,o)
        local _,_,a=W.hit(p,from,add(from,v(0,0,-260)))
        local t=W.valid(a) and m.tracked[a:GetAddress()]
        if t then return not t.fixed end
    end
    return false
end
-- Standing in the lake it stands in.
function F.inWater(m,pos,ground)
    return ground and m.waterZ and pos.Z<m.waterZ+130 and len(v(pos.X-m.origin.X,pos.Y-m.origin.Y,0))<F.SURGE.reach or false
end
-- The last moments of the grind: you can hear it charge, and the water around it spits.
function F.charge(m,p)
    if not m.charging then
        m.charging=true
        W.fxAt(p,"charge",m:on("torso",v(900,0,0)),1.3,1,"pen_charge",.5,"tell")
    end
    if m.time>=(m.spitAt or 0) then
        m.spitAt=m.time+.12
        local a=math.random()*2*math.pi
        local r=1200+math.random()*4200
        W.vfx(p,"sparks",v(m.origin.X+r*math.cos(a),m.origin.Y+r*math.sin(a),(m.waterZ or m.origin.Z)+60),1.8)
        F.arcs(m,p,.35)
    end
end
function F.surge(m,p,pos,ground)
    local s=F.SURGE
    m.softUntil,m.surgedAt=m.time+s.spent,m.time
    F.arcs(m,p,1)
    local chest=m:on("torso",v(900,0,0))
    W.fxAt(p,"blast",chest,.55,1,"pen_surge")
    -- Few and small: from the line you are right inside these, and they fill the screen.
    for _,part in ipairs({"head","upL","upR"}) do W.vfx(p,"sparks",m:on(part,v(500,0,300)),1.8) end
    if m.waterZ then
        for i=1,7 do
            local a,r=i/7*2*math.pi,i%2==0 and 2300 or 4700
            W.vfx(p,"sparks",v(m.origin.X+r*math.cos(a),m.origin.Y+r*math.sin(a),m.waterZ+50),2.6)
        end
    end
    if not F.inWater(m,pos,ground) and not F.onHull(m,p,pos,ground) then return false end
    local out=add(pos,m:on("torso",v(0,0,0)),-1)
    out.Z=0
    out=unit(out)
    return Threat.hit(p,m,pos,{kind="surge",damage=s.damage,source=chest,impulse=v(out.X*s.out,out.Y*s.out,s.up)})
end

-- How far a point is from a line that starts at a and passes through b.
function F.offLine(a,b,q)
    local d=unit(add(b,a,-1))
    local r=add(q,a,-1)
    local along=math.max(0,r.X*d.X+r.Y*d.Y+r.Z*d.Z)
    return len(add(r,d,-along)),along
end

local function muzzle(m,t) return m:on(t.joint,v(318,0,290)) end
-- The guns swing round to whoever they are looking at, slower than you can run past them.
local function swivel(m,pos,dt)
    local hull=m.joints.torso.actor:K2_GetActorRotation().Yaw
    for _,t in ipairs(m.turrets) do
        if t.hp>0 then
            local a=t.actor
            local to=add(m.shot and m.shot.t==t and m.shot.fixed and m.shot.aim or pos,W.copy(a:K2_GetActorLocation()),-1)
            local want=math.deg(math.atan(to.Y,to.X))-hull
            local off=(want-(t.yaw or 0)+180)%360-180
            t.yaw=((t.yaw or 0)+math.max(-150*dt,math.min(150*dt,off))+180)%360-180
            W.pose(a,nil,{Pitch=0,Yaw=t.yaw,Roll=0})
        end
    end
end
-- Current running out over the water from its feet, for as long as it can be seen.
local ARCS,BITS=7,4
function F.arcs(m,p,power)
    if not m.waterZ then return end
    local n=0
    for i=1,ARCS do
        local a=(i+math.random())/ARCS*2*math.pi
        local r=700+math.random()*(1500+3200*power)
        -- Some of it always comes up near whoever is in the lake, on the side they are looking.
        local o,by=m.origin,m.lastPos
        if i<=3 and by and F.inWater(m,by,true) then
            o,r=by,450+math.random()*700
            a=math.atan(m.origin.Y-by.Y,m.origin.X-by.X)+(math.random()-.5)*1.9
        end
        local function at() return v(o.X+r*math.cos(a),o.Y+r*math.sin(a),m.waterZ+80+math.random()*(30+60*power)) end
        local from=at()
        for _=1,BITS do
            n=n+1
            r,a=r+160+math.random()*(260+420*power),a+(math.random()-.5)*math.min(1.2,900/r)
            local to=at()
            m.arcLines[n]=m.arcLines[n] or {}
            W.line(p,m.arcLines[n],from,to,4+7*power,"white")
            m.arcLines[n].rope:SetActorHiddenInGame(false)
            from=to
        end
    end
    m.arcsOn=m.time+(power==1 and .55 or .1)
    m.arcAt=m.time+.07
end
local function hideArcs(m)
    for _,c in ipairs(m.arcLines or {}) do if W.valid(c.rope) then c.rope:SetActorHiddenInGame(true) end end
    m.arcsOn=nil
end
local function draw(m,p,b,hot)
    local i=hot and 2 or 1
    W.line(p,m.sight[i],m.shot.from,b,hot and 7 or 3,hot and "white" or "amber")
    show(m,i)
end
local function turrets(m,p,pos)
    local T=F.TURRET
    local s=m.shot
    if not s then
        -- One thing to dodge at a time.
        if m.gob or m.charging or m.time<m.shotNext then return end
        m.shotNext=m.time+.5
        for i=1,#m.turrets do
            local t=m.turrets[(m.turretTurn+i-1)%#m.turrets+1]
            if t.hp>0 then
                local from=muzzle(m,t)
                if len(add(pos,from,-1))<T.range then
                    local _,_,on=W.hit(p,from,pos,nil,{p,t.actor})
                    if not on then
                        m.seenAt=m.time
                        m.turretTurn=m.turretTurn+i
                        m.shot={t=t,at=m.time}
                        W.fxAt(p,"mechTrack",from,1.2,.8,"pen_aim",.1,"tell")
                        return
                    end
                end
            end
        end
        return
    end
    s.from=muzzle(m,s.t)
    local age=m.time-s.at
    if age<T.aim-T.lock then
        s.aim=W.copy(pos)
        draw(m,p,s.aim,false)
    elseif age<T.aim then
        -- It has stopped following. This is the moment to be elsewhere.
        if not s.fixed then
            local vel=p.CharacterMovement.Velocity
            s.aim=vel and add(pos,vel,T.lock) or W.copy(pos)
            s.fixed=true
            W.fxAt(p,"spark",s.from,1.5,.9,"pen_lock",.1,"tell")
        end
        draw(m,p,add(s.from,unit(add(s.aim,s.from,-1)),T.range),true)
    else
        local dir=unit(add(s.aim,s.from,-1))
        local stop,_,on=W.hit(p,s.from,add(s.from,dir,T.range),nil,{p,s.t.actor})
        local off,along=F.offLine(s.from,s.aim,pos)
        W.vfx(p,"sparks",s.from,1.6)
        W.fxAt(p,"missileFire",s.from,1.3,.9,"pen_fire")
        if stop then W.vfx(p,"mechDmg",stop,1) end
        if off<T.width and (not stop or along<len(add(stop,s.from,-1))+150) then
            Threat.hit(p,m,pos,{kind="turret",damage=T.damage,source=s.from,cut=false})
        end
        show(m)
        m.shot,m.shotNext=nil,m.time+T.every
    end
end

-- Close in, under the guns. A gobbet leaves the core for where your course leads, and a cross
-- of light lies on the place until it lands.
local function dropSlag(m)
    local g=m.gob
    if g then
        W.destroy(g.ball)
        for _,c in ipairs(g.mark) do W.destroy(c.rope) end
    end
    m.gob=nil
end
F.dropSlag=dropSlag
function F.slag(m,p,pos,ground)
    local S=F.SLAG
    local g=m.gob
    if ground then m.stoodAt=m.time end
    if g then
        local u=(m.time-g.at)/S.fly
        if u<1 then
            local d=add(g.to,g.from,-1)
            W.place(g.ball,v(g.from.X+d.X*u,g.from.Y+d.Y*u,g.from.Z+d.Z*u+420*4*u*(1-u)),{Pitch=u*500,Yaw=u*310,Roll=0})
            return
        end
        W.vfx(p,"mechBoom",g.to,.8)
        W.vfx(p,"steam",g.to,1.6)
        W.fxAt(p,"missileHit",g.to,.9,.9,"pen_slag_hit")
        if len(add(pos,g.to,-1))<S.radius then Threat.hit(p,m,pos,{kind="slag",damage=S.damage,source=g.to,cut=false}) end
        dropSlag(m)
        m.slagNext=m.time+S.every
        return
    end
    -- It is for people standing about in the lake. In the air or on a line you have earned your way out.
    if m.time-(m.stoodAt or -9)>S.stood or m.hookedPart then return end
    -- Only for someone the turrets have lost, and not while the lake is about to go off.
    if m.shot or m.charging or m.time-(m.seenAt or 0)<S.blind or m.time<(m.slagNext or 0) then return end
    if len(v(pos.X-m.origin.X,pos.Y-m.origin.Y,0))>S.range or F.onHull(m,p,pos,ground) then return end
    local vel=p.CharacterMovement.Velocity
    local to=add(pos,v(vel.X,vel.Y,0),S.fly*.8)
    local floor=W.hit(p,add(to,v(0,0,200)),add(to,v(0,0,-1500)))
    if not floor then return end
    g={at=m.time,from=m:on("torso",v(1100,0,-80)),to=floor,mark={{},{},{}}}
    m.gob=g
    g.ball=W.box(p,g.from,v(150,150,150),"amber",false)
    local r=S.radius*.75
    W.line(p,g.mark[1],add(floor,v(-r,-r,14)),add(floor,v(r,r,14)),9,"amber")
    W.line(p,g.mark[2],add(floor,v(-r,r,14)),add(floor,v(r,-r,14)),9,"amber")
    -- It comes down too steeply to be seen coming, so a line shows the way it will take.
    W.line(p,g.mark[3],g.from,add(floor,v(0,0,20)),4,"amber")
    W.vfx(p,"sparks",g.from,2)
    W.fxAt(p,"hiss",g.from,.7,1,"pen_slag",.1,"tell")
end

local function cords(m,p)
    if m.time<(m.cordAt or 0) then return end
    m.cordAt=m.time+.1
    for i,t in ipairs(m.pylons) do
        if t.hp>0 then
            m.cords[t.id]=m.cords[t.id] or {}
            local c=m.cords[t.id]
            local top=W.copy(t.actor:K2_GetActorLocation())
            W.line(p,c,v(top.X,top.Y,top.Z+F.PYLON_TOP),m:on("torso",v(1050,(i%2==0 and 1 or -1)*420,-150)),9,"amber")
            c.rope:SetActorHiddenInGame(false)
        end
    end
end
F.PYLON_TOP=1950

-- Returns where drone d wants to be when it has work to do.
function F.drone(m,p,d,dt)
    local D=F.DRONE
    if d.deadAt then
        if m.time-d.deadAt<D.back or m.finale then return end
        d.deadAt=nil
        d.t.hp=F.DRONE_HP
        d.t.revision=(d.t.revision or 0)+1
        d.actor:SetActorHiddenInGame(false)
        d.actor:SetActorEnableCollision(true)
        if not m.finale then m.radio:transmit("firmware_drone_deploy",nil,p) end
    end
    if m.finale or m.fellAt then return end
    if not d.clamp then
        for _,t in pairs(m.tracked) do
            if t.kind=="clamp" and t.hp<=0 and m.time-(t.lostAt or 0)>D.wait then
                local taken
                for _,o in ipairs(m.drones) do taken=taken or o.clamp==t end
                if not taken then
                    d.clamp,d.job=t,0
                    F.goal(m)
                    m.radio:transmit("penitent_do_not_repair",{allowEmpty=true},p)
                    W.fxAt(p,"alarm",d.pos or m.origin,1.4,.5,"pen_drone",2,"tell")
                    break
                end
            end
        end
        if not d.clamp then return end
    end
    local at=W.copy(d.clamp.actor:K2_GetActorLocation())
    local goal=add(at,unit(add(m:on("torso",v(2400,0,300)),at,-1)),420)
    if d.pos and len(add(d.pos,goal,-1))<260 then
        d.job=d.job+dt
        if m.time>=(d.sparkAt or 0) then
            d.sparkAt=m.time+.3
            W.vfx(p,"sparks",at,1.3)
            W.fxAt(p,"spark",at,1,.8,"pen_weld",.2)
        end
        if d.job>=D.weld then
            local t=d.clamp
            t.hp,t.revision=t.maxHp*D.mended,(t.revision or 0)+1
            t.actor:SetActorHiddenInGame(false)
            t.actor:SetActorEnableCollision(true)
            m.soul.clampsAlive[t.id]=true
            m.soul.integrity=math.min(1,m.soul.integrity+.24)
            W.fxAt(p,"heavyDoor",at,1.2,1,"pen_welded")
            d.clamp,d.job=nil,nil
            m.triggers:completeObjective("drone")
            F.goal(m)
            return
        end
    end
    return goal
end

-- Hang about in one place on him and his skin burns you off, as the ship's does. Going somewhere
-- else cools it. Speed would not do: a line bobs at 10 m/s with nobody trying.
F.HEAT={room=1000,burn=4.5,warn=1.4,cool=3,damage=14,shove=1000}
-- In the open chest, right by the core. The shoulders above it are a place to rest.
function F.inChest(m,p,pos,ground)
    local mid=m:on("torso",v(0,0,0))
    return ground and pos.Z<mid.Z+700 and len(add(pos,mid,-1))<2000 and F.onHull(m,p,pos,ground)
end
function F.heat(m,p,pos,dt,ground)
    local H=F.HEAT
    local h=m.hullHeat or 0
    local hung=m.hookedPart and not m.hookedPart.fixed or F.inChest(m,p,pos,ground)
    if not hung then
        m.hullHeat,m.burning=math.max(0,h-H.cool*dt),nil
        return
    end
    -- Kept against the body, which breathes.
    local here=add(pos,m:on("torso",v(0,0,0)),-1)
    if not m.hungAt or len(add(here,m.hungAt,-1))>H.room then
        m.hungAt,m.hullHeat,m.burning=here,0,nil
        return
    end
    h=h+dt
    m.hullHeat=h
    local at=m.hookedPart and m.hookedAt or add(pos,v(0,0,-80))
    if h>=H.burn-H.warn then
        if not m.burning then m.burning=true W.fxAt(p,"hiss",at,1.2,.9,"pen_heat",.3,"tell") end
        if m.time>=(m.heatAt or 0) then
            m.heatAt=m.time+.15
            W.vfx(p,"sparks",at,1.6)
            W.vfx(p,"steam",at,.9)
        end
    end
    if h<H.burn then return end
    local out=add(pos,m:on("torso",v(0,0,0)),-1)
    out.Z=0
    out=unit(out)
    if Threat.hit(p,m,pos,{kind="heat",damage=H.damage,source=at,impulse=v(out.X*H.shove,out.Y*H.shove,350)}) then
        W.vfx(p,"sparks",at,2.6)
        W.fxAt(p,"metalScreech",at,1.5,.55,"pen_burn",.1)
        m.hullHeat,m.burning=0,nil
    end
end

function F.tick(m,p,pos,dt,ground,cut)
    m.lastPos=pos
    if m.arcsOn then
        if m.time>=m.arcsOn then hideArcs(m)
        elseif m.surgedAt and m.time-m.surgedAt<.5 and m.time>=m.arcAt then
            local keep=m.arcsOn
            F.arcs(m,p,1)
            m.arcsOn=keep
        end
    end
    if m.fellAt then return end
    if m.time>=(m.farAt or 0) then m.farAt,m.farOff=m.time+.25,F.tooFar(m,pos) end
    if not m.finale then
        swivel(m,pos,dt)
        turrets(m,p,pos)
        if m.shot then m.seenAt=m.time end
        F.slag(m,p,pos,ground)
        if F.pylonsLeft(m)>0 then cords(m,p) end
        F.heat(m,p,pos,dt,ground)
    else m.hullHeat,m.burning=0,nil end
    if m.soul.sawRpm>F.SAW.rpm then
        local hub=W.copy(m.joints.saw.actor:K2_GetActorLocation())
        local off=add(pos,hub,-1)
        if len(off)<F.SAW.reach then
            local out=unit(off)
            Threat.hit(p,m,pos,{kind="saw",damage=F.SAW.damage,source=hub,impulse=v(out.X*1600,out.Y*1600,800)})
        end
    end
end

-- It is done.
function F.finish(m,p)
    local chest=m:on("torso",v(1100,0,-80))
    m.fellAt,m.stage=m.time,"rest"
    m.attempt,m.grinding=nil,nil
    W.vfx(p,"megaBoom",chest,1.3)
    W.vfx(p,"mechBoom",chest,2.6)
    W.fxAt(p,"mechDeath",chest,.6,1,"pen_end")
    W.fxAt(p,"foghorn",chest,.42,1,"pen_end_horn")
    m.soul:kill(p)
    m.radio:transmit("op_boss_defeated",nil,p)
    F.body(m,false)
    for _,t in ipairs(m.turrets) do glow(t,false) end
    for _,d in ipairs(m.drones) do glow(d.t,false) end
    m.triggers:completeObjective()
    m.record=Records.record("The Penitent",m.time,{stats={damageTaken=m.stats.damageTaken}})
    print(string.format("[Penitent] AT REST time=%.1fs medal=%s damage=%d\n",m.time,m.record.medal,math.floor(m.stats.damageTaken)))
end

local function clock(t) t=math.floor(t) return string.format("%d:%02d",math.floor(t/60),t%60) end
-- Is everything worth shooting further off than a bullet goes?
F.GUN=9500
function F.tooFar(m,pos)
    if m.finale or m.fellAt then return false end
    local pylons=F.pylonsLeft(m)>0
    for _,t in pairs(m.tracked) do
        if t.hp and t.hp>0 and (pylons and t.kind=="pylon" or not pylons and t.kind=="clamp") then
            local at=W.copy(t.actor:K2_GetActorLocation())
            if t.kind=="pylon" then at.Z=at.Z+1000 end
            if len(add(at,pos,-1))<F.GUN then return false end
        end
    end
    return true
end
-- One line: what to do now.
function F.line(m)
    if m.fellAt then
        local r=m.record
        return string.format("UNIT 84744 AT REST   %s%s   F8 AGAIN",clock(m.fellAt),r and string.format(" [%s]   BEST %s",r.medal,clock(r.bestTime or m.fellAt)) or "")
    end
    if m.finale then return "LET IT FINISH   "..clock(m.time) end
    if m.charging then return "GET IN THE AIR" end
    if m.burning then return "HOT   KEEP MOVING" end
    for _,d in ipairs(m.drones) do if d.clamp then return "SHOOT THE REPAIR DRONE" end end
    if m.farOff then return "TOO FAR TO SHOOT   GET CLOSER" end
    local n=F.pylonsLeft(m)
    -- What is left of the one you are shooting stands in for the clock while you shoot it.
    local s,tail=m.struck,clock(m.time)
    if s and m.time-s.at<2 and s.t.hp>0 and (s.t.kind=="pylon" or s.t.kind=="clamp") then tail=math.ceil(100*s.t.hp/s.t.maxHp).."%" end
    if n>0 then return string.format("BREAK THE PYLONS  %d   %s",n,tail) end
    return string.format(F.soft(m) and "SHOOT THE CLAMPS  %d   %s" or "WAIT FOR THE SAW  %d   %s",m.soul:clampsRemaining(),tail)
end
return F
