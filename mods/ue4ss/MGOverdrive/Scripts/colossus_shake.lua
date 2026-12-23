-- The Scrape: the Shake. Once two systems are gone the ship stops pretending
-- you are not there. It leans, waits, and whips itself back the other way.
--   lean    the deck tips to one side. Everything loose pours off that edge
--   whip    it snaps across. Boots on the deck leave it, down the new slope
-- The Keel Bell wants you off the plate. The Shake wants you off the ship, so
-- the answer is the opposite one: hook something and hold on until it settles.
-- That was made for boots on the deck and sleeps now (m.hunt.all wakes it).
-- Act 3: the THRASH (hq/plans/act3.md). Blind, the ship throws itself about, and it is made for fliers:
--   lean    slowly over, away from you, with creaks and the horn. The warning
--   whip    back the other way. The side that comes at you hits you, where steel really arrives
--           and nowhere else. On a taut line you ride along, and near the end of it the ship slings you up
--   ease    it comes to rest level, long before the lamp strikes again
-- One move to learn: it leans away from you, so throw your hook and hold on.
local W=require("world")
local L=require("colossus_loco")
local Fx=require("colossus_fx")
local Life=require("colossus_life")
local Threat=require("colossus_threat")
local Hunt=require("colossus_hunt")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Shake={}
Shake.LEAN=2.3        -- lean and hold: the warning
Shake.WHIP=0.7
Shake.THROW=2.5       -- the instant boots leave the deck
Shake.TIME=6.2
Shake.TIP=8.5         -- degrees
Shake.SNAP=10
Shake.ABOARD=5        -- seconds on the open deck before it bothers
Shake.REST=27

local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function ease(x) x=clamp(x,0,1) return x*x*(3-2*x) end

-- The thrash.
local T={
    FROM=2.4,          -- seconds of blindness before it first leans, so the first whip is at 4.0
    GAP=1.2,           -- level this long before it may lean again, when it is angry
    LEAN=1.6,          -- over in the first 1.2, then it hangs there
    WHIP=0.9,
    EASE=2.4,
    TIP=7.5,           -- degrees over, and back past level
    SNAP=9,
    STILL=1,           -- level and steady at least this long before it can see again
    SLING=0.85,        -- of the whip gone when it throws whoever holds on
    HELD=0.25,         -- seconds on a taut line that count as holding on
    UP=3000,           -- cm/s it slings you: up, and the way the whip goes
    OUT=1200,
    ALONG=1100,        -- of your own speed along the ship, this much is kept
    MOST=4200,
    DAMAGE=30,
    LIVE=500,          -- steel slower than this toward you is only a wall
    PUSH=250,          -- but even then it takes you along rather than bury you
    SLOW=800,          -- hanging on a loose line, slower than this, is not holding on
    BODY=70,
    LOOK=0.045,        -- between two rays, and only close to the ship
    WILD=6600,         -- the engine pushes a body out of moving steel and calls that its speed. Never faster than this
    CARRY=3200,        -- a line cannot take you along faster than this, so the ship does
}
T.ALL=T.LEAN+T.WHIP+T.EASE
Shake.T=T
local DECK=2800        -- from the axis it rolls about to the origin of the hull
local STEADY=3

-- From x at speed s to rest, without passing level twice.
local function settle(x,s,t) return (x+(s+STEADY*x)*t)*math.exp(-STEADY*t)*(1-ease((t-T.EASE+.8)/.8)) end
-- Roll of the hull toward the side it leans to, by age alone.
function Shake.sway(t)
    if t<=0 or t>=T.ALL then return 0 end
    if t<T.LEAN then return T.TIP*ease(t/1.2)+.3*clamp((t-1.2)/.3,0,1)*clamp((T.LEAN-t)/.1,0,1)*math.sin(t*38) end
    local u=(t-T.LEAN)/T.WHIP
    if u<1 then return T.TIP-(T.TIP+T.SNAP)*ease(u) end
    return settle(-T.SNAP,0,t-T.LEAN-T.WHIP)
end
-- How a point of the hull moves, cm/s in hull space, when the roll changes by rate degrees a second.
function Shake.drift(q,rate)
    local w=math.rad(rate)
    return v(0,w*(q.Z+DECK),-w*q.Y)
end

