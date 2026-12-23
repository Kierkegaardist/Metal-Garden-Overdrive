local W=require("world")
local stack=require("course")
local Records=require("records")
local v=W.v
local F={}
local liftBackend=nil -- opt-in Stack workshop: "native", "mesh" or "blueprint"
function F.prepare(s)
    if s.arena and s.arena.preload then
        s.arenaPending=true
        ExecuteInGameThread(function()
            local ok,err=pcall(s.arena.preload,s)
            if not ok then print("[OD] arena preload error ",err,"\n") end
            s.arenaPending=false
        end)
    end
    if not s.arena and liftBackend then
        s.liftPending=true
        ExecuteInGameThread(function()
            local ok,result=pcall(function() return require("lift").prepare(liftBackend) end)
            if not ok then print("[OD] lift unavailable ",result,"\n") s.liftFailed=true end
            s.liftPending=false
        end)
    end
end
local base=v(0,0,32000)
F.origin=base
local function point(a) return W.add(base,v(a[1],a[2],a[3])) end
local function warp(p,f,pos,rot)
    f.warps=(f.warps or 0)+1
    p.CharacterMovement:StopMovementImmediately()
    p:K2_SetActorLocation(pos,false,{},true)
    p.Controller:SetControlRotation(rot)
    p.CharacterMovement:SetMovementMode(3,0)
end
function F.yaw(i,layout)
    layout=layout or stack
    local c=layout.checkpoints[i]
    if c[4] then return c[4] end
    if i==1 then return 0 end
    local n=layout.checkpoints[i+1] or layout.checkpoints[1]
    return math.deg(math.atan(n[2]-c[2],n[1]-c[1]))
end
function F.reset(p,f,cycle)
    if f.machine then f.machine:reset(cycle) end
    if f.lift then f.lift:reset() end
    if f.index==1 then f.runTime=0 f.finished=false f.lastRecord=nil end
    f.safe,f.unsupported=nil,nil
    local pos=point(f.layout.checkpoints[f.index])
    warp(p,f,W.add(pos,v(0,0,p.CapsuleComponent:GetScaledCapsuleHalfHeight()+6)),{Pitch=f.layout.pitch or 0,Yaw=F.yaw(f.index,f.layout),Roll=0})
end
function F.clear(f)
    if f.machine then f.machine:clear() f.machine=nil end
    if f.lift then f.lift:destroy() f.lift=nil end
    for _,actor in ipairs(f.actors) do W.destroy(actor) end
end

