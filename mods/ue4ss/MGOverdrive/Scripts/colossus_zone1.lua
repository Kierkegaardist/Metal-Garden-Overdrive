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
    -- Four parallel hangers: the bridge swings sideways and stays level.
    local a=math.rad(3.1*math.sin(t*1.35+side*1.2))
    local offset=v(0,side*1900-1400*math.sin(a),-2650-1400*math.cos(a))
    return L.localToWorld(offset,hp,hr),side<0 and L.composeRot(hr,{Pitch=0,Yaw=180,Roll=0}) or hr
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
        local function base(name,size,mat,lift,meshKey)
            local pos,rot=frame({side=s,lift=lift},0,hp,hr)
            local a=(meshKey and m.spawnPart) and m.spawnPart(meshKey,pos,rot,size,mat,true)
                or keep(W.box(p,pos,size,mat,true,false,rot))
            m:registerActor(a,name..suffix,false)
            local part=m.tracked[a:GetAddress()]
            part.side,part.lift,part.z=s,lift,pos.Z
            table.insert(zone.movers,part)
            route[name]=part
            return a,pos,rot
        end
        local bridge,bp,br=base("bridge",v(6000,760,90),"grate",false,"bridgeMesh")
        local lift,lp,lr=base("hoist",v(1160,1040,90),"deck",true,"hoistMesh")
        -- One line to follow: hoist, bridge, stair, turbine hall, steam shaft. The deck
        -- across the keel joins both bridges and carries the ash lift (colossus_shafts).
        local turn=s<0 and {Pitch=0,Yaw=180,Roll=0} or nil
        local function piece(key,off,size,name)
            local a=m.spawnPart(key,L.localToWorld(off,hp,hr),turn and L.composeRot(hr,turn) or hr,size,"grate",true)
            m:attachToHull(a,off,turn)
            m:registerActor(a,name..suffix,true,off,turn)
            return a
        end
        route.cross=piece("keelCross",v(s*2190,0,-4050),v(1330,2790,90),"cross")
        route.stair=piece("keelStair",v(-s*2600,s*3966,-3352),v(700,2900,90),"stair")
        -- Sculpted beveled steel-and-concrete bottom-entry ore chute (replaces raw stretched coaming planks & sticks!).
        local cOff=v(s*5340,s*1900,-5810)
        local cTilt={Pitch=-s*13,Yaw=0,Roll=0}
        local ramp
        if m.spawnPart then
            local cp=L.localToWorld(cOff,hp,hr)
            local cr=L.composeRot(hr,cTilt)
            ramp=m.spawnPart("oreChute",cp,cr,v(2280,1080,94),"deck",true)
            m:attachToHull(ramp,cOff,cTilt)
            m:registerActor(ramp,"chute"..suffix,true,cOff,cTilt)
        else
            local rp,rr
            ramp,rp,rr=fixed(cOff,v(2280,1080,94),"deck","chute"..suffix,cTilt)
            for _,k in ipairs({-1,1}) do
                linked(ramp,rp,rr,v(0,k*500,140),v(2280,86,275),"metalBlack","coaming"..suffix..k)
            end
        end
        route.chute=ramp
        -- Fore and aft service stirrups swing with the full 3D bell transform.
        local hinge=m:toWorld(m.loco.bellHinge)
        local stirrup,sp,sr=linked(m.bellActor,hinge,m.loco.bellRot,v(s*1080,0,-1960),
            v(740,1060,90),"grate","stirrup"..suffix)
        route.stirrup=stirrup
        linked(stirrup,sp,sr,v(s*370,0,0),v(18,180,18),"oxide")
        local light=keep(W.lamp(p,L.localToWorld(v(s*2480,0,-3150),hp,hr),{R=1.0,G=0.34,B=0.04,A=1},3200,14500))
        light:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    end
    zone.bridge,zone.hoist=zone.routes[1].bridge,zone.routes[1].hoist
end

return Z
