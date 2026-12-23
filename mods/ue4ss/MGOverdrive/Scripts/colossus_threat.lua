-- The Scrape: the one place every attack goes through (hq/plans/hunt-contract.md).
--   track     where the player is, how fast, and how their course is bending
--   forecast  where that course puts them in t seconds
--   warn      an attack says what it will do, where, when, and the move that beats it
--   hit       the only way the ship hurts anybody. It cuts the line and opens a short grace
-- Two lanes. Pressure (flak, the lamp, hot skin) runs all the time. Set pieces take turns
-- through Boss.claim. Pressure keeps its blows clear of a set piece landing.
local W=require("world")
local L=require("colossus_loco")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local T={}
T.PRESSURE={flak=true,lantern=true,heat=true}
T.GRACE=0.55      -- seconds after a hit in which nothing else lands
T.LOCK=0.6        -- seconds before a cut line can be thrown again
T.CLASH=0.5       -- pressure never lands this close to a set piece
T.MEMORY=0.5      -- seconds of path kept
T.MIN_WARN=0.9    -- no set piece gives less

local function clamp(x,a,b) return math.max(a,math.min(b,x)) end

function T.reset(m)
    m.tells={}
    m.path={at={},vel=v(0,0,0),rel=0,turn=0}
    m.graceUntil=0
    if m.stats then m.stats.hits={} end
end

