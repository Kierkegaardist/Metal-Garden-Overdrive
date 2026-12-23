-- The Scrape: the Swat. A leg comes at you out of the walk. Owner: Swat (hq/plans/act1-better.md).
--   wind    1.2 s: the leg lifts off the bottom, cocks back and groans. Its aim follows your
--           course, but only slowly: a steady line or circle stays covered, a break does not
--   strike  0.5 s: foot and shin sweep through the aim, which no longer moves
--   back    the foot is set down where the stride wants it, and the ship walks on
-- The motion is colossus_loco.lua. This picks the leg and the moment, and decides who was hit.
local W=require("world")
local L=require("colossus_loco")
local Threat=require("colossus_threat")
local Hunt=require("colossus_hunt")
local Boss=require("colossus_boss")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Swat={}
Swat.LANDS=L.SWAT_WIND+L.SWAT_HIT   -- seconds from the first groan to the blow
Swat.FIRST=8           -- no swat in the first seconds of a fight
Swat.REST={9.5,12}     -- start to start with four good legs, before waiting for a leg to be free
Swat.THIRD={10.5,13}    -- the same in Act 3, whatever the knees are like
Swat.QUICKER=1.5       -- sooner for each knee that is gone
Swat.POISE=1.6         -- the longest it stands on all four waiting for a clean swing
Swat.AFTER=4           -- seconds on its feet again before it swings
Swat.TURN=400          -- cm/s the aim can still be moved while the leg winds up
Swat.SETTLE=0.4        -- before anybody can have answered it, the aim settles faster than that:
Swat.QUICK=1800        -- the ship is stopping under it, and takes whoever hangs on it along
Swat.FOOT=1300         -- how close to the middle of the foot is a hit
Swat.SHIN=800          -- and to the shin
Swat.LIVE=5000         -- slower than this it is only a leg: no blow as it starts and stops
Swat.DAMAGE=33
Swat.KNOCK=3000
Swat.RISE=650
Swat.CLEAR=600         -- the steel is solid to a body again once it is this far off its skin
local PAWN=2           -- ECC_Pawn

local function phase(sw,name) sw.phase=name end
local function rest(sw,m)
    local sound=0
    for _,parts in ipairs(m.legActors) do if parts.knee and (parts.knee.hp or 0)>0 then sound=sound+1 end end
    sw.n=sw.n+1
    local u=(sw.n*0.618)%1
    -- By Act 3 the knees are long gone, and the lamp and the thrash fill the gaps.
    if m.hunt and m.hunt.act==3 then return Swat.THIRD[1]+(Swat.THIRD[2]-Swat.THIRD[1])*u end
    return Swat.REST[1]+(Swat.REST[2]-Swat.REST[1])*u-Swat.QUICKER*(4-sound)
end

-- A leg at two hundred metres a second must not carry a body with it. Shots and hooks still
-- meet the steel, only the player's own body passes.
local function solid(m,sw,index,flag)
    local parts=m.legActors and m.legActors[index]
    if not parts then return end
    for _,a in ipairs({parts.lower,parts.foot,parts.ankle and parts.ankle.actor}) do
        local c=W.valid(a) and a.StaticMeshComponent
        if W.valid(c) and c.SetCollisionResponseToChannel then c:SetCollisionResponseToChannel(PAWN,flag and 2 or 0) end
    end
    sw.soft=not flag and index or nil
end

function Swat.build(m,p,keep)
    m.swat={phase="idle",clock=0,due=Swat.FIRST,stood=0,n=0,last={}}
    return m.swat
end
local function finish(m,sw)
    if sw.warn and not sw.warn.landed then sw.warn.over=true end
    sw.warn,sw.leg,sw.at,sw.from,sw.to,sw.age,sw.lands,sw.hit=nil,nil,nil,nil,nil,nil,nil,nil
    phase(sw,"idle")
    local b=m.boss
    if b and b.threat and b.threat.kind=="swat" then b.threat=nil b.recoverUntil=math.max(b.recoverUntil or 0,(m.time or 0)+.85) end
end
function Swat.reset(m)
    local sw=m.swat
    if not sw or not sw.last then return end
    finish(m,sw)
    sw.look=nil
    if sw.soft then solid(m,sw,sw.soft,true) end
    sw.clock,sw.due,sw.stood,sw.n,sw.pos,sw.poised,sw.near,sw.down=0,Swat.FIRST,0,0,nil,nil,nil,nil
end
function Swat.clear(m) m.swat=nil end

-- Gap from the stretch p0-p1 flown this frame to a capsule that moved from a0-b0 to a1-b1.
-- Taken in small steps, so nothing is jumped over however long the frame.
local function gapTo(p,a,b)
    local d=add(b,a,-1)
    local n=d.X*d.X+d.Y*d.Y+d.Z*d.Z
    local k=n>1 and math.max(0,math.min(1,((p.X-a.X)*d.X+(p.Y-a.Y)*d.Y+(p.Z-a.Z)*d.Z)/n)) or 0
    return len(add(p,add(a,d,k),-1))
