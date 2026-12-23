-- The Scrape: the Stomp. A foot comes down and the water stands up. Owner: Body.
--   air     a raised foot is the warning: where it lands and when is known from the gait
--   land    the sea jumps to knee height round the sole and slopes away outward
--   after   it falls back. Above it, or outside it, nothing happened
-- No warning, no harm: whoever was too far off to be warned is not hit either.
-- The leg dies with its knee. After that the foot only drags.
local W=require("world")
local L=require("colossus_loco")
local Fx=require("colossus_fx")
local Threat=require("colossus_threat")
local Hunt=require("colossus_hunt")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Stomp={}
Stomp.WARN=1.2        -- seconds before touchdown
Stomp.TOP=4500        -- height of the water over the sole: a flier circling a knee is not out of it
Stomp.CORE=1700       -- it stands this high out to here
Stomp.RADIUS=4000     -- and is down to nothing here
Stomp.RISE=0.5        -- seconds to the top, and as long to come down
Stomp.LIVE=0.85       -- it hurts for this long
Stomp.DAMAGE={26,14}  -- over the sole, at the rim
Stomp.CARE=1400       -- how close to the water somebody must be, or be heading, to be warned
Stomp.CARE_Z=900

local function clamp(x,a,b) return math.max(a,math.min(b,x)) end

-- Height of the water r cm from the sole, t seconds after it landed. The drawn column
-- is thrown by the same curve.
function Stomp.top(r,t)
    if r>=Stomp.RADIUS or t<=0 then return 0 end
    local u=1-t/Stomp.RISE
    return Stomp.TOP*math.max(0,1-u*u)*clamp((Stomp.RADIUS-r)/(Stomp.RADIUS-Stomp.CORE),0,1)
end

function Stomp.build(m,p,keep)
    local st={warned={},blow=nil,rings={}}
    m.stomp=st
    -- Up and gravity are set so the middle of the swarm peaks at TOP after RISE seconds.
    local function throw(set,top)
        set.Loop,set.Life,set.Drop=0,Stomp.RISE*2.4,60
        set.Gravity=2*top/Stomp.RISE^2
        set.Up=2*top/Stomp.RISE
        return Fx.make(m,"Fall",{parent=false,hidden=true,wide=2.5,set=set})
    end
    st.rings[1]=throw({Stagger=.12,Radius=Stomp.CORE,Fill=1,Out=300,Size=430,Grow=1.5,Stretch=.0002,Opacity=.85},Stomp.TOP)
    st.rings[2]=throw({Stagger=.12,Radius=Stomp.CORE,Fill=0,Out=2500,Size=300,Grow=1.8,Stretch=.0003,Opacity=.8},Stomp.TOP*.45)
    return st
end

local function quiet(st)
    for i,w in pairs(st.warned) do w.over=true st.warned[i]=nil end
end
function Stomp.reset(m)
    local st=m.stomp
    if not st then return end
    quiet(st)
    st.blow=nil
    for _,h in pairs(st.rings) do h.left=nil h:show(false) end
end
function Stomp.clear(m) m.stomp=nil end

-- Is somebody at pos, or on this course, going to be anywhere near it?
local function near(m,pos,foot,left)
    local ahead=Threat.forecast(m,left) or pos
    local d=add(pos,foot,-1)
    local e=add(ahead,foot,-1)
    local reach=Stomp.RADIUS+Stomp.CARE
    return math.min(d.X*d.X+d.Y*d.Y,e.X*e.X+e.Y*e.Y)<reach*reach
        and math.min(d.Z,e.Z)<Stomp.TOP+Stomp.CARE_Z
end

-- A dead leg still makes itself heard: it scrapes, and it broke once.
local function wreckage(m,p,pos,runState)
    for _,ev in ipairs(m.loco.events) do
        if ev.kind=="knee" then
            local leg=m.loco.legs[ev.index]
            local at=m:toWorld(v(leg.kneePos.X,leg.kneePos.Y,leg.seabedZ+60))
            W.vfx(p,"excavate",at,5)
            W.vfx(p,"dustWide",at,5)
            for k=0,5 do
                local a=k*math.pi/3
                W.jet(p,"dustWide",add(at,v(1100*math.cos(a),1100*math.sin(a),40)),2.4,1.8)
            end
            W.fxAt(p,"impactLarge",at,.38,1,"knee_down")
            W.fxAt(p,"metalScreech",at,.45,.95,"knee_fold")
            if pos and runState then
                runState.dip=math.max(runState.dip or 0,4.5*clamp(1-len(add(pos,at,-1))/26000,0,1))
            end
        elseif ev.kind=="drag" then
            local at=m:toWorld(ev.pos)
            W.vfx(p,"dustWide",add(at,v(0,0,90)),2.2)
            W.fxAt(p,"mechStep",at,.5,.5,"col_drag_end")
        end
    end
    local st=m.stomp
    if (m.time or 0)<(st.dragAt or 0) then return end
    for _,leg in ipairs(m.loco.legs) do
        if leg.lame and (leg.swinging or leg.slide and leg.slide.kind=="gather") then
            st.dragAt=(m.time or 0)+.55
            local at=m:toWorld(leg.footPos)
            W.vfx(p,"dustWide",add(at,v(0,0,60)),1.6)
            W.fxAt(p,"metalScreech",at,.42,.38,"col_drag",.9)
        end
    end
