-- Compact, toggleable (H key) Overdrive HUD driven through Metal Garden's native PlayerHUD_C
-- (Text_Autosave readout + native BossHealthbar for Colossus integrity / collapse countdown).
-- Pure formatting helpers have zero UE4SS dependency for offline Lua 5.4 unit tests.
local Records=require("records")
local HUD={}

local function fmtTime(t)
    t=math.max(0,t or 0)
    local m=math.floor(t/60)
    local sec=t-m*60
    if m>0 then return string.format("%d:%04.1f",m,sec) end
    return string.format("%.1fs",sec)
end

local function cfgTag(name)
    if name=="fortified" then return "FORT"
    elseif name=="overclocked" then return "OC"
    else return "STD" end
end

local function colossusObjective(m,dm)
    if not m or not dm then return nil end
    local pos=m.lastPlayerPos
    -- 0. Urgent telegraphed boss attacks take priority!
    local b=m.boss
    if b then
        if b.bellPhase=="windup" then
            return "!! KEEL BELL TOLL INCOMING — JUMP OR GRAPPLE AIRBORNE !!"
        elseif b.eyePhase=="charge" then
            return b.eyePath and "!! BOW EYE LOCKED — CROSS THE STEAM OR SWING OVER IT !!"
                or "!! BOW EYE CHARGING — SHOOT THE LENS OR BREAK ITS SIGHT !!"
        end
    end
    local odTag=(b and (m.time or 0)<(b.overdriveUntil or 0)) and " [OVERDRIVE +35%]" or ""
    -- 1. If kneeling, scream the boarding window!
    if m.boardTime and m.boardTime>0 then
        return string.format("KNEELING %.0fs — CLIMB KNEE OR GRAPPLE BELLY CHUTES!%s",m.boardTime,odTag)
    end
    -- 2. Crown Exposed Finale
    if dm.crownExposed and dm.crownCore and not dm.crownCore.destroyed then
        local distStr=""
        if pos and m.getDeckPoint then
            local wp=m:getDeckPoint(dm.crownCore.off)
            local dx,dy,dz=wp.X-pos.X,wp.Y-pos.Y,wp.Z-pos.Z
            distStr=string.format(" (%dm)",math.floor(math.sqrt(dx*dx+dy*dy+dz*dz)/100+0.5))
        end
        return "OBJ: CLIMB SUMMIT & DESTROY CROWN CORE"..distStr.." (SHOOT BELL TO STUN)"..odTag
    end
    -- 3. Check whether player is on the hull / inside boilers / on dorsal deck
    local onHull,q=false,nil
    if pos and m.getHullFrame then
        local L=require("colossus_loco")
        q=L.worldToLocal(pos,m:getHullFrame())
        onHull=math.abs(q.X)<8500 and math.abs(q.Y)<6800 and q.Z>-6800
    end
    if onHull and q then
        if q.Z<-400 then
            return "OBJ: ASCEND HOISTS / BOILERS TO DORSAL DECK (BREACH GRATES -> BLOW VALVE)"..odTag
        end
        -- On Dorsal Fortress: guide to nearest intact system with exact action & direction!
        local best,bestDist=nil,math.huge
        for _,sys in ipairs(dm.systems or {}) do
            if not sys.destroyed then
                local dx,dy,dz=sys.off.X-q.X,sys.off.Y-q.Y,sys.off.Z-q.Z
                local d=math.sqrt(dx*dx+dy*dy+dz*dz)
                if d<bestDist then best,bestDist=sys,d end
            end
        end
        if best then
            local act=best.coverOpen and "BLAST CORE"
                or (best.spec.protect=="rip" and "GRAPPLE-RIP COVER" or "SNAP PIN")
            local dir=(best.off.X>q.X+800) and "FORE" or ((best.off.X<q.X-800) and "AFT" or "NEAR")
            local wNote=(m.warden and m.warden.alive) and "  |  IRON WARDEN ACTIVE" or ""
            return string.format("OBJ: %s (%s, %dm %s)%s%s",
                string.upper(best.name),act,math.floor(bestDist/100+0.5),dir,wNote,odTag)
        end
    end
    -- 4. On Breakwater coast / bay / legs: check if any leg already has 1/2 locks broken
    local Loco=require("colossus_loco")
    for i,pair in ipairs(m.legActors or {}) do
        local aAlive=pair.ankle and (pair.ankle.hp or 0)>0
        local kAlive=pair.knee and (pair.knee.hp or 0)>0
        if aAlive~=kAlive then
            local id=Loco.LEGS[i] and string.upper(Loco.LEGS[i].id) or ("LEG "..i)
            local which=aAlive and "ANKLE" or "KNEE"
            return string.format("OBJ: BREAK %s LOCK ON %s TO KNEEL (1/2)!%s",which,id,odTag)
        end
    end
    return "OBJ: BREAK 2 LOCKS ON A LEG TO KNEEL — OR GRAPPLE BOW GRAB / UNDERBELLY"..odTag