end
local function mix(a,b,k) return v(a.X+(b.X-a.X)*k,a.Y+(b.Y-a.Y)*k,a.Z+(b.Z-a.Z)*k) end
-- Below zero: touched. Second result: where the leg was then.
function Swat.sweep(p0,p1,knee0,knee1,ankle0,ankle1)
    local n=math.max(1,math.ceil(math.max(len(add(ankle1,ankle0,-1)),len(add(p1,p0,-1)))/500))
    local best,at=1e9,nil
    for i=0,n do
        local k=i/n
        local p,a,b=mix(p0,p1,k),mix(knee0,knee1,k),mix(ankle0,ankle1,k)
        -- The ankle end of the shin has the foot below it.
        local down=unit(add(b,a,-1))
        local g=math.min(gapTo(p,a,b)-Swat.SHIN,len(add(p,add(b,down,250),-1))-Swat.FOOT)
        if g<best then best,at=g,b end
    end
    return best,at
end

local function standing(m)
    local h,k=m.hunt,m.loco
    return m.stage=="hunt" and not m.wake and (not h or h.phase=="stand" or h.phase=="hunt3")
        and not k.fall and k.kneelTarget==0 and (k.kneel or 0)==0
end
local function alive(p)
    local tools=p and p.BP_PlayerTools
    return tools and (tools["Current Player Health"] or 0)>0
end
local function whole(m,i)
    local parts=m.legActors and m.legActors[i]
    return parts and parts.knee and (parts.knee.hp or 0)>0
end

local function rel(m,p) return add(p,m:toWorld(v(0,0,0)),-1) end
-- The leg with the cleanest swing at where you will be.
local function pick(m,aim)
    local sound=0
    for i,leg in ipairs(m.loco.legs) do if not leg.lame and whole(m,i) then sound=sound+1 end end
    if sound<2 then return end
    local at,course=rel(m,aim),Threat.velocity(m)
    local best,arc
    for i in ipairs(m.loco.legs) do
        if whole(m,i) and L.swatReady(m.loco,i) then
            local a=L.swatArc(m.loco,i,at,course)
            if a and (not arc or a.score>arc.score) then best,arc=i,a end
        end
    end
    return best,arc
end
Swat.pick=pick

local function show(m,sw,arc)
    sw.arc=arc
    sw.from,sw.to=m:toWorld(L.swatPoint(arc,-1)),m:toWorld(L.swatPoint(arc,1))
end

local function start(m,p,sw,i,arc,aim)
    if not Boss.claim(m,"swat",sw) then return end
    if not L.swat(m.loco,i,arc) then return end
    sw.leg,sw.at,sw.age,sw.lands,sw.hit,sw.struck=i,aim,0,Swat.LANDS,false,false
    phase(sw,"wind")
    show(m,sw,arc)
    sw.due=sw.clock+rest(sw,m)
    solid(m,sw,i,false)
    sw.warn=Threat.warn(m,{kind="swat",answer="turn",lands=Swat.LANDS,radius=Swat.FOOT,power=1,at=function() return sw.at or aim end})
    sw.puffAt=.25
    local leg=m.loco.legs[i]
    local foot=m:toWorld(leg.footPos)
    W.fxAt(p,"creak3",m:toWorld(leg.kneePos),.42,1,"swat_groan",0,"tell")
    W.fxAt(p,"waterSplash",foot,.6,.9,"swat_lift",0)
    W.jet(p,"dustWide",add(foot,v(0,0,120)),4.5,1.6)
end

local function strike(m,p,sw,leg,pos,dt,runState)
    local now={knee=m:toWorld(leg.kneePos),ankle=m:toWorld(leg.anklePos)}
    local was=sw.last
    if was.knee and sw.pos and not sw.hit and len(add(now.ankle,was.ankle,-1))>Swat.LIVE*dt then
        local gap,at=Swat.sweep(sw.pos,pos,was.knee,now.knee,was.ankle,now.ankle)
        if gap<=0 then
            -- The way the leg is going through its middle, whichever part of it struck.
            local along=sw.arc.s
            if Threat.hit(p,m,pos,{kind="swat",damage=Swat.DAMAGE,source=at,
                impulse=add(v(0,0,Swat.RISE),along,Swat.KNOCK)}) then
                sw.hit=true
                if sw.warn then sw.warn.hit=true end
                W.vfx(p,"dustWide",pos,3)
                W.fxAt(p,"impactLarge",pos,.7,1,"swat_hit",0)
                if runState then runState.dip=math.max(runState.dip or 0,5) end
            end
        end
    end
end

