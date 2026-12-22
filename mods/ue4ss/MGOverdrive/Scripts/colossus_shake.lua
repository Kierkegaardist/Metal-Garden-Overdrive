-- The Scrape: the Shake. Once two systems are gone the ship stops pretending
-- you are not there. It leans, waits, and whips itself back the other way.
--   lean    the deck tips to one side. Everything loose pours off that edge
--   whip    it snaps across. Boots on the deck leave it, down the new slope
-- The Keel Bell wants you off the plate. The Shake wants you off the ship, so
-- the answer is the opposite one: hook something and hold on until it settles.
local W=require("world")
local L=require("colossus_loco")
local Fx=require("colossus_fx")
local Life=require("colossus_life")
local v,add,len=W.v,W.add,W.len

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
    m.loco.shakeRoll=0
    for _,h in pairs(sh.sheets) do h:show(false) h.wet=0 end
end
function Shake.clear(m) m.shake=nil end
function Shake.active(m) local s=m.shake return s~=nil and s.phase=="shake" and s.age<Shake.LEAN+Shake.WHIP+.9 end

-- Losing power lets go of the hull gently; it never freezes half over.
function Shake.cancel(m)
    local sh=m.shake
    if sh and sh.phase=="shake" and sh.age<Shake.LEAN then sh.phase="ease" end
end

function Shake.tick(m,p,pos,ground,dt,runState)
    local sh=m.shake
    if not sh or dt<=0 then return end
    local boss=require("colossus_boss")
    local now=m.time or 0
    local fight=m.stage=="hunt" and not m.impervious and not m.wake and m.loco.kneelTarget==0 and (m.loco.kneel or 0)==0
    local foot=fight and pos and ground and boss.footing(m,p,pos)
    local q=pos and L.worldToLocal(pos,m:getHullFrame()) or nil
    local over=q and math.abs(q.X)<8500 and math.abs(q.Y)<6800 and q.Z>-20
    if sh.phase=="idle" then
        sh.aboard=over and fight and sh.aboard+dt or math.max(0,sh.aboard-dt*2)
        local dm=m.dismantle
        local angry=dm and (dm.broken or 0)>=2
        if angry and foot and sh.aboard>=Shake.ABOARD and now>=sh.next then
            -- The first one waits until there is something overhead to hook.
            if sh.count==0 and not sh.anchor then
                sh.scan=(sh.scan or 0)+1
                sh.anchor=boss.overhead(m,p,pos,sh.scan)
            end
            if (sh.count>0 or sh.anchor) and boss.claim(m,"shake",sh) then
                sh.phase,sh.age,sh.thrown,sh.held="shake",0,false,nil
                sh.count=sh.count+1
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
        if math.abs(m.loco.shakeRoll)<.05 then m.loco.shakeRoll=0 sh.phase,sh.next,sh.aboard="idle",now+Shake.REST*.6,0 end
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

return Shake