-- Roll of the hull, positive toward `side`, as a function of age alone.
function Shake.pose(t)
    if t<=0 or t>=Shake.TIME then return 0 end
    if t<Shake.LEAN then
        local hold=clamp((t-1.7)/.6,0,1)
        return Shake.TIP*ease(t/1.7)+.45*hold*math.sin(t*38)
    end
    local u=(t-Shake.LEAN)/Shake.WHIP
    if u<1 then return Shake.TIP-(Shake.TIP+Shake.SNAP)*u*u*(3-2*u) end
    local s=t-Shake.LEAN-Shake.WHIP
    return -Shake.SNAP*math.exp(-s*1.35)*math.cos(s*3.4)*(1-ease((s-2.2)/1.1))
end

function Shake.build(m)
    local sh={phase="idle",age=0,aboard=0,next=0,side=1,sheets={},count=0}
    m.shake=sh
    for i,s in ipairs({1,-1}) do
        -- Bilge, rain and rust going over the low edge of the quay.
        sh.sheets[s]=Fx.make(m,"Fall",{off=v(0,s*3480,-90),hidden=true,
            set={Loop=1,Box=1,Extent={6300,60,20},Life=2.4,Gravity=980,Out=0,Up=0,Size=95,Grow=1.8,Stretch=.0021,Opacity=.6,Drop=13000}})
    end
    return sh
end

function Shake.reset(m)
    local sh=m.shake
    if not sh then return end
    sh.phase,sh.age,sh.aboard,sh.next,sh.count="idle",0,0,0,0
    sh.anchor,sh.tell,sh.old=nil,nil,nil
    sh.blind,sh.whips,sh.level,sh.lands,sh.taut,sh.struck,sh.slung,sh.sling,sh.from,sh.spin,sh.rayIn=0,0,0,nil,0,nil,nil,nil,nil,nil,0
    m.loco.shakeRoll=0
    for _,h in pairs(sh.sheets) do h:show(false) h.wet=0 end
end
function Shake.clear(m) m.shake=nil end
function Shake.active(m)
    local s=m.shake
    return s~=nil and (s.phase=="shake" and s.age<Shake.LEAN+Shake.WHIP+.9 or Shake.thrashing(m))
end
-- From the first creak until the whip has spent itself.
function Shake.thrashing(m)
    local s=m.shake
    return s~=nil and (s.phase=="lean" or s.phase=="whip")
end

-- Losing power lets go of the hull gently; it never freezes half over.
function Shake.cancel(m)
    local sh=m.shake
    if sh and (sh.phase=="lean" or sh.phase=="whip") then Shake.stop(m) return end
    if sh and sh.phase=="shake" and sh.age<Shake.LEAN then
        sh.phase,sh.old="ease",true
        if sh.tell then sh.tell.over=true end
    end
end

-- Called off, at any moment: from the pose and the speed it has, back to level.
function Shake.stop(m)
    local sh=m.shake
    if not sh or sh.phase~="lean" and sh.phase~="whip" then return end
    sh.from=m.loco.shakeRoll or 0
    sh.spin=(Shake.sway(sh.age+.01)-Shake.sway(sh.age-.01))*50*sh.side
    sh.phase,sh.age,sh.lands="ease",0,nil
    if sh.tell and not sh.tell.landed then sh.tell.over=true end
end

local function hullPart(m,a)
    local info=W.valid(a) and a.GetAddress and m.tracked and m.tracked[a:GetAddress()]
    return info and (info.isHullChild or info.role=="hull") or false
end
-- Is this player holding on to the hull itself? A leg is not thrown about.
local function riding(m,runState)
    if not m.hooked then return false,false end
    local part=m.hookedPart
    if part and not (part.isHullChild or part.role=="hull") then return false,false end
    local g=runState and runState.grip
    return true,not g or g.taut~=false
end