-- Any leg that could get at this point, give or take?
local function inReach(m,aim)
    local at=rel(m,aim)
    for i,leg in ipairs(m.loco.legs) do
        if whole(m,i) and not leg.lame and len(add(at,leg.hipPos,-1))<L.SWAT_FAR then return true end
    end
    return false
end

function Swat.tick(m,p,pos,dt,runState)
    if m.loco then m.loco.poise=nil end
    local sw=m.swat
    if not sw or not sw.last or dt<=0 then return end
    local loco=m.loco
    if m.stage=="hunt" and not m.wake then sw.clock=sw.clock+dt end
    if sw.phase~="idle" then
        local leg=loco.legs[sw.leg]
        local move=leg and leg.swat
        if not standing(m) or not whole(m,sw.leg) or not pos or not alive(p) or not move then
            -- Done, or called off. The leg finds its own way down.
            if move then L.swatOff(loco) end
            finish(m,sw)
        else
            sw.age=sw.age+dt
            if move.phase~=sw.phase then
                if move.phase=="strike" then
                    W.fxAt(p,"air",m:toWorld(leg.anklePos),.45,1,"swat_air",0,"tell")
                    W.fxAt(p,"metalScreech",m:toWorld(leg.kneePos),.55,.9,"swat_go",0,"tell")
                    W.jet(p,"plume",m:toWorld(leg.kneePos),5,2.4)
                elseif sw.warn and not sw.warn.landed then Threat.land(sw.warn,sw.hit) end
                phase(sw,move.phase)
            end
            if sw.phase=="wind" then
                -- Someone who flies on as they were is where it already points.
                local ahead=Threat.forecast(m,math.max(L.SWAT_HIT,Swat.LANDS-sw.age))
                if ahead then
                    local d=add(ahead,sw.at,-1)
                    local n=len(d)
                    local aim=n>1 and add(sw.at,d,math.min(1,(sw.age<Swat.SETTLE and Swat.QUICK or Swat.TURN)*dt/n)) or sw.at
                    local arc=L.swatArc(loco,sw.leg,rel(m,aim),nil,sw.arc.s)
                    if arc then sw.at,move.arc=aim,arc show(m,sw,arc)
                    -- No room for the whole sweep there: a shorter one, taken in smoothly.
                    else sw.arc.s.k=math.max(.45,sw.arc.s.k-1.2*dt) end
                end
            elseif sw.phase=="strike" or move.phase=="back" and move.t<=dt then
                strike(m,p,sw,leg,pos,dt,runState)
                if sw.warn and not sw.warn.landed and sw.age>=Swat.LANDS then Threat.land(sw.warn,sw.hit) end
            end
            -- Water and rust stream off the foot.
            if sw.age>=sw.puffAt and sw.phase~="back" then
                sw.puffAt=sw.age+(sw.phase=="strike" and .09 or .3)
                W.jet(p,"dustWide",m:toWorld(leg.anklePos),sw.phase=="strike" and 4 or 2.5,2)
            end
        end
    end
    -- What the leg did this frame is what the next one sweeps from.
    local leg=sw.leg and loco.legs[sw.leg]
    if leg then sw.last.knee,sw.last.ankle=m:toWorld(leg.kneePos),m:toWorld(leg.anklePos)
    else sw.last.knee,sw.last.ankle=nil,nil end
    sw.pos=pos and W.copy(pos) or nil
    if sw.soft and not loco.legs[sw.soft].swat then
        local l=loco.legs[sw.soft]
        local ankle=m:toWorld(l.anklePos)
        if not pos or gapTo(pos,m:toWorld(l.kneePos),ankle)>800+Swat.CLEAR and len(add(pos,ankle,-1))>1450+Swat.CLEAR then
            solid(m,sw,sw.soft,true)
        end
    end
    if sw.phase~="idle" or not pos or not alive(p) then return end
    if not standing(m) then
        sw.stood,sw.down=0,true
        return
    end
    sw.stood=sw.stood+dt
    if sw.clock<sw.due or sw.stood<(sw.down and Swat.AFTER or 0) or sw.soft then return end
    if not Hunt.has(m,"swat") or Boss.phrase(m) then return end
    -- It stops between two steps and waits for a clean swing, then gives up and takes the step.
    if m.loco.poiseHeld then sw.poised=(sw.poised or 0)+dt
    elseif (sw.poised or 0)>=Swat.POISE then
        sw.poised=sw.poised+dt
        if sw.poised>Swat.POISE+2 then sw.poised=0 end
    end
    m.loco.poise=(sw.poised or 0)<Swat.POISE and sw.near or nil
    -- Looking costs a little, so not every frame.
    sw.look=((sw.look or 0)+1)%3
    if sw.look~=0 then return end
    local aim=Threat.forecast(m,Swat.LANDS)
    if not aim then return end
    sw.near=inReach(m,aim)
    local i,arc=pick(m,aim)
    if i then start(m,p,sw,i,arc,aim) end
    if sw.phase~="idle" then sw.poised=0 end
end
return Swat
