-- Zone 4: the Crown Citadel. Centimetres relative to the dorsal deck (hull
-- roof Z=0, +X fore). Twin switchback bell towers rise from the Zone 3
-- landings (x=+-3300, y=0, z=1500) in the bays between the rib arches
-- (arch faces at |x|=2900 and |x|=4900), then flying bridges cross over the
-- arches onto a summit belfry deck capping the Crown kit
-- (crown footprint x -2815..2015, y +-2205, top <= 6344).
-- Every piece rides the hull root through native attachments: zero movers.
-- Everything drawn is solid. Only flat paint is not.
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
Z.BUDGET=74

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
            local mat=i==#Z.PADS and "cementMoss" or "deck"
            route.pads[i]=slab(put,xc,y,top,padW,700,mat,"z4_pad"..i..suffix)
        end
        route.flights={}
        for i=1,#Z.PADS-1 do
            local lo,hi=Z.PADS[i],Z.PADS[i+1]
            local up=(i%2==1) and 1 or -1          -- +1 rises toward +y
            local x=(i%2==1) and xo or xi
            local mid=(lo+hi)/2-(T/2)*math.cos(math.rad(theta))
            route.flights[i]=put(v(x,0,mid),v(flightLen,w-4,T),"grate",
                "z4_flight"..i..suffix,{Yaw=90,Pitch=up*theta,Roll=0})
        end
        -- Flying bridge from the top pad over the rib arch onto the belfry.
        local inner=s*3100
        local edge=s==1 and (S.x+S.sx/2-50) or (S.x-S.sx/2+50)
        local bx,blen=(inner+edge)/2,math.abs(inner-edge)
        local by=-Z.PAD_Y
        -- A hair lower and thinner than the slabs it runs into: shared planes flicker.
        route.bridge=put(v(bx,by,sTop-T/2),v(blen,600,T-3),"deck","z4_bridge"..suffix)
        -- Rails stop short of the pad so the top flight lands unobstructed.
        local rx,rlen=(s*3000+edge)/2,math.abs(s*3000-edge)
        for _,k in ipairs({-1,1}) do
            put(v(rx,by+k*280,sTop+55),v(rlen,40,110),"metalBlack","z4_rail"..suffix..k)
        end
        -- Sculpted brutalist Metal-Garden Citadel Bell Tower superstructure (1 hero BP per side,
        -- replacing 15 raw cube-frame pillars/lintels; switchback interior remains 100% clear).
        if m.spawnPart then
            local hp,hr=m:getHullFrame()
            local tOff=v(s*3900,0,0)
            local tRot=s==-1 and {Pitch=0,Yaw=180,Roll=0} or nil
            local tWp=L.localToWorld(tOff,hp,hr)
            local tWr=tRot and L.composeRot(hr,tRot) or hr
            local tower=m.spawnPart("tower",tWp,tWr,v(2200,4800,8200),"cement")
            m:attachToHull(tower,tOff,tRot)
            m:registerActor(tower,"z4_tower"..suffix,true,tOff,tRot)
            route.tower=tower
            zone.count=zone.count+1
        end
        lamp(v(xc,0,Z.PADS[3]+600),4200,11500)
    end

    -- Summit brutalist concrete belfry deck over the Crown, crowned by the sculpted
    -- gothic-industrial SummitBelfry hero mesh (coffered skirt, 4 flying-buttress piers,
    -- octagonal cast-iron lantern ring, and soaring mausoleum spire).
    zone.summit=slab(put,S.x,S.y,sTop,S.sx,S.sy,"cementLight","summit")
    if m.spawnPart then
        local hp,hr=m:getHullFrame()
        local bOff=v(S.x,S.y,sTop)
        local bWp=L.localToWorld(bOff,hp,hr)
        zone.spire=m.spawnPart("belfry",bWp,hr,v(2500,2900,4200),"cement")
        m:attachToHull(zone.spire,bOff,nil)
        m:registerActor(zone.spire,"z4_belfry",true,bOff)
        -- The bell and its clapper are cast into this mesh. A hit on the bronze is a hit on the bell.
        m:alias(zone.spire,function(q) return q.Z>1800 and q.Z<3240 and q.X*q.X+q.Y*q.Y<860^2 end,function() return zone.summitBell end)
        zone.count=zone.count+1
    end
    zone.summitLamp=lamp(v(S.x,S.y,sTop+1350),5600,14000)

    -- The casting ends 18.35 m above the dais. Hang a jointed striker
    -- from its bronze boss. Its visible steel drum owns the shot collision.
    local function target(z,d,h,mat,hidden)
        local a=put(v(S.x,S.y,sTop+z),v(d,d,h),mat,"summit_bell",nil,true)
        local info=m.tracked[a:GetAddress()]
        info.kind="summit_bell"
        info.hp,info.maxHp=1,1
        if hidden then a:SetActorHiddenInGame(true) end
        return a
    end
    zone.summitBell=target(1450,352,300,"metalBeam")
    zone.bow=target(2200,1540,128,"iron",true)
    zone.waist=target(2700,850,860,"iron",true)
    zone.collars={}
    local function collar(z,d,h,mat,fitting)
        local a=put(v(S.x,S.y,sTop+z),v(d,d,h),mat,nil,nil,true,fitting)
        table.insert(zone.collars,a)
        a:K2_AttachToActor(zone.summitBell,FName("None"),1,1,1,false)
    end
    collar(1740,94,320,"iron")
    collar(1570,376,44,"iron")
    collar(1330,376,44,"iron")
    collar(1450,356,120,"yellow","StrikeDogs")
    zone.readyBand=zone.collars[#zone.collars]
    if m.dressBronze then
        m.dressBronze(zone.summitBell)
        m.dressBronze(zone.collars[2])
        m.dressBronze(zone.collars[3])
    end

    assert(zone.count<=Z.BUDGET,"Zone 4 over actor budget: "..zone.count)
    m.zone4=zone
    return zone
end

return Z
