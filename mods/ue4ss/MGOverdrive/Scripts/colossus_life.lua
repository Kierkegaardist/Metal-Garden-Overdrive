-- The Scrape: what the ship does to the air and the water around it.
--   stacks   two smoke columns that thicken and glow with the engines' effort
--   feet     water sheets off a lifted pad, a crown of sea stands up where it lands
--   wounds   a broken system burns oil for the rest of the fight
--   gulls    a flock lives on the Crown and scatters before anything loud
--   rain     falls around the player in the squall and stops under any roof
-- All of it follows the weather, so smoke is lit by the sky it rises into.
local W=require("world")
local L=require("colossus_loco")
local Fx=require("colossus_fx")
local v,add,len=W.v,W.add,W.len

local Life={}

-- shade/sun light the smoke, foam lights the water, wind is cm drifted per life.
Life.AIR={
    hunt=    {shade={.030,.034,.042},sun={.21,.145,.085},foam={.30,.31,.31},wind={2300, 800,0},rain=0,   flock=0},
    dusk=    {shade={.026,.025,.034},sun={.27,.10,.04},foam={.25,.21,.20},wind={2700,1000,0},rain=0,   flock=0},
    squall=  {shade={.040,.052,.058},sun={.07,.10,.11},foam={.24,.29,.30},wind={4600,1800,0},rain=.75, flock=.25},
    tempest= {shade={.014,.019,.028},sun={.04,.06,.09},foam={.12,.15,.19},wind={5600,2200,0},rain=1,   flock=.45},
    collapse={shade={.020,.018,.021},sun={.36,.11,.035},foam={.23,.19,.18},wind={4200,1700,0},rain=.35, flock=1},
    wreckage={shade={.062,.070,.080},sun={.52,.40,.27},foam={.40,.41,.41},wind={1500, 600,0},rain=0,   flock=0},
}
Life.CROWN=2.9     -- seconds a splash stands
Life.RIPPLE=5.5

local function mix(a,b,k)
    for n,x in pairs(b) do
        if type(x)=="table" then for i=1,3 do a[n][i]=a[n][i]+(x[i]-a[n][i])*k end
        else a[n]=a[n]+(x-a[n])*k end
    end
end
local function copy(s)
    local o={}
    for n,x in pairs(s) do o[n]=type(x)=="table" and {x[1],x[2],x[3]} or x end
    return o
end
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end

