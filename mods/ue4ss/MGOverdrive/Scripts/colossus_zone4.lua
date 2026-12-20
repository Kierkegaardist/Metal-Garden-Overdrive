-- Zone 4: the Crown Citadel. Centimetres relative to the dorsal deck (hull
-- roof Z=0, +X fore). Twin switchback bell towers rise from the Zone 3
-- landings (x=+-3300, y=0, z=1500) in the bays between the rib arches
-- (arch faces at |x|=2900 and |x|=4900), then flying bridges cross over the
-- arches onto a summit belfry deck capping the Crown kit
-- (crown footprint x -2815..2015, y +-2205, top <= 6344).
-- Every piece rides the hull root through native attachments: zero movers.
-- Roleless pieces are decor without collision; walkable pieces carry a role.
local W=require("world")
local L=require("colossus_loco")
local v=W.v
local Z={}

Z.LANDING_Z=1500
Z.SUMMIT_Z=6800
-- Pad tops, bottom to top. Four flights of 1325 cm over 2800 cm (25.3 deg).
Z.PADS={1500,2825,4150,5475,6800}
Z.PAD_Y=1750       -- pads alternate between y=-1750 and y=+1750
Z.RUN=2800         -- horizontal run of each flight (y -1400..+1400)
Z.LANES={inner=3450,outer=4350,width=800}
Z.SUMMIT={x=-400,y=-700,sx=2400,sy=2800}
Z.BUDGET=70

local T=90         -- walk slab thickness

-- Walk slab whose top surface sits at height top.
local function slab(fixed,x,y,top,sx,sy,mat,role)
    return fixed(v(x,y,top-T/2),v(sx,sy,T),mat,role)
end

function Z.build(m,p,keep,fixed)
    local zone={routes={},count=0}
    local function put(...)
        local a,pos,rot=fixed(...)
        zone.count=zone.count+1
        return a,pos,rot
    end
    local function lamp(off,radius,intensity)
        local hp,hr=m:getHullFrame()
        local l=keep(W.lamp(p,L.localToWorld(off,hp,hr),true,radius,intensity))
        l:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
        zone.count=zone.count+1
        return l
    end
    local theta=math.deg(math.atan(Z.PADS[2]-Z.PADS[1],Z.RUN))
    local flightLen=math.sqrt(Z.RUN^2+(Z.PADS[2]-Z.PADS[1])^2)+30
    local S=Z.SUMMIT
    local sTop=Z.SUMMIT_Z

    for _,s in ipairs({1,-1}) do
        local suffix=s==1 and "_fore" or "_aft"
        local route={}
        zone.routes[s]=route
        local xi,xo=s*Z.LANES.inner,s*Z.LANES.outer
        local xc,padW=s*3900,1700
        local w=Z.LANES.width
        -- Entry nave: the inner lane continues the Zone 3 landing aft to pad A.
        route.entry=put(v(xi,-1075,Z.LANDING_Z-T/2),v(w,650,T),"grate","z4_entry"..suffix)
        -- Pads alternate ends; flights alternate lanes so each sits above the
        -- one two steps below with 2650 cm of headroom.
        route.pads={}
        for i,top in ipairs(Z.PADS) do
            local y=(i%2==1) and -Z.PAD_Y or Z.PAD_Y
            local mat=i==#Z.PADS and "yellow" or "deck"
            route.pads[i]=slab(put,xc,y,top,padW,700,mat,"z4_pad"..i..suffix)
        end
        route.flights={}
        for i=1,#Z.PADS-1 do
            local lo,hi=Z.PADS[i],Z.PADS[i+1]
            local up=(i%2==1) and 1 or -1          -- +1 rises toward +y
            local x=(i%2==1) and xo or xi
            local mid=(lo+hi)/2-(T/2)*math.cos(math.rad(theta))
            route.flights[i]=put(v(x,0,mid),v(flightLen,w,T),"grate",
                "z4_flight"..i..suffix,{Yaw=90,Pitch=up*theta,Roll=0})
        end
        -- Flying bridge from the top pad over the rib arch onto the belfry.
        local inner=s*3100
        local edge=s==1 and (S.x+S.sx/2-50) or (S.x-S.sx/2+50)
        local bx,blen=(inner+edge)/2,math.abs(inner-edge)
        local by=-Z.PAD_Y
        route.bridge=put(v(bx,by,sTop-T/2),v(blen,600,T),"deck","z4_bridge"..suffix)
        -- Rails stop short of the pad so the top flight lands unobstructed.
        local rx,rlen=(s*3000+edge)/2,math.abs(s*3000-edge)
        for _,k in ipairs({-1,1}) do
            put(v(rx,by+k*280,sTop+55),v(rlen,40,110),"iron","z4_rail"..suffix..k)
        end
        -- Tower frame: four iron piers from the roof to 86 m, amber finials on
        -- the outboard pair, a lancet gable and a diamond rose on the outer face.
        for _,px in ipairs({s*3000,s*4800}) do
            for _,py in ipairs({-2160,2160}) do
                put(v(px,py,4300),v(180,180,8600),"iron")
                -- Stepped steel casings leave the centre open to the reactor.
                put(v(px,py+(py<0 and -165 or 165),4550),v(365,420,4100),"hullLight")
                if math.abs(px)>4000 then
                    put(v(px,py,8720),v(200,200,200),"amber",nil,{Pitch=45,Yaw=0,Roll=45})
                end
            end
        end
        local gable=math.deg(math.atan(1200,2160))
        local glen=math.sqrt(2160^2+1200^2)
        for _,k in ipairs({-1,1}) do
            put(v(s*4800,k*1080,8600),v(glen,90,90),"iron",nil,{Yaw=90,Pitch=-k*gable,Roll=0})
        end
        put(v(s*4900,0,4240),v(240,1660,5040),"hullLight")
        put(v(s*5030,0,4800),v(30,610,610),"amber",nil,{Pitch=0,Yaw=0,Roll=45})
        lamp(v(xc,0,Z.PADS[3]+600),3800,9000)
    end

    -- Summit belfry deck over the Crown, framed by four pinnacles, an engine
    -- spire and a crossed amber halo that reads from across the bay.
    zone.summit=slab(put,S.x,S.y,sTop,S.sx,S.sy,"yellow","summit")
    put(v(S.x,S.y,sTop-T-30),v(S.sx+40,S.sy+40,60),"stripes")
    local hx,hy=S.sx/2-100,S.sy/2-100
    for _,dx in ipairs({-1,1}) do
        for _,dy in ipairs({-1,1}) do
            put(v(S.x+dx*hx,S.y+dy*hy,sTop+1100),v(160,160,2200),"iron","z4_pinnacle")
        end
    end
    zone.spire=put(v(S.x,S.y,sTop+1200),v(400,400,2400),"iron","z4_spire",{Pitch=0,Yaw=45,Roll=0})
    put(v(S.x,S.y,sTop+800),v(700,700,120),"amber",nil,{Pitch=0,Yaw=45,Roll=0})
    local diag=math.sqrt((2*hx)^2+(2*hy)^2)
    local ang=math.deg(math.atan(2*hy,2*hx))
    for _,k in ipairs({-1,1}) do
        put(v(S.x,S.y,sTop+2200),v(diag,30,30),"amber",nil,{Pitch=0,Yaw=k*ang,Roll=0})
    end
    lamp(v(S.x,S.y,sTop+1400),5000,12000)

    assert(zone.count<=Z.BUDGET,"Zone 4 over actor budget: "..zone.count)
    m.zone4=zone
    return zone
end

return Z
