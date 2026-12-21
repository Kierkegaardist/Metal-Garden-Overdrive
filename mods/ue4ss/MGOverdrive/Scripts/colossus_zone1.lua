-- Zone 1. Centimetres relative to the dorsal deck. Only four new moving
-- bases cross the Lua/UE boundary per frame. Trim rides native attachments.
local W=require("world")
local L=require("colossus_loco")
local v=W.v
local Z={}

-- Opposing counterweights, two seconds at each stop and four in transit.
function Z.height(time,side)
    local phase=(time+(side<0 and 6 or 0))%12
    local u=math.max(0,math.min(1,(math.min(phase,12-phase)-1)/4))
    return -5550+1500*u*u*(3-2*u)
end

local function frame(part,t,hp,hr)
    local side=part.side
    if part.lift then
        return L.localToWorld(v(side*3600,side*1900,Z.height(t,side)),hp,hr),hr
    end
    local roll=3.1*math.sin(t*1.35+side*1.2)
    local a=math.rad(roll)
    local offset=v(0,side*1900-1400*math.sin(a),-2650-1400*math.cos(a))
    return L.localToWorld(offset,hp,hr),L.composeRot(hr,{Roll=roll})
end

function Z.move(m,hp,hr,teleport,place)
    for _,part in ipairs(m.zone.movers) do
        local pos,rot=frame(part,m.time,hp,hr)
        part.rise=not teleport and m.stepDt>0 and (pos.Z-part.z)/m.stepDt or 0
        part.z=pos.Z
        place(part.actor,pos,rot,teleport)
    end
    return #m.zone.movers
end

function Z.build(m,p,keep,fixed,linked)
    local hp,hr=m:getHullFrame()
    local zone={movers={},routes={}}
    m.zone=zone
    for _,s in ipairs({1,-1}) do
        local suffix=s==1 and "_fore" or "_aft"
        local route={}
        zone.routes[s]=route
        local function base(name,size,mat,lift)
            local pos,rot=frame({side=s,lift=lift},0,hp,hr)
            local a=keep(W.box(p,pos,size,mat,true,false,rot))
            m:registerActor(a,name..suffix,false)
            local part=m.tracked[a:GetAddress()]
            part.side,part.lift,part.z=s,lift,pos.Z
            table.insert(zone.movers,part)
            route[name]=part
            return a,pos,rot
        end
        local bridge,bp,br=base("bridge",v(6000,760,90),"grate",false)
        local lift,lp,lr=base("hoist",v(1160,1040,90),"deck",true)
        -- Transverse transfers clear the bell's sweep. Opposite each car a
        -- stepped outer landing leads back up to the leg galleries.
        route.cross=fixed(v(s*2190,0,-4050),v(1330,3510,90),"deck","cross"..suffix)
        route.exit=fixed(v(-s*3290,s*2910,-3400),v(1060,1250,95),"grate","exit"..suffix)
        -- A switchback over the bridge end climbs the 6.5 m step to the
        -- boiler door. Keep the keel gap alongside the cross open for casts.
        fixed(v(-s*2520,s*1910,-3725),v(1460,640,86),"grate","incline"..suffix,{Pitch=-s*26.565})
        fixed(v(-s*3400,s*1910,-3400),v(520,780,95),"deck","turn"..suffix)
        fixed(v(-s*3290,s*3370,-2160),v(116,116,2480),"iron")
        fixed(v(-s*3290,s*2910,-3450),v(1080,1270,65),"stripes")
        fixed(v(-s*3290,s*2278,-3400),v(220,18,16),"amber")
        -- Diegetic underbelly ascent chevrons guiding players from suspended bridges onto both boiler switchbacks.
        fixed(v(-s*1920,s*1910,-3940),v(260,24,18),"amber")
        fixed(v(-s*2960,s*1910,-3560),v(24,220,18),"amber")
        -- Recessed chevrons and furnace strips mark the crossovers from below.
        for _,k in ipairs({-1,1}) do
            fixed(v(s*2190,k*915,-4110),v(870,205,105),"stripes")
            fixed(v(s*2190+s*670,k*915,-4110),v(18,120,24),"amber")
        end
        -- Bottom-entry ore trough. The inboard lip meets the low stop.
        local ramp,rp,rr=fixed(v(s*5340,s*1900,-5810),v(2280,1080,94),"deck","chute"..suffix,{Pitch=-s*13})
        route.chute=ramp
        for _,k in ipairs({-1,1}) do
            linked(ramp,rp,rr,v(0,k*500,140),v(2280,80,265),"iron","coaming"..suffix..k)
            fixed(v(s*5940,s*1900+k*500,-4260),v(44,44,3380),"iron")
            linked(bridge,bp,br,v(0,k*363,-43),v(6000,45,135),"iron")
            linked(lift,lp,lr,v(0,k*475,1890),v(24,24,3800),"cable")
            linked(lift,lp,lr,v(k*565,0,0),v(32,1010,95),"stripes")
            for _,x in ipairs({-2340,2340}) do
                linked(bridge,bp,br,v(x,k*350,870),v(18,18,1740),"cable")
            end
        end
        linked(ramp,rp,rr,v(s*1138,0,0),v(18,220,24),"amber")
        linked(lift,lp,lr,v(0,s*522,0),v(220,16,20),"amber")
        -- Fore and aft service stirrups swing with the full 3D bell transform.
        local hinge=m:toWorld(m.loco.bellHinge)
        local stirrup,sp,sr=linked(m.bellActor,hinge,m.loco.bellRot,v(s*1080,0,-1960),
            v(740,1060,90),"grate","stirrup"..suffix)
        route.stirrup=stirrup
        linked(stirrup,sp,sr,v(s*370,0,0),v(18,240,20),"amber")
        local light=keep(W.lamp(p,L.localToWorld(v(s*2480,0,-3150),hp,hr),s==1,3200,34000))
        light:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    end
    zone.bridge,zone.hoist=zone.routes[1].bridge,zone.routes[1].hoist
end

return Z