-- First thing in every ship tick, before the ship moves.
function T.track(m,pos,dt)
    if not m.path then T.reset(m) end
    local h=m.path
    for i=#m.tells,1,-1 do
        local w=m.tells[i]
        w.age=w.age+dt
        if w.over or w.age>w.lands+1.5 then table.remove(m.tells,i) end
    end
    if not pos or dt<=0 then return end
    local list,now=h.at,m.time or 0
    local last=list[#list]
    -- A respawn or a warp is not a course.
    if last and len(add(pos,last.pos,-1))>math.max(400,9000*dt) then list={} h.at=list h.q=nil end
    list[#list+1]={t=now,pos=W.copy(pos)}
    while #list>2 and now-list[2].t>T.MEMORY do table.remove(list,1) end
    -- Speed over the last tenth of a second, and over the stretch before it.
    local n=#list
    local a,b=list[n],nil
    for i=n-1,1,-1 do b=list[i] if a.t-b.t>=0.1 then break end end
    if not b or a.t-b.t<1e-4 then h.vel=v(0,0,0) h.rel=0 h.turn=0 h.rise=0 return end
    local vel=add(a.pos,b.pos,-1)
    vel=v(vel.X/(a.t-b.t),vel.Y/(a.t-b.t),vel.Z/(a.t-b.t))
    h.vel=vel
    local c=list[1]
    h.turn,h.rise=0,0
    if b.t-c.t>0.12 then
        local old=add(b.pos,c.pos,-1)
        local s0=math.sqrt(old.X^2+old.Y^2)/(b.t-c.t)
        local s1=math.sqrt(vel.X^2+vel.Y^2)
        if s0>300 and s1>300 then
            local d=math.atan(vel.Y,vel.X)-math.atan(old.Y,old.X)
            d=(d+math.pi)%(2*math.pi)-math.pi
            h.turn=clamp(d/((a.t-c.t)/2),-1.6,1.6)
        end
        h.rise=clamp((vel.Z-old.Z/(b.t-c.t))/((a.t-c.t)/2),-1400,1400)
    end
    -- Speed over the ship's own steel. Hanging still on a walking ship is still.
    local q=L.worldToLocal(pos,m:getHullFrame())
    if h.q then
        local d=len(add(q,h.q,-1))/dt
        h.rel=(h.rel or 0)+(d-(h.rel or 0))*(1-math.exp(-dt*14))
    end
    h.q=q
end

function T.velocity(m) return m.path and m.path.vel or v(0,0,0) end
-- cm/s against the hull. This is the speed "slow is caught" means.
function T.speed(m) return m.path and m.path.rel or 0 end

-- Where the present course leads. Keeps turning at the rate you are turning now, so a lazy
-- circle is no hiding place, and a dash or a new line breaks it.
function T.forecast(m,sec)
    local h=m.path
    local last=h and h.at[#h.at]
    if not last then return nil end
    local s=math.sqrt(h.vel.X^2+h.vel.Y^2)
    local w=h.turn or 0
    local yaw=math.atan(h.vel.Y,h.vel.X)+w*0.05   -- the speed is an average over the last tenth
    local x,y
    if math.abs(w)<0.05 then x,y=s*sec*math.cos(yaw),s*sec*math.sin(yaw)
    else x=s/w*(math.sin(yaw+w*sec)-math.sin(yaw)) y=-s/w*(math.cos(yaw+w*sec)-math.cos(yaw)) end
    local z=h.vel.Z*sec+0.5*(h.rise or 0)*sec*sec*0.6
    return v(last.pos.X+x,last.pos.Y+y,last.pos.Z+clamp(z,-2600,2600))
end

-- An attack announces itself. w={kind,lands=seconds from now,at=world point or function,
-- radius,answer="turn|hide|high|letgo|hold|leave|move",power=0..1}. Keep the table: set
-- w.over=true if the attack is called off, T.land(w) on the frame it strikes.
function T.warn(m,w)
    w.age=0
    w.lane=T.PRESSURE[w.kind] and "pressure" or "set"
    if not m.tells then T.reset(m) end
    m.tells[#m.tells+1]=w
    return w
end
function T.land(w,hit) if w then w.landed=w.age w.hit=hit or false end end
function T.at(w) if type(w.at)=="function" then return w.at() end return w.at end
function T.left(w) return w.lands-w.age end

-- True when a pressure shot landing in sec seconds would blur into a set piece.
function T.clash(m,sec)
    for _,w in ipairs(m.tells or {}) do
        if w.lane=="set" and not w.over and not w.landed and math.abs(T.left(w)-sec)<T.CLASH then return true end
    end
    return false
end

-- h={kind,damage,source=world point,impulse=world velocity to leave with,cut=false to spare the
-- line,lock=seconds,tick=true for burns that ignore grace}. Returns true if it landed.
function T.hit(p,m,pos,h)
    local tools=p and p.BP_PlayerTools
    if m.impervious or m.stage~="hunt" or not tools or (tools["Current Player Health"] or 0)<=0 then return false end
    local now=m.time or 0
    if not h.tick then
        if now<(m.graceUntil or 0) then return false end
        m.graceUntil=now+T.GRACE
    end
    local dmg=h.damage*(m.damageTakenMult or 1)
    tools["Current Player Health"]=math.max(0,tools["Current Player Health"]-dmg)
    if m.stats then
        m.stats.damageTaken=(m.stats.damageTaken or 0)+dmg
        m.stats.hits=m.stats.hits or {}
        m.stats.hits[h.kind]=(m.stats.hits[h.kind] or 0)+dmg
    end
    if not h.tick and tools["Play Damage Visual Effects"] then
        pcall(tools["Play Damage Visual Effects"],tools,pos,h.source or pos,1)
    end
    local s=m.lastRunState
    if not h.tick and h.cut~=false and s then s.knock={lock=h.lock or T.LOCK,kind=h.kind} end
    if not h.tick and s then s.blow={source=h.source,damage=dmg,kind=h.kind} end
    if h.impulse and p.CharacterMovement then
        p.CharacterMovement:SetMovementMode(3,0)
        p.CharacterMovement.Velocity=h.impulse
    end
    return true
end

-- Cuts and kicks heal. Nothing else on the ship does.
function T.heal(p,m,amount)
    local tools=p and p.BP_PlayerTools
    local cur=tools and tools["Current Player Health"] or 0
    if cur<=0 or cur>=100 then return false end
    tools["Current Player Health"]=math.min(100,cur+amount)
    W.fx(p,"reward",1.08,0.42,"col_heal",0.25)
    return true
end

return T