end

-- Pure status line & optional boss-bar fraction (0..1 or nil to hide bar).
function HUD.format(s,encStatus)
    if not s then return "",nil end
    local course=s.course
    local m=course and course.machine
    if m and m.impervious then
        local banner=(m.bannerText and (m.time or 0)<(m.bannerUntil or 0)) and ("  |  "..m.bannerText) or ""
        return string.format("THE SCRAPE (IMPERVIOUS)  %s  |  K KNEEL  |  F7 MENU%s",fmtTime(m.time or 0),banner),nil
    end
    if m and m.dismantle then
        local dm=m.dismantle
        local co=m.collapse
        local cfg=(m.config and m.config.name) or "standard"
        local tag=cfgTag(cfg)
        local mut=(m.mutator and m.mutator~="none") and ("+"..string.upper(m.mutator)) or ""
        local banner=(m.bannerText and (m.time or 0)<(m.bannerUntil or 0)) and ("  |  "..m.bannerText) or ""
        if co and co.active then
            local frac=co.duration and co.duration>0 and math.max(0,math.min(1,(co.left or 0)/co.duration)) or 0
            return string.format("GREAT COLLAPSE  %.1fs  |  ESCAPE TO BEACH / VIADUCT / CLIFF%s",co.left or 0,banner),frac
        elseif m.stage=="escaped" then
            local rec=m.lastRecord
            local pb=rec and string.format(" [%s] PB %s",rec.medal,fmtTime(rec.bestTime)) or ""
            return string.format("TITAN FELLED  %s%s  |  EXPLORE WRECKAGE  |  F8 RESET",fmtTime(m.time),pb),nil
        elseif m.stage=="failed" then
            return "COLLAPSE FAILED  |  PRESS F8 TO RETRY",nil
        end
        local sysCount=#(dm.systems or {})
        local broken=dm.broken or 0
        local marks={}
        for _,id in ipairs({"tracking","cooling","hoist","drive"}) do
            local sys=dm.byId and dm.byId[id]
            local ch=id:sub(1,1):upper()
            marks[#marks+1]=ch..((sys and sys.destroyed) and "-" or "+")
        end
        local legs=(m.stats and m.stats.legsCrippled) or 0
        local crownStr="CROWN LOCKED"
        local crownFrac=1.0
        if dm.crownExposed and dm.crownCore then
            crownFrac=math.max(0,math.min(1,(dm.crownCore.hp or 0)/math.max(1,dm.crownCore.maxHp or 360)))
            crownStr=string.format("CROWN %d%%",math.floor(crownFrac*100+0.5))
        end
        local wStr=""
        if m.warden and m.warden.alive and m.warden.maxHp and m.warden.maxHp>0 then
            wStr=string.format("  |  WARDEN %d%%",math.floor(math.max(0,m.warden.hp or 0)/m.warden.maxHp*100+0.5))
        end
        local integrity=math.max(0,math.min(1,((sysCount-broken)+crownFrac)/math.max(1,sysCount+1)))
        local line=string.format("THE SCRAPE [%s%s]  %s  |  SYS %d/%d [%s]  |  LEGS %d/4  |  %s%s%s",
            tag,mut,fmtTime(m.time),broken,sysCount,table.concat(marks," "),legs,crownStr,wStr,banner)
        local target=(m.targetText and (m.time or 0)<(m.targetUntil or 0)) and m.targetText or nil
        local obj=colossusObjective(m,dm)
        if target and obj then
            line=line.."\n> "..target.."  |  "..obj
        elseif target then
            line=line.."\n> "..target
        elseif obj then
            line=line.."\n> "..obj
        end
        return line,integrity
    end

    if not s.arena and course then
        local total=#(course.layout and course.layout.checkpoints or {})
        if course.finished and course.lastRecord then
            local rec=course.lastRecord
            local tag=rec.isNewBest and " NEW PB" or ""
            return string.format("THE STACK CLEAR  %s [%s]%s  |  PB %s  |  F8 RETRY",
                fmtTime(course.runTime or s.time),rec.medal,tag,fmtTime(rec.bestTime)),nil
        end
        local rec=Records.get("Stack")
        local pb=rec and string.format("  |  PB %s [%s]",fmtTime(rec.bestTime),rec.bestMedal) or ""
        return string.format("THE STACK  %s  |  CP %d/%d%s",fmtTime(course.runTime or s.time),course.index or 1,total,pb),nil
    end

    if s.arena and s.arena.name then
        local st=encStatus
        local wave=(st and st.wave) or 0
        local kills=(st and st.kills) or 0
        local clearRec=st and st.lastRecord
        if clearRec then
            local tag=clearRec.isNewBest and " NEW PB" or ""
            return string.format("%s  %s  |  WAVE %d  |  KILLS %d  |  5W [%s]%s  PB %s",
                string.upper(s.arena.name),fmtTime(s.time),wave,kills,clearRec.medal,tag,fmtTime(clearRec.bestTime)),nil
        end
        local rec=Records.get(s.arena.name)
        local pb=rec and string.format("  |  PB %s [%s]",fmtTime(rec.bestTime),rec.bestMedal) or ""
        return string.format("%s  %s  |  WAVE %d  |  KILLS %d%s",
            string.upper(s.arena.name),fmtTime(s.time),wave,kills,pb),nil
    end

    return "",nil
end

local function findHud(s)
    if s.hudWidget and s.hudWidget.IsValid and s.hudWidget:IsValid() then return s.hudWidget end
    if not FindFirstOf then return nil end
    local ok,w=pcall(FindFirstOf,"PlayerHUD_C")
    if ok and w and w.IsValid and w:IsValid() then
        s.hudWidget=w
        return w
    end
    return nil
end

function HUD.hide(s)
    if not s then return end
    local w=s.hudWidget
    if w and w.IsValid and w:IsValid() then
        pcall(function()
            if w.Text_Autosave and w.Text_Autosave:IsValid() then
                w.Text_Autosave:SetText(FText(""))
                if w.Text_Autosave.SetVisibility then w.Text_Autosave:SetVisibility(2) end
            end
        end)
        if s.hudBossBar then
            pcall(function() w["Remove Boss Healthbar from UI"](w) end)
            s.hudBossBar=false
        end
    end
end

function HUD.reset(s)
    if not s then return end
    HUD.hide(s)
    s.hudWidget=nil
    s.hudNextAt=nil
    s.hudLastText=nil
    s.hudBossBar=false
end

function HUD.tick(p,s,dt,encStatus)
    if not s or not s.live then return end
    if s.hudHidden then
        if s.hudLastText~="" or s.hudBossBar then
            HUD.hide(s)
            s.hudLastText=""
        end
        return
    end
    if s.hudNextAt and s.time<s.hudNextAt then return end
    s.hudNextAt=s.time+0.125
    local line,bossFrac=HUD.format(s,encStatus)
    local w=findHud(s)
    if not w then return end
    if line~=s.hudLastText then
        s.hudLastText=line
        pcall(function()
            local tb=w.Text_Autosave
            if tb and tb:IsValid() then
                tb:SetText(FText(line))
                if tb.SetRenderOpacity then tb:SetRenderOpacity(line~="" and 0.92 or 0) end
                if tb.SetVisibility then tb:SetVisibility(line~="" and 0 or 2) end
            end
        end)
    end
    if bossFrac~=nil then
        if not s.hudBossBar then
            pcall(function() w["Add Boss Healthbar to UI"](w) end)
            s.hudBossBar=true
        end
        pcall(function() w["Update Boss Healthbar"](w,bossFrac) end)
    elseif s.hudBossBar then
        pcall(function() w["Remove Boss Healthbar from UI"](w) end)
        s.hudBossBar=false
    end
end

return HUD