-- Trim pieces for one block, as {offset, size, material, solid}. Pure, so tests can count actors.
-- Amber = stand/run here, white = clearance or takeoff (see course.lua).
function F.trims(b)
    local x,y,z,tag=b[4],b[5],b[6],b.tag
    local out={}
    local function add(o,s,mat,solid) out[#out+1]={v(o[1],o[2],o[3]),v(s[1],s[2],s[3]),mat,solid or false} end
    local flat=z<math.min(x,y)
    if tag=="slide" then
        add({-x/2,0,-z/2+5},{8,y-120,10},"white")           -- light the leading edge only
        add({0,0,z/2-20},{x+6,y+6,14},"amber")
    elseif tag=="vault" then
        add({-x/2,0,z/2},{12,y+4,6},"amber")                -- cap: run straight over
    elseif tag=="lip" then
        add({0,0,z/2-14},{x+8,y+8,20},"white")              -- the plant edge, 4 below the top
        add({0,0,z/2-60},{x+6,y+6,10},"amber")
    elseif tag=="kick" then
        add({0,0,z/2-48},{x+5,y+5,16},"white")
        local n=math.max(2,math.floor(math.max(x,y)/400))
        for i=0,n do
            local t=-0.5+i/n
            if x>=y then add({t*(x-40),0,0},{16,y+6,z-120},"amber")
            else add({0,t*(y-40),0},{x+6,16,z-120},"amber") end
        end
    elseif tag=="beam" then
        return out
    elseif tag=="dash" then
        add({0,0,z/2-18},{x+3,y+3,6},"amber")
        add({0,0,z/2-40},{x+10,y+10,10},"white")            -- landing glow under the lip
    elseif not flat and z>500 then
        add({0,0,z/2-48},{x+5,y+5,16},"white")
    elseif flat and z<300 then
        add({0,0,z/2-18},{x+3,y+3,6},"amber")
        if x<800 and y<800 and b[3]>0 then add({0,0,-z/2-24},{x*0.68,y*0.68,48},"brace",true) end
    end
    return out
end
function F.material(b)
    local x,y,z,tag=b[4],b[5],b[6],b.tag
    if tag=="slide" then return "brace" end
    if tag=="kick" or tag=="beam" then return "iron" end
    if tag=="vault" or tag=="dash" then return "deck" end
    local flat=z<math.min(x,y)
    return flat and "deck" or (z>900 and "iron" or "brace")
end
function F.checkpointTrims(i,layout)
    layout=layout or stack
    local color=i==#layout.checkpoints and "white" or "amber"
    local out={}
    for _,sign in ipairs({-1,1}) do
        out[#out+1]={v(0,sign*165,2),v(330,11,4),color}
        out[#out+1]={v(0,sign*165,105),v(10,10,210),color}
    end
    out[#out+1]={v(0,0,2),v(15,335,4),color}
    return out
end

function F.enter(p,arena,liftFailed)
    local layout=arena or stack
    local f={actors={},index=1,layout=layout}
    base=layout.origin or v(0,0,32000)
    F.origin=base
    if layout.map then
        if layout.build then
            local ok,err=pcall(layout.build,p,f)
            if not ok then F.clear(f) error(err) end
        end
        F.reset(p,f)
        return f
    end
    local function box(pos,size,mat,solid,b)
        f.actors[#f.actors+1]=W.box(p,pos,size,mat,solid,b and b.cylinder,b and b.pitch)
    end
    local ok,err=pcall(function()
        for _,b in ipairs(layout.blocks) do
            local pos=point(b)
            box(pos,v(b[4],b[5],b[6]),b.material or F.material(b),true,b)
            if not b.material then
                for _,t in ipairs(F.trims(b)) do box(W.add(pos,t[1]),t[2],t[3],t[4]) end
            end
        end
        for _,g in ipairs(layout.guides) do box(point(g),v(g[4],g[5],g[6]),g[7],false,g) end
        for i,c in ipairs(layout.checkpoints) do
            local a=point(c)
            f.actors[#f.actors+1]=W.lamp(p,W.add(a,v(0,0,580)),i%2==0)
            for _,t in ipairs(F.checkpointTrims(i,layout)) do box(W.add(a,t[1]),t[2],t[3],false) end
        end
        for _,l in ipairs(layout.lamps) do f.actors[#f.actors+1]=W.lamp(p,point(l),l[4]) end
        if layout==stack and liftBackend and not liftFailed then
            local built,result=pcall(function()
                return require("lift").spawn(p,point({0,700,0}),liftBackend)
            end)
            if built then
                f.lift=result
                f.lift.cycle=liftBackend~="mesh"
            else
                print("[OD] lift unavailable",result,"\n")
            end
        end
        F.reset(p,f)
    end)
    if not ok then F.clear(f) error(err) end
    print("[OD] Foundry built",#f.actors,"actors\n")
    return f
end
function F.tick(p,f,pos,ground,dt,attached,runState)
    f.runTime=(f.runTime or 0)+(dt or 0)
    if f.machine then
        f.machine.hooked=attached and true or false
        -- Where on the ship the line holds: nil when it holds something else, or nothing.
        local g=attached and runState and runState.grip
        local part=g and W.valid(g.actor) and f.machine.tracked and f.machine.tracked[g.actor:GetAddress()]
        f.machine.hookedPart=part or nil
        f.machine.hookedAt=part and g.anchor or nil
        f.machine:tick(p,pos,dt,ground,runState)
    elseif f.lift then f.lift:tick(dt) end
    local layout=f.layout or stack
    if layout.recover then
        if layout.recover(p,f,pos,ground,dt,attached) then
            f.unsupported=nil
            if f.safe then warp(p,f,f.safe,p.Controller:GetControlRotation()) else F.reset(p,f) end
            return true
        end
        return
    end
    if pos.Z<base.Z-950 then F.reset(p,f) return true end
    if not ground then return end
    for i=#layout.checkpoints,f.index+1,-1 do
        local d=W.add(pos,point(layout.checkpoints[i]),-1)
        if math.abs(d.Z)<160 and d.X*d.X+d.Y*d.Y<300^2 then
            f.index=i
            W.sound(p,i==#layout.checkpoints and 1.65 or 1.2,false)
            if W.fxAt then W.fxAt(p,"ring",pos,i==#layout.checkpoints and 1.35 or 1.05,0.28,"stack_cp") end
            print("[OD] checkpoint",i,"\n")
            if i==#layout.checkpoints and not f.finished then
                f.finished=true
                local rec=Records.record("Stack",f.runTime or 0)
                f.lastRecord=rec
                if W.fx then W.fx(p,"reward",1.24,0.34,"stack_clear") end
                print(string.format("[OD] RUN REPORT mode=Stack time=%.1fs medal=%s pb=%.1fs%s\n",
                    f.runTime or 0,rec.medal,rec.bestTime or 0,rec.isNewBest and "(NEW)" or ""))
                print(string.format("[OD] STACK CLEAR time=%.1fs medal=%s pb=%.1fs%s\n",
                    f.runTime or 0,rec.medal,rec.bestTime or 0,rec.isNewBest and " (NEW PB!)" or ""))
            end
            break
        end
    end
end
return F