-- Steel coming at you. One short ray down the way it comes, seen from you, so nothing is
-- jumped over however fast it is, and nothing that only passes by counts. sec: until the next look.
local function meet(m,p,pos,q,rate,sec)
    if math.abs(q.X)>10600 or math.abs(q.Y)>7600 or q.Z<-4900 or q.Z>15500 then return end
    local hp,hr=m:getHullFrame()
    local d=Shake.drift(q,rate)
    local _,right,up=L.rotBasis(hr)
    local go=add(v(right.X*d.Y,right.Y*d.Y,right.Z*d.Y),up,d.Z)
    if len(go)<T.PUSH then return end
    local w=add(go,p.CharacterMovement and p.CharacterMovement.Velocity or Threat.velocity(m),-1)
    local n=len(w)
    if n<50 then return end
    local pt,face,actor=W.hit(p,pos,add(pos,w,-(sec+T.BODY/n)))
    if not pt or not hullPart(m,actor) then return end
    face=face and len(face)>.5 and unit(face) or unit(go)
    local speed=go.X*face.X+go.Y*face.Y+go.Z*face.Z     -- of the steel itself, straight at you
    local gap=add(pos,pt,-1)
    return speed,face,gap.X*face.X+gap.Y*face.Y+gap.Z*face.Z,pt
end

local function strike(m,p,pos,q,rate,dt,runState)
    local sh=m.shake
    sh.rayIn=(sh.rayIn or 0)-dt
    if sh.rayIn>0 then return end
    sh.rayIn=T.LOOK
    local sec=T.LOOK+2*dt
    local speed,face,gap,pt=meet(m,p,pos,q,rate,sec)
    if not speed or speed<T.PUSH then return end
    local on,taut=riding(m,runState)
    local safe=on and (taut or Threat.speed(m)>=T.SLOW)
    local cm=p.CharacterMovement
    -- Off its skin and a little faster than it comes, so it cannot catch up again.
    local shove=add(v(0,0,face.Z>-.3 and 450 or 0),face,math.min(6500,math.max(speed<T.LIVE and 600 or 1700,speed*1.15+500)))
    if not safe and sh.phase=="whip" and speed>=T.LIVE and not sh.struck then
        sh.struck=true
        if Threat.hit(p,m,pos,{kind="shake",damage=T.DAMAGE,source=pt,impulse=shove}) then
            if sh.tell then sh.tell.hit=true end
            if m.stats then m.stats.shakenOff=(m.stats.shakenOff or 0)+1 end
            W.vfx(p,"dustWide",pos,3)
            W.fxAt(p,"impactLarge",pos,.6,1,"thrash_hit",0)
            if runState then runState.dip=math.max(runState.dip or 0,5) end
            return
        end
    end
    if cm then
        local now=cm.Velocity or v(0,0,0)
        local out=now.X*face.X+now.Y*face.Y+now.Z*face.Z
        local want=speed*1.15+200
        if out<want then
            cm:SetMovementMode(3,0)
            cm.Velocity=add(now,face,want-out)
        end
    end
    if on and speed>T.CARRY and p.K2_SetActorLocation then
        -- High on the Crown it outruns any line. The body goes with the steel.
        local short=speed*sec+T.BODY-gap
        if short>0 then p:K2_SetActorLocation(add(pos,face,short),false,{},true) end
    end
end

-- It stops, you do not. Up, and the way the whip went, or whichever way there is room.
local function sling(m,p,pos,q,rate,runState)
    local sh=m.shake
    local way=-sh.side                      -- toward +Y or -Y of the ship
    local mine=q.Y>=0 and 1 or -1
    local _,hr=m:getHullFrame()
    local fwd,right=L.rotBasis({Pitch=0,Yaw=hr.Yaw,Roll=0})
    -- High up the steel is still faster than that, and must not run into who it has just thrown.
    local go=math.min(3000,math.max(T.OUT,way*Shake.drift(q,rate).Y*1.1+200))
    -- At most three rays, once in a whip.
    local out,up
    for _,o in ipairs({{way*go,T.UP},{mine*350,T.UP},{mine*2500,1500}}) do
        out,up=o[1],o[2]
        if not W.hit(p,pos,add(add(pos,right,out*.85),v(0,0,up*.85))) then break end
    end
    local cm=p.CharacterMovement
    local now=cm and cm.Velocity or Threat.velocity(m)
    local along=clamp(now.X*fwd.X+now.Y*fwd.Y,-T.ALONG,T.ALONG)
    local vel=add(add(v(0,0,up),fwd,along),right,out)
    local n=len(vel)
    if n>T.MOST then vel=v(vel.X*T.MOST/n,vel.Y*T.MOST/n,vel.Z*T.MOST/n) end
    -- The line lets go like any release, so the next one can be thrown at once.
    local g=runState and runState.grip
    if g and g.latched and not g.release then require("grapple").release(p,runState) end
    if cm then cm:SetMovementMode(3,0) cm.Velocity=vel end
    sh.slung,sh.sling,sh.rayIn=true,vel,0
    if m.stats then m.stats.shakeHeld=(m.stats.shakeHeld or 0)+1 end
    W.fxAt(p,"skim",pos,.7,1,"thrash_sling",0)
    W.fxAt(p,"air",pos,.7,1,"thrash_sling_air",0)
    if runState then runState.dip=math.max(runState.dip or 0,2.5) end