end

function Stomp.tick(m,p,pos,dt,runState)
    local st=m.stomp
    if not st or dt<=0 then return end
    wreckage(m,p,pos,runState)
    local foam=m.life and m.life.air and m.life.air.foam
    for _,h in pairs(st.rings) do
        if h:age(dt) and foam then h:vec("Shade",foam[1],foam[2],foam[3]) end
    end
    local b=st.blow
    if b then
        b.age=b.age+dt
        if b.age>Stomp.LIVE or m.stage~="hunt" then st.blow=nil
        elseif pos and not b.hit then
            local d=add(pos,b.pos,-1)
            local r=math.sqrt(d.X*d.X+d.Y*d.Y)
            -- Feet, not the middle of the body: the water has to reach you.
            if d.Z>-600 and d.Z-90<Stomp.top(r,b.age) then
                local away=r>50 and unit(v(d.X,d.Y,0)) or v(1,0,0)
                local k=clamp((r-Stomp.CORE)/(Stomp.RADIUS-Stomp.CORE),0,1)
                b.hit=true
                if Threat.hit(p,m,pos,{kind="stomp",damage=Stomp.DAMAGE[1]+(Stomp.DAMAGE[2]-Stomp.DAMAGE[1])*k,
                    source=b.pos,impulse=add(v(0,0,1250-350*k),away,1700-500*k)}) then
                    if b.warn then b.warn.hit=true end
                    W.vfx(p,"dustWide",pos,2)
                    W.fxAt(p,"waterSplash",pos,.8,.9,"stomp_hit",0)
                    if runState then runState.dip=math.max(runState.dip or 0,3) end
                end
            end
        end
    end
    -- While the hull falls the feet are only catching it, and the bell gets its beats alone.
    if not Hunt.has(m,"stomp") or m.stage~="hunt" or m.wake or m.loco.kneelTarget==1 or not pos
        or require("colossus_boss").phrase(m) or require("colossus_shake").thrashing(m) then quiet(st) return end
    for i,leg in ipairs(m.loco.legs) do
        local w=st.warned[i]
        local left=not leg.lame and L.landsIn(m.loco,leg)
        if left then
            if w then w.lands=w.age+left
            elseif left<=Stomp.WARN and left>=Threat.MIN_WARN then
                local foot=m:toWorld(leg.targetPos)
                if near(m,pos,foot,left) then
                    st.warned[i]=Threat.warn(m,{kind="stomp",answer="high",at=foot,radius=Stomp.RADIUS,lands=left,power=.8})
                end
            end
        elseif w then
            local down=false
            for _,ev in ipairs(m.loco.events) do down=down or ev.kind=="footfall" and ev.leg==leg.id end
            if not down then w.over=true st.warned[i]=nil end   -- the step never came
        end
    end
end

-- leg: "FL" etc, wp: the sole, world. Called for every sound foot that lands.
function Stomp.land(p,m,leg,wp,pos,runState)
    local st=m.stomp
    if not st then return end
    local w
    for i,l in ipairs(m.loco.legs) do
        if l.id==leg and not l.lame then w=st.warned[i] st.warned[i]=nil end
    end
    if not w then return end
    Threat.land(w)
    st.blow={pos=W.copy(wp),age=0,warn=w}
    local at=add(wp,v(0,0,30))
    for _,h in pairs(st.rings) do h:burst(at,Stomp.RISE*2.4) end
    -- The cooked spray stands in the same ring, so it reads with or without the swarm.
    for k=0,7 do
        local a=k*math.pi/4
        local out=v(math.cos(a),math.sin(a),0)
        W.jet(p,"dustWide",add(add(wp,out,Stomp.CORE),v(0,0,300)),5,2.4)
        if k%2==0 then W.jet(p,"plume",add(add(wp,out,Stomp.CORE*.7),v(0,0,1500)),4,2.4) end
    end
    W.fxAt(p,"waterSplash",wp,.5,1,"stomp_wall")
    W.fxAt(p,"impactLarge",wp,.44,1,"stomp_blow")
end

return Stomp
