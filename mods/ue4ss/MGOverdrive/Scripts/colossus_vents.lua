-- The Scrape: quay steam vents. A duct runs under three deck lids. The boiler
-- hammer travels along it toward the player: each lid starts to rattle and leak
-- in turn, then they blow in the same order. The open lid is the warning, the
-- column standing on it is the hit volume, and a shut lid is always safe.
local W=require("world")
local L=require("colossus_loco")
local Threat=require("colossus_threat")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Vents={}

Vents.LIDS={650,1200,1750}      -- lane X. Y is shared
Vents.Y=2630
Vents.SIZE=v(360,560,12)
Vents.DECK=350
Vents.HEIGHT=780
Vents.TRAVEL=0.35               -- rattle passes from lid to lid
Vents.WARN=1.6                  -- first lid blows here
Vents.GAP=0.55                  -- then one lid at a time
Vents.BLAST=0.8
Vents.SHUT=0.45
Vents.COOLDOWN=7.5
Vents.DAMAGE=18                 -- once per lid

local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function lane(pg,a) return v(pg.side*a.X,pg.side*a.Y,a.Z) end

function Vents.build(m,p,s,tag,keep,fixed,countActor)
    local pg={id="purge"..tag,side=s,off=v(s*Vents.LIDS[2],s*Vents.Y,362),lids={}}
    -- Dark duct, seen between the lids and down the open ones.
    countActor(fixed(v(s*Vents.LIDS[2],s*Vents.Y,350),v(1500,520,4),"metalBlack"))
    for i,x in ipairs(Vents.LIDS) do
        local off=v(s*x,s*Vents.Y,Vents.DECK+7)
        pg.lids[i]={x=x,off=off,angle=0,actor=countActor(fixed(off,Vents.SIZE,"metalAged",nil,nil,false,"SteamDoor"))}
    end
    -- Boiler light from down the duct. It follows the pressure and lights the steam.
    local hp,hr=m:getHullFrame()
    pg.fire=countActor(keep(W.lamp(p,L.localToWorld(v(pg.off.X,pg.off.Y,430),hp,hr),{R=1,G=0.42,B=0.12,A=1},1100,0)))
    local bulb=W.valid(pg.fire) and pg.fire.PointLightComponent
    if W.valid(bulb) and bulb.SetSpecularScale then bulb:SetSpecularScale(0) end
    if W.valid(bulb) and bulb.SetVolumetricScatteringIntensity then bulb:SetVolumetricScatteringIntensity(0.25) end
    if W.valid(pg.fire) and pg.fire.K2_AttachToActor then
        pg.fire:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    end
    Vents.reset(pg)
    return pg
end

local function burn(pg,lid,height,power,out)
    local c=W.valid(pg.fire) and pg.fire.PointLightComponent
    if not W.valid(c) then return end
    if lid and c.K2_SetRelativeLocation then
        c:K2_SetRelativeLocation(add(lid.off,v(0,pg.side*(out or 0),height)),false,{},true)
    end
    if power~=pg.power then pg.power=power c:SetIntensity(power) end
end

-- Particles stay in the air while the ship walks on, so aim ahead of the lid.
local function jet(m,p,pg,off,key,scale,rate)
    W.jet(p,key,add(m:getDeckPoint(off),pg.drift or v(0,0,0),0.22),scale,rate)
end

-- A lid is solid while it lies or hangs still. One that is knocking or swinging must
-- not shove whoever stands on it: the steam is the attack, not the steel.
local function solid(lid,on)
    if lid.solid==on then return end
    lid.solid=on
    if W.valid(lid.actor) and lid.actor.SetActorEnableCollision then lid.actor:SetActorEnableCollision(on) end
end

local function hush(pg,landed)
    local w=pg.tell
    if not w then return end
    pg.tell=nil
    if landed then Threat.land(w) else w.over=true end
end