end

-- grapple.lua lets go of an anchor that jumps, unless the roll says the ship is shaking. Going
-- through level at full speed it still is, so the roll never reads as level there.
local function tilt(m,roll,dt)
    local was=m.loco.shakeRoll or 0
    if math.abs(roll)<.06 and math.abs(roll-was)>5*dt then roll=roll<was and -.06 or .06 end
    m.loco.shakeRoll=roll
end

local function thrash(m,p,pos,dt,runState)
    local sh,h=m.shake,m.hunt
    local Lantern=require("colossus_lantern")
    local left=Lantern.blind and Lantern.blind(m) or nil
    local tools=p and p.BP_PlayerTools
    local fight=h and h.act==3 and m.stage=="hunt" and not m.impervious and not m.wake and Hunt.has(m,"shake")
        and m.loco.kneelTarget==0 and (m.loco.kneel or 0)==0 and not m.loco.fall
    sh.sling=nil
    if left and left>0 then sh.blind=(sh.blind or 0)+dt
    else sh.blind,sh.whips,sh.level=0,0,0 end
    local alive=pos and (not tools or (tools["Current Player Health"] or 0)>0)
    if sh.phase=="lean" and not (fight and left and alive) or sh.phase=="whip" and not fight then Shake.stop(m) end
    if sh.phase=="idle" then
        sh.level=(sh.level or 0)+dt
        if not fight or sh.blind<=0 or not alive or sh.whips>=(h.angry and 2 or 1) or left<T.ALL+T.STILL then return end
        -- It braces first: all four feet on the bottom, and none leaves it until this is over.
        if sh.whips==0 or sh.level>=T.GAP*.3 then m.loco.poise=true end
        if sh.blind<T.FROM or sh.whips>0 and sh.level<T.GAP then return end
        for _,l in ipairs(m.loco.legs) do if l.swinging or l.swat or l.slide or l.high then return end end
        if not require("colossus_boss").claim(m,"shake",sh) then return end
        local q=L.worldToLocal(pos,m:getHullFrame())
        -- Away from you first, so that your side is the one that comes.
        if math.abs(q.Y)>400 then sh.side=q.Y>0 and -1 or 1 end
        sh.phase,sh.age,sh.lands,sh.whips="lean",0,T.LEAN,sh.whips+1
        sh.count=sh.count+1
        sh.taut,sh.struck,sh.slung,sh.from,sh.spin,sh.rayIn=0,nil,nil,nil,nil,0
        local x=clamp(q.X,-6000,6000)
        sh.tell=Threat.warn(m,{kind="shake",answer="hold",lands=T.LEAN,radius=3500,power=1,
            at=function() return m:getDeckPoint(v(x,-sh.side*4200,0)) end})
        local hull=m:toWorld(m.loco.hullPos)
        W.fxAt(p,"metalScreech",hull,.5,1,"thrash_lean",0)
        W.fxAt(p,"horn",hull,.48,1,"thrash_horn",0)
        Life.scare(m,1)
        if sh.count==1 and m.announce then m:announce("HOLD YOUR LINE",2) end
        return
    end
    local was=sh.age
    sh.age=was+dt
    local t=sh.age
    if sh.phase=="ease" then
        -- from: called off. Else the end of a whip, on the clock that began with the lean.
        tilt(m,sh.from and settle(sh.from,sh.spin,t) or Shake.sway(t)*sh.side,dt)
        if t>=(sh.from and T.EASE or T.ALL) then
            m.loco.shakeRoll=0
            sh.phase,sh.age,sh.level,sh.from,sh.spin,sh.lands="idle",0,0,nil,nil,nil
            return
        end
        if t<1.5+(sh.from and 0 or T.LEAN+T.WHIP) then m.loco.poise=true end
    else
        m.loco.poise=true
        tilt(m,Shake.sway(t)*sh.side,dt)
        local hull=m:toWorld(m.loco.hullPos)
        if sh.phase=="lean" and math.floor(t/.4)~=math.floor(was/.4) then
            local k=math.floor(t/.4)
            W.fxAt(p,({"creak","creak2","creak3"})[k%3+1],hull,.5+.06*t,1,"thrash_creak",0)
            W.vfx(p,"steam",m:getDeckPoint(v(({5600,-5600,1800,-1800})[k%4+1],sh.side*3500,-700)),4)
            if runState then runState.dip=math.max(runState.dip or 0,.4+.4*t) end
        end
        if sh.phase=="lean" and t>=T.LEAN then
            sh.phase=T.LEAN+T.WHIP>t and "whip" or "ease"
            Threat.land(sh.tell,false)
            W.fxAt(p,"stoneShake",hull,.5,1,"thrash_whip",0)
            W.fxAt(p,"air",hull,.4,1,"thrash_whip_air",0)
            if runState then runState.dip=math.max(runState.dip or 0,2.5) end
        end
    end
    local q=alive and L.worldToLocal(pos,m:getHullFrame()) or nil
    if q then
        local on,taut=riding(m,runState)
        sh.taut=on and taut and (sh.taut or 0)+dt or 0
        -- How fast it rolls until the next look, as the hull will really be moved.
        local ahead=T.LOOK+dt
        local next=sh.from and settle(sh.from,sh.spin,t+ahead) or Shake.sway(t+ahead)*sh.side
        local rate=(next-m.loco.shakeRoll)/ahead
        strike(m,p,pos,q,rate,dt,runState)
        if sh.phase=="whip" and not sh.slung and not sh.struck and t>=T.LEAN+T.WHIP*T.SLING and sh.taut>=T.HELD then
            sling(m,p,pos,q,rate,runState)
        end
        local cm=p.CharacterMovement
        local now=cm and cm.Velocity
        local n=now and len(now) or 0
        if n>T.WILD then cm.Velocity=v(now.X*T.WILD/n,now.Y*T.WILD/n,now.Z*T.WILD/n) end
    end
    if sh.phase=="whip" and t>=T.LEAN+T.WHIP then
        sh.phase,sh.lands="ease",nil
        local hull=m:toWorld(m.loco.hullPos)
        W.fxAt(p,"impactLarge",hull,.45,1,"thrash_stop",0)
        if runState then runState.dip=math.max(runState.dip or 0,3.4) end
    end