function Life.build(m,p)
    m.fxWorld=p
    local life={drains={},crowns={},mists={},ripples={},wounds={},scatter=0,effort=0,roof=0,roofAt=0,nextCrown=0}
    m.life=life
    life.stacks={}
    for i,st in ipairs(m.hazards and m.hazards.smokestacks or {}) do
        local h=Fx.make(m,"Plume",{off=st.off,set={Rise=11500,Spread=150,Size0=230,Size1=3100,Swirl=620,Opacity=.62,FadePow=.95,HeatFall=34,Heat={2.2,2.2,2.2},Erode=.55}})
        if h then h.clock=i*.37 life.stacks[#life.stacks+1]=h end
    end
    if #life.stacks>0 then
        life.cinders=Fx.make(m,"Ember",{off=m.hazards.smokestacks[1].off,set={Rise=5200,Spread=190,Size=15,Swirl=340,Density=.5}})
    end
    life.gulls=Fx.make(m,"Gull",{off=v(-400,-700,9800),set={Ring0=2400,Ring1=8200,Height=5200,Speed=1050,Size=185}})
    life.rain=Fx.make(m,"Rain",{parent=false,hidden=true})
    life.gullT=0
    for i,leg in ipairs(m.legActors or {}) do
        local off=add(m:toWorld(m.loco.legs[i].anklePos),v(0,0,-330))
        life.drains[i]=Fx.make(m,"Fall",{parent=leg.foot,pos=off,hidden=true,
            set={Loop=1,Radius=1180,Fill=.12,Life=1.75,Gravity=980,Out=60,Up=0,Size=74,Grow=1.5,Stretch=.0024,Opacity=.55}})
        life.crowns[i]=Fx.make(m,"Fall",{parent=false,hidden=true,
            set={Loop=0,Stagger=.35,Radius=1250,Fill=.05,Life=Life.CROWN,Gravity=980,Out=980,Up=2350,Drop=120,Size=170,Grow=1.7,Stretch=.0014,Opacity=.7}})
        life.ripples[i]=Fx.make(m,"Ripple",{parent=false,hidden=true,set={Radius=5200,Inner=.21,R0=i*1.7,Opacity=.75}})
    end
    for i=1,2 do
        life.mists[i]=Fx.make(m,"Plume",{parent=false,hidden=true,
            set={Loop=0,Stagger=.25,Density=.5,Rise=950,Spread=1500,Size0=420,Size1=1500,Swirl=160,Opacity=.34,FadePow=1.6,Erode=.7}})
    end
    for _,sys in ipairs(m.dismantle and m.dismantle.systems or {}) do
        local out=sys.spec.coverOff or sys.off
        local at=v(sys.off.X+(out.X-sys.off.X)*.6,sys.off.Y+(out.Y-sys.off.Y)*.6,sys.off.Z+120)
        local smoke=Fx.make(m,"Plume",{off=at,hidden=true,
            set={Rise=5600,Spread=150,Size0=190,Size1=1250,Swirl=300,Opacity=.8,FadePow=1.1,HeatFall=7.5,Heat={5.5,5.5,5.5},Erode=.45,Glow={.35,.12,.02}}})
        local spark=Fx.make(m,"Ember",{off=at,hidden=true,set={Rise=2600,Spread=170,Size=10,Swirl=230,Density=.75}})
        if smoke then life.wounds[#life.wounds+1]={sys=sys,smoke=smoke,spark=spark,heat=0} end
    end
    return life
end

-- Anything loud lifts the flock off the Crown.
function Life.scare(m,amount)
    local life=m.life
    if life then life.scatter=math.min(1.4,math.max(life.scatter,amount or 1)) end
end

-- Throw the sea up around a pad. force 0..1.
function Life.splash(m,wp,force)
    local life=m.life
    if not life or #life.crowns==0 then return end
    life.nextCrown=life.nextCrown%#life.crowns+1
    local i=life.nextCrown
    local sea=v(wp.X,wp.Y,wp.Z+40)
    local crown=life.crowns[i]
    crown:set("Up",1500+1150*force)
    crown:set("Out",620+480*force)
    crown:set("Density",.55+.45*force)
    crown:burst(sea,Life.CROWN,{Pitch=0,Yaw=i*77,Roll=0})
    if life.ripples[i] then life.ripples[i]:burst(add(sea,v(0,0,16)),Life.RIPPLE,{Pitch=0,Yaw=i*61,Roll=0}) end
    local mist=life.mists[(i-1)%math.max(1,#life.mists)+1]
    if mist then mist:burst(sea,5.2) end
end

function Life.reset(m)
    local life=m.life
    if not life then return end
    life.air=nil
    life.scatter,life.effort,life.roof=0,0,0
    for _,set in ipairs({life.crowns,life.mists,life.ripples}) do
        for _,h in pairs(set) do h.left=nil h:show(false) end
    end
    for _,h in pairs(life.drains) do h.wet=0 h:show(false) end
    for _,w in ipairs(life.wounds) do w.heat=0 w.smoke:show(false) if w.spark then w.spark:show(false) end end
end

function Life.clear(m)
    m.life=nil
end

function Life.tick(m,p,pos,dt)
    local life=m.life
    if not life or dt<=0 then return end
    local name=m.atmosphere and m.atmosphere.phase or "hunt"
    local want=Life.AIR[name] or Life.AIR.hunt
    if life.air then mix(life.air,want,1-math.exp(-dt*0.42)) else life.air=copy(want) end
    local air=life.air
    local flash=m.atmosphere and m.atmosphere.flashNow or 0
    if flash>.35 then Life.scare(m,.9) end
    local function lit(h,k)
        local g=1+3.5*flash
        k=k or 1
        h:vec("Shade",air.shade[1]*g*k,air.shade[2]*g*k,air.shade[3]*g*k)
        h:vec("SunCol",air.sun[1]*k,air.sun[2]*k,air.sun[3]*k)
    end
    local function wind(h,k) h:vec("Wind",air.wind[1]*k,air.wind[2]*k,air.wind[3]*k) end
    local function wet(h,k)
        local g=(k or 1)*(1+2.2*flash)
        h:vec("Shade",air.foam[1]*g,air.foam[2]*g,air.foam[3]*g)
        if h.sent.SunCol==nil then h:vec("SunCol",.10,.09,.08) end
    end

    -- Engines: every planted stride and every stagger loads them.
    local loco=m.loco
    local walking=loco.mode=="stride" and (1-(loco.kneel or 0)) or 0
    local dead=(m.stage=="escaped" or m.wake and m.wake<1.4) and 1 or 0
    local over=m.dismantle and m.dismantle.crownExposed and .35 or 0
    local want2=m.wake and clamp((m.wake-1.4)*.5,0,1.2) or clamp(.35+.4*walking*(.6+.4*math.abs(math.sin(loco.phase*math.pi*4)))+over+.5*(loco.load or 0),0,1.3)*(1-dead)
    life.effort=life.effort+(want2-life.effort)*(1-math.exp(-dt*1.6))
    local e=life.effort
    for _,h in ipairs(life.stacks) do
        h:show(e>.03)
        h:run(dt,.055+.035*e)
        lit(h) wind(h,1)
        h:set("Density",clamp(.35+.7*e,0,1))
        h:set("Opacity",.42+.30*e)
        h:vec("Heat",1.2+3.2*e,1.2+3.2*e,1.2+3.2*e)
    end
    if life.cinders then
        life.cinders:show(e>.3)
        life.cinders:run(dt,.16)
        wind(life.cinders,.7)
        life.cinders:set("Density",clamp(e*.55,0,1))
    end

    for _,w in ipairs(life.wounds) do
        local wreck=m.stage=="escaped"
        local on=w.sys.destroyed and (dead==0 or wreck and m:getDeckPoint(w.sys.off).Z>m:toWorld(v(0,0,L.SEABED_Z)).Z+150)
        if on then
            -- Fierce for a few seconds, then a steady oil fire.
            local age=m.time-((m.dismantle.splits or {})[w.sys.id] or m.time)
            w.heat=1+2.2*math.exp(-age*.35)+.25*math.sin(m.time*3.1+w.sys.off.X)
            -- The wreck smoulders on for as long as anyone is there to look.
            if wreck then w.heat=w.heat*(.3+.7*math.exp(-(m.fall and m.fall.wake or 0)*.06)) end
            w.smoke:run(dt,.11) lit(w.smoke,.55) wind(w.smoke,.55)
            w.smoke:vec("Heat",5.5*w.heat,5.5*w.heat,5.5*w.heat)
            w.smoke:vec("Glow",.30*w.heat,.10*w.heat,.015*w.heat)
            if w.spark then w.spark:run(dt,.30) wind(w.spark,.35) end
        end
        w.smoke:show(on)
        if w.spark then w.spark:show(on) end
    end

    -- Feet. The pad carries the sea up with it and sheds it over the step.
    for i,h in pairs(life.drains) do
        local leg=loco.legs[i]
        local lift=leg.footPos.Z-(leg.seabedZ or leg.footPos.Z)
        if leg.swinging and lift>60 then
            if not h.lifted then h.lifted=true h.wet=1 end
            h.wet=h.wet*math.exp(-dt*.42)
        else
            h.lifted=nil
            h.wet=(h.wet or 0)*math.exp(-dt*5)
        end
        if h.wet>.03 then
            h:show(true) h:run(dt,1/1.75) wet(h)
            h:set("Density",clamp(h.wet*1.05,0,1))
            h:set("Drop",math.max(60,lift+230))
        else h:show(false) end
    end
    for _,h in pairs(life.crowns) do if h:age(dt) then wet(h) end end
    for _,h in pairs(life.ripples) do if h:age(dt) then wet(h,.8) end end
    for _,h in pairs(life.mists) do
        if h:age(dt) then
            local f=air.foam
            h:vec("Shade",f[1]*.55,f[2]*.55,f[3]*.55) h:vec("SunCol",air.sun[1]*.5,air.sun[2]*.5,air.sun[3]*.5) wind(h,.22)
        end
    end

    if life.gulls then
        life.scatter=math.max(want.flock,life.scatter-dt*.13)
        local s=life.gulls
        s.sc=(s.sc or 0)+(life.scatter-(s.sc or 0))*(1-math.exp(-dt*1.3))
        -- Startled birds beat faster, so their clock runs faster too.
        life.gullT=life.gullT+dt
        s:set("T",life.gullT)
        s:set("Scatter",s.sc)
        local f=air.foam
        s:vec("Body",f[1]*1.25,f[2]*1.25,f[3]*1.25) s:vec("Tip",f[1]*.16,f[2]*.16,f[3]*.17)
        s:show(true)
    end

    local rain=life.rain
    if rain then
        if m.time>=life.roofAt and pos then
            life.roofAt=m.time+.3
            life.covered=W.hit(p,add(pos,v(0,0,120)),add(pos,v(0,0,9000)))~=nil
            local q=L.worldToLocal(pos,m:getHullFrame())
            life.aboard=math.abs(q.X)<9800 and math.abs(q.Y)<6800 and q.Z>-7500
        end
        life.roof=life.roof+((life.covered and 1 or 0)-life.roof)*(1-math.exp(-dt*5))
        local d=air.rain*(1-life.roof)
        rain:show(d>.02 and pos~=nil)
        if rain.on then
            rain:move(pos)
            rain:vec("Cam",(pos.X/3600)%1,(pos.Y/3600)%1,(pos.Z/2600)%1)
            rain:set("Density",d)
            rain:vec("Slant",air.wind[1]*.17,air.wind[2]*.17,0)
            local g=1+5*flash
            rain:vec("Shade",.30*g,.35*g,.40*g)
        end
    end
end

return Life