function Vents.reset(pg)
    hush(pg)
    pg.lastDeck,pg.drift=nil,nil
    burn(pg,nil,0,0)
    pg.phase="idle"
    pg.age=pg.side==1 and 1.5 or 6.5
    pg.order={1,2,3}
    for _,lid in ipairs(pg.lids) do
        lid.angle,lid.struck,lid.fxAt,lid.crew,lid.blown=0,false,0,0,false
        Vents.pose(pg,lid)
        solid(lid,true)
    end
end

-- Lids hinge along the wall, so an open one never hides its own column.
function Vents.pose(pg,lid)
    local c=W.valid(lid.actor) and lid.actor.StaticMeshComponent
    if not c or not c.K2_SetRelativeLocation then return end
    local a,half=math.rad(lid.angle),Vents.SIZE.Y/2
    c:K2_SetRelativeLocation(add(lid.off,v(0,-pg.side*half*(1-math.cos(a)),half*math.sin(a))),false,{},true)
    c:K2_SetRelativeRotation({Pitch=0,Yaw=0,Roll=-pg.side*lid.angle},false,{},true)
end

function Vents.near(pg,q)
    if not q then return false end
    local a=lane(pg,q)
    return a.X>100 and a.X<2300 and a.Y>2100 and a.Y<3300 and a.Z>250 and a.Z<1100
end

-- Height of the live column on a lid, or 0.
function Vents.column(age,i)
    local t=age-(Vents.WARN+(i-1)*Vents.GAP)
    if t<0.12 or t>=Vents.BLAST then return 0 end -- the plume needs this long to stand up
    return Vents.HEIGHT*math.min(1,0.3+(t-0.12)/0.16)
end

-- q is the capsule centre in lane space.
function Vents.scalds(lid,height,q)
    local feet=q.Z-90-Vents.DECK
    return height>0 and feet<height and feet>-60
        and math.abs(q.X-lid.x)<Vents.SIZE.X/2+30 and math.abs(q.Y-Vents.Y)<Vents.SIZE.Y/2+30
end

function Vents.cancel(pg)
    hush(pg)
    if pg.phase=="telegraph" or pg.phase=="purge" then pg.phase,pg.age="idle",0 end
end

local function settle(pg,lid,target,dt,rate)
    local angle=lid.angle+(target-lid.angle)*(1-math.exp(-dt*rate))
    if math.abs(angle-target)<0.05 then angle=target end
    solid(lid,angle==target and target<90)
    if angle~=lid.angle then lid.angle=angle Vents.pose(pg,lid) end
end