end

local function deck(m,p,pos,ground,dt,runState)
    local sh=m.shake
    local boss=require("colossus_boss")
    local now=m.time or 0
    local fight=m.stage=="hunt" and not m.impervious and not m.wake and m.loco.kneelTarget==0 and (m.loco.kneel or 0)==0
    local foot=fight and pos and ground and boss.footing(m,p,pos)
    local q=pos and L.worldToLocal(pos,m:getHullFrame()) or nil
    local over=q and math.abs(q.X)<8500 and math.abs(q.Y)<6800 and q.Z>-20
    if sh.phase=="idle" then
        sh.aboard=over and fight and sh.aboard+dt or math.max(0,sh.aboard-dt*2)
        local dm=m.dismantle
        local angry=dm and (dm.broken or 0)>=2 and Hunt.has(m,"shake")
        if angry and foot and sh.aboard>=Shake.ABOARD and now>=sh.next then
            -- The first one waits until there is something overhead to hook.
            if sh.count==0 and not sh.anchor then
                sh.scan=(sh.scan or 0)+1
                sh.anchor=boss.overhead(m,p,pos,sh.scan)
            end
            if (sh.count>0 or sh.anchor) and boss.claim(m,"shake",sh) then
                sh.phase,sh.age,sh.thrown,sh.held="shake",0,false,nil
                sh.count=sh.count+1
                sh.tell=Threat.warn(m,{kind="shake",answer="hold",lands=Shake.THROW,radius=9000,power=1,
                    at=function() return m:toWorld(m.loco.hullPos) end})
                -- Your side goes up first, then the deck drops out from under you.
                sh.side=q.Y>=0 and -1 or 1
                local hull=m:toWorld(m.loco.hullPos)
                W.fxAt(p,"metalScreech",hull,.5,1,"shake_lean")
                W.fxAt(p,"horn",hull,.48,.9,"shake_horn")
                Life.scare(m,1)
                m:announce("IT IS SHAKING YOU OFF — HOOK ON AND HOLD",2.6)
            end
        end
    elseif sh.phase=="ease" then
        m.loco.shakeRoll=(m.loco.shakeRoll or 0)*math.exp(-dt*1.6)
        if math.abs(m.loco.shakeRoll)<.05 then m.loco.shakeRoll=0 sh.old=nil sh.phase,sh.next,sh.aboard="idle",now+Shake.REST*.6,0 end
    else
        local was=sh.age
        sh.age=sh.age+dt
        local t=sh.age
        m.loco.shakeRoll=Shake.pose(t)*sh.side
        local hull=m:toWorld(m.loco.hullPos)
        if math.floor(t/.42)~=math.floor(was/.42) and t<Shake.LEAN then
            W.fxAt(p,({"creak","creak2","creak3"})[math.floor(t/.42)%3+1],hull,.5+.05*t,.9,"shake_creak",0)
            if runState then runState.dip=math.max(runState.dip or 0,.5+.4*t) end
            W.vfx(p,"steam",m:getDeckPoint(v(({5600,-5600,1800,-1800})[math.floor(t/.42)%4+1],-sh.side*3500,-700)),4)
        end
        if was<Shake.LEAN and t>=Shake.LEAN then
            W.fxAt(p,"stoneShake",hull,.5,1,"shake_whip")
            W.fxAt(p,"impactLarge",hull,.45,1,"shake_whip_hit")
            if runState then runState.dip=math.max(runState.dip or 0,3.4) end
        end
        if not sh.thrown and t>=Shake.THROW then
            sh.thrown=true
            Threat.land(sh.tell,foot~=nil and foot~=false and not m.hooked)
            if foot and not m.hooked then
                -- Out over the low edge, with time in the air to throw a hook.
                local a=L.localToWorld(v(0,0,0),v(0,0,0),{Pitch=0,Yaw=m.loco.yaw,Roll=0})
                local d=L.localToWorld(v(0,-sh.side,0),v(0,0,0),{Pitch=0,Yaw=m.loco.yaw,Roll=0})
                d=add(d,a,-1)
                if p.CharacterMovement then
                    p.CharacterMovement:SetMovementMode(3,0)
                    p.CharacterMovement.Velocity=v(d.X*1150,d.Y*1150,620)
                end
                if m.stats then m.stats.shakenOff=(m.stats.shakenOff or 0)+1 end
                m:announce("THROWN — HOOK THE SHIP BEFORE THE WATER",2)
            elseif over and m.hooked then
                -- A lucky jump is only safe. Holding on is what pays.
                sh.held=true
                local b=m.boss
                if b then b.overdriveUntil=math.max(b.overdriveUntil or 0,now+4.5) end
                if m.stats then m.stats.shakeHeld=(m.stats.shakeHeld or 0)+1 end
                if m.rewardSiphon then m:rewardSiphon(p,10,"shake_held") end
                m:announce("HELD ON! OVERDRIVE +35% DMG",2.4)
            end
        end
        if t>=Shake.TIME then
            m.loco.shakeRoll=0
            sh.phase,sh.age,sh.aboard="idle",0,0
            sh.next=now+Shake.REST
        end
    end
end

local function pour(m,dt)
    local sh=m.shake
    -- Water finds the low side.
    local roll=m.loco.shakeRoll or 0
    for s,h in pairs(sh.sheets) do
        local low=math.max(clamp((roll*s-2.5)/5,0,1),m.fall and m.fall.pour or 0)
        h.wet=(h.wet or 0)+(low-(h.wet or 0))*(1-math.exp(-dt*(low>(h.wet or 0) and 5 or 2)))
        h:show(h.wet>.03)
        if h.on then
            h:run(dt,1/2.4)
            h:set("Density",h.wet)
            local f=m.life and m.life.air and m.life.air.foam
            if f then h:vec("Shade",f[1]*.8,f[2]*.8,f[3]*.8) end
        end
    end
end

function Shake.tick(m,p,pos,ground,dt,runState)
    local sh=m.shake
    if not sh or dt<=0 then return end
    -- The old one only for old checks. It has phases of its own, and finishes what it began.
    if sh.phase=="shake" or sh.old or sh.phase=="idle" and m.hunt and m.hunt.all then deck(m,p,pos,ground,dt,runState)
    else thrash(m,p,pos,dt,runState) end
    pour(m,dt)
end

return Shake