function Vents.tick(m,p,pg,pos,q,dt,ruptured,claim,hurt,H)
    if ruptured then
        -- The boiler is gone. Lids hang open over a harmless wisp.
        pg.phase="ruptured"
        hush(pg)
        burn(pg,nil,0,0)
        for i,lid in ipairs(pg.lids) do
            settle(pg,lid,62+9*i,dt,5)
            if m.time>=lid.fxAt then
                lid.fxAt=m.time+1.5
                W.vfx(p,"vapor",m:getDeckPoint(add(lid.off,v(0,0,20))),0.6)
            end
        end
        return
    end
    pg.age=pg.age+dt
    local deck=m:getDeckPoint(pg.off)
    if pg.lastDeck and dt>0 then
        pg.drift=add(v(0,0,0),add(deck,pg.lastDeck,-1),1/dt)
        if len(pg.drift)>2500 then pg.drift=nil end
    end
    pg.lastDeck=deck
    if pg.phase=="idle" then
        for _,lid in ipairs(pg.lids) do settle(pg,lid,0,dt,9) end
        burn(pg,nil,0,0)
        if pg.age>=Vents.COOLDOWN*(pg.lull or 1) and Vents.near(pg,q) and claim(m,"steam",pg) then
            pg.phase,pg.age="telegraph",0
            pg.order=lane(pg,q).X>Vents.LIDS[2] and {1,2,3} or {3,2,1}
            for _,lid in ipairs(pg.lids) do lid.struck,lid.blown,lid.fxAt,lid.crew=false,false,0,0 end
            local lid=pg.lids[pg.order[1]]
            local first=m:getDeckPoint(lid.off)
            local clock=dt>0 and (m.stepDt or dt)/dt or 1
            pg.tell=Threat.warn(m,{kind="steam",answer="move",radius=320,power=.4,lands=Vents.WARN*clock,
                at=function() return m:getDeckPoint(lid.off) end})
            W.fxAt(p,"steamValve",first,0.62,0.9,"purge_valve_"..pg.id)
            if m.announce then m:announce("STEAM IN THE DUCT — OFF THE LIDS",1.8) end
        end
        return
    end
    if pg.phase=="telegraph" and pg.age>=Vents.WARN then pg.phase="purge" end
    local lit=false
    for i,id in ipairs(pg.order) do
        local lid=pg.lids[id]
        local wp=m:getDeckPoint(lid.off)
        local rattle=pg.age-(i-1)*Vents.TRAVEL
        local blow=pg.age-(Vents.WARN+(i-1)*Vents.GAP)
        if blow<0 then
            if rattle>=0 then
                -- Pressure lifts the lid a little further on every knock.
                local u=clamp(rattle/(Vents.WARN+(i-1)*(Vents.GAP-Vents.TRAVEL)),0,1)
                lid.angle=(2+9*u*u)*math.abs(math.sin(rattle*(13+9*u)))
                Vents.pose(pg,lid)
                solid(lid,false)
                if not lit then lit=true burn(pg,lid,25,1500*u*lid.angle,Vents.SIZE.Y/2+30) end
                if m.time>=lid.fxAt then
                    lid.fxAt=m.time+0.3-0.12*u
                    jet(m,p,pg,add(lid.off,v(0,pg.side*Vents.SIZE.Y/2,8)),"vapor",0.35+0.5*u,3)
                    W.fxAt(p,"ring",wp,0.5+0.3*u,0.25+0.45*u,"purge_knock_"..pg.id..id,0.14)
                end
            end
        elseif blow<Vents.BLAST then
            if not lid.blown then
                lid.blown=true
                hush(pg,true)
                lid.fxAt=0
                W.vfx(p,"sparks",wp,1.2)
                W.fxAt(p,"impactLarge",wp,1.15,0.75,"purge_lid_"..pg.id..id)
                W.fxAt(p,"blast",wp,0.62,0.7,"purge_go_"..pg.id..id)
                W.fxAt(p,"hiss",wp,0.58,0.9,"purge_hiss_"..pg.id..id)
            end
            settle(pg,lid,102,dt,24)
            local height=Vents.column(pg.age,i)
            if m.time>=lid.fxAt then
                lid.fxAt=m.time+0.13
                -- Rows up to the top of the live column.
                for row=0,2 do
                    local k=row%2==0 and 1 or -1
                    jet(m,p,pg,add(lid.off,v(0,k*110,10+Vents.HEIGHT*0.33*row)),"vapor",0.85,6)
                end
                jet(m,p,pg,add(lid.off,v(0,0,height*0.2)),"plume",0.7,6)
            end
            lit=true
            burn(pg,lid,120+height*0.25,70000*(1-0.55*blow/Vents.BLAST))
            if lid.crew<2 and blow>=lid.crew*0.35 then
                lid.crew=lid.crew+1
                H.strikeDefenders(p,m,add(wp,v(0,0,220)),320,680,170,980,"steam_purge")
            end
            if q and not lid.struck and Vents.scalds(lid,height,lane(pg,q)) then
                lid.struck=true
                hurt(p,m,pos,wp,Vents.DAMAGE,add(v(0,0,680),unit(v(pos.X-wp.X,pos.Y-wp.Y,0)),520))
            end
        else
            settle(pg,lid,0,dt,9)
        end
    end
    if not lit then burn(pg,nil,0,0) end
    if pg.age>=Vents.WARN+2*Vents.GAP+Vents.BLAST+Vents.SHUT then pg.phase,pg.age="idle",0 end
end

return Vents
