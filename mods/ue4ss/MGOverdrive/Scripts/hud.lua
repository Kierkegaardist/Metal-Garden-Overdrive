-- Compact, toggleable (H key) Overdrive HUD driven through Metal Garden's native PlayerHUD_C
-- (Text_Autosave readout + native BossHealthbar for an open heart / collapse countdown).
-- Pure formatting helpers have zero UE4SS dependency for offline Lua 5.4 unit tests.
local Records=require("records")
local Hunt=require("colossus_hunt")
local HUD={}

local function fmtTime(t)
    t=math.max(0,t or 0)
    local m=math.floor(t/60)
    local sec=t-m*60
    if m>0 then return string.format("%d:%04.1f",m,sec) end
    return string.format("%.1fs",sec)
end

-- Minutes and seconds are enough for a clock you glance at.
local function clock(t)
    t=math.floor(math.max(0,t or 0))
    return string.format("%d:%02d",math.floor(t/60),t%60)
end

-- Banners are for the first time a thing happens in a session. After that you know.
HUD.BANNER=4.5     -- the longest any of them stays
HUD.DIED=1.5       -- the empty bar of a dead heart stays this long
local seen={}
function HUD.newSession() seen={} end
-- drop=true: something better is on the line. The banner counts as read and never comes up.
function HUD.banner(m,drop)
    local text,now=m.bannerText,m.time or 0
    if not text or now>=(m.bannerUntil or 0) then return nil end
    if m.openingBanner and text==m:openingBanner() then return nil end   -- the line says it better
    if text:find("^MUTATOR") or text:find("^BOSS MUSIC") then return text end   -- you pressed a key for it
    local key=text:gsub("%d+","#")
    local o=seen[key]
    if not o then
        o={at=now,last=now,run=m.generation}
        seen[key]=o
    elseif o.run~=m.generation or now<o.last or now-o.last>.5 or now-o.at>HUD.BANNER then return nil end
    o.last=now
    if drop then o.at=-math.huge return nil end
    return text
end

-- The bar carries the name of the heart it belongs to.
HUD.HEARTS={bell="THE BELL HEART",cooling="COOLING HEART",drive="DRIVE HEART",tracking="TRACKING HEART"}
function HUD.heartName(m)
    local o=m and m.signal and m.signal.heart
    return o and (HUD.HEARTS[o.id] or o.name and string.upper(o.name)) or nil
end
-- Act 2 in one line, for when the hunt has none of its own.
function HUD.ribs(m)
    local h=m.hunt
    if not h or h.all or h.act~=2 then return nil end
    if h.phase=="turn" then return "IT IS NOT OVER" end
    if h.phase~="hunt2" then return nil end
    local name=HUD.heartName(m)
    if name then
        for _,r in ipairs(m.ribs or {}) do
            if r.heart==m.signal.heart and r.left then return string.format("CUT THE %s  %d",name,math.ceil(math.max(0,r.left))) end
        end
        return "CUT THE "..name
    end
    for _,r in ipairs(m.ribs or {}) do if r.door=="breath" then return "SHOOT THE LATCH" end end
    return "MAKE THE GRAB BITE ITS OWN HULL"
end

-- And Act 3.
function HUD.sight(m)
    local h=m.hunt
    if not h or h.all or h.act~=3 then return nil end
    if h.phase=="turn" then return "IT CAN STILL SEE YOU" end
    if h.phase=="won" then return "IT IS BLIND FOR GOOD" end
    if h.phase~="hunt3" then return nil end
    local si,la=m.sight or {},m.lantern or {}
    if si.heart and si.heart.open and not si.heart.dead then
        return si.left and string.format("CUT THE TRACKING HEART  %d",math.ceil(math.max(0,si.left))) or "CUT THE TRACKING HEART"
    end
    if la.phase=="dark" then return "CLIMB TO THE GOLD" end
    if la.phase=="lance" then return "TURN HARD OR HIDE" end
    if (la.iris or 0)>.5 then return "SHOOT THE OPEN EYE" end
    return "LET IT STARE, THEN SHOOT THE EYE"
end

-- The Scrape's one line: the lesson, or a first-time banner, or what to do now.
function HUD.scrape(m)
    local lesson=m.lesson
    local phase=m.hunt and not m.hunt.all and m.hunt.phase or "stand"
    local teach=lesson and (m.time or 0)<lesson.till
    -- While the ship is down the countdown is worth more than any banner.
    local banner=HUD.banner(m,teach or phase~="stand" and phase~="won")
    if teach then return lesson.text end
    if banner then return banner end
    local line=Hunt.line(m) or HUD.sight(m) or HUD.ribs(m) or "THE SCRAPE"
    return (phase=="stand" or (phase=="hunt2" or phase=="hunt3") and not (m.signal and m.signal.heart)) and line.."   "..clock(m.time) or line
end

-- Pure status line & optional boss-bar fraction (0..1 or nil to hide bar).
function HUD.format(s,encStatus)
    if not s then return "",nil end
    local course=s.course
    local m=course and course.machine
    if m and m.hudText then return m:hudText(),nil end
    if m and m.impervious then
        local banner=(m.bannerText and (m.time or 0)<(m.bannerUntil or 0)) and ("  |  "..m.bannerText) or ""
        return string.format("THE SCRAPE (IMPERVIOUS)  %s  |  K KNEEL  |  F7 MENU%s",fmtTime(m.time or 0),banner),nil
    end
    if m and m.dismantle then
        local dm=m.dismantle
        local co=m.collapse
        if co and co.active then
            local banner=HUD.banner(m)
            banner=banner and "  |  "..banner or ""
            local frac=co.duration and co.duration>0 and math.max(0,math.min(1,(co.left or 0)/co.duration)) or 0
            return string.format("GREAT COLLAPSE  %.1fs  |  ESCAPE TO BEACH / VIADUCT / CLIFF%s",co.left or 0,banner),frac
        elseif m.stage=="escaped" then
            local rec=m.lastRecord
            local pb=rec and string.format(" [%s] PB %s",rec.medal,fmtTime(rec.bestTime)) or ""
            return string.format("TITAN FELLED  %s%s  |  EXPLORE WRECKAGE  |  F8 RESET",fmtTime(m.time),pb),nil
        elseif m.stage=="failed" then
            return "COLLAPSE FAILED  |  PRESS F8 TO RETRY",nil
        end
        -- The bar is the heart's and nothing else's: when it is there, there is something to kill.
        local o=m.signal and m.signal.heart
        local bar
        if o and o.open then bar=math.max(0,math.min(1,(o.hp or 0)/(o.max or 100)))
        elseif m.signal and (m.signal.diedAge or 99)<HUD.DIED then bar=0 end
        return HUD.scrape(m),bar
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

-- The stock bar carries the stock boss's name. While it shows a heart it says so, and gets its
-- own name back afterwards: the same widget serves the real boss.
local function nameBar(s,name)
    s.hudBarBack=nil
    if name then
        local n=s.hudBarName
        if n then pcall(function() if n.tb:IsValid() then n.tb:SetText(FText(name)) end end) return end
        if s.hudBarName~=nil or not FindAllOf then return end
        s.hudBarName=false
        for _,tb in ipairs(FindAllOf("TextBlock") or {}) do
            pcall(function()
                local old=tb:GetText():ToString()
                if old:find("MC-172",1,true) and not tb:GetFullName():find("/Game/",1,true) then
                    s.hudBarName={tb=tb,old=old}
                    tb:SetText(FText(name))
                end
            end)
            if s.hudBarName then break end
        end
        if not s.hudBarName then print("[HUD] boss bar has no name to change\n") end
        return
    end
    local n=s.hudBarName
    s.hudBarName=nil
    if n then pcall(function() if n.tb:IsValid() then n.tb:SetText(FText(n.old)) end end) end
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
            nameBar(s)
            pcall(function() w["Remove Boss Healthbar from UI"](w) end)
            s.hudBossBar=false
        elseif s.hudBarBack then nameBar(s) end
    end
end

-- The game's own crosshair says whether a hook would catch: amber in reach, its
-- normal colour otherwise. The game rewrites each image's own colour every tick to fade
-- it, so this tints the brush underneath, which it leaves alone.
local CROSS={"Crosshair_AutoAim","Crosshair_AutoAim_Dot","Crosshair_Dot_1","Crosshair_Pistol_Center","Crosshair_Pistol_Dot",
    "Crosshair_Pistol_Outer","Crosshair_Shotgun_Dot","Crosshair_Shotgun_Outer","Crosshair_Sniper_Dot","Crosshair_Sniper_Outer"}
HUD.READY={R=1,G=0.50,B=0.10}
HUD.CUT={R=1,G=0.86,B=0.30}      -- gold for as long as a press of the blade would land
function HUD.aim(s,ready)
    ready=ready and not s.hudHidden or false
    if s.blade and s.blade.land and not s.hudHidden then ready="cut" end
    if s.aimShown==ready then return end
    local w=findHud(s)
    if not w then return end
    s.aimShown=ready
    s.aimColor=s.aimColor or {}
    for _,name in ipairs(CROSS) do
        pcall(function()
            local image=w[name]
            if not image or not image:IsValid() then return end
            local base=s.aimColor[name]
            if not base then
                local now=image.Brush.TintColor.SpecifiedColor
                base={R=now.R,G=now.G,B=now.B,A=now.A}
                s.aimColor[name]=base
            end
            local c=ready=="cut" and HUD.CUT or ready and HUD.READY or base
            image:SetBrushTintColor({SpecifiedColor={R=c.R,G=c.G,B=c.B,A=base.A},ColorUseRule=0})
        end)
    end
end

function HUD.reset(s)
    if not s then return end
    s.blade=nil
    if s.aimShown then HUD.aim(s,false) end
    s.aimShown,s.aimColor=nil,nil
    HUD.hide(s)
    s.hudWidget=nil
    s.hudNextAt=nil
    s.hudLastText=nil
    s.hudBossBar=false
    s.hudLesson,s.hudHealth=nil,nil
end

-- The stock health bar stays: it is how you know what a hit cost. The ship hurts you from Lua,
-- which the bar does not hear about, so it is told. Tried once; a game without the call is left alone.
local function health(p,s,w)
    local tools=p and p.BP_PlayerTools
    local now=tools and tools["Current Player Health"]
    if not now or now==s.hudHealth or s.hudHealthOff then return end
    if s.hudHealth==nil then
        pcall(function()
            print(string.format("[HUD] health panel visibility %s, health %s\n",tostring(w.CanvasPanel_Healthbar:GetVisibility()),tostring(now)))
        end)
    end
    s.hudHealth=now
    if not pcall(function() w["Set Health ProgressBar"](w) end) then s.hudHealthOff=true end
end

function HUD.tick(p,s,dt,encStatus)
    if not s or not s.live then return end
    if s.hudHidden then
        if s.hudLastText~="" or s.hudBossBar or s.hudBarBack then
            HUD.hide(s)
            s.hudLastText=""
        end
        return
    end
    -- A lesson is worth nothing late, so it does not wait for its turn.
    local machine=s.course and s.course.machine
    local lesson=machine and machine.lesson
    if s.hudNextAt and s.time<s.hudNextAt and lesson==s.hudLesson then return end
    s.hudLesson=lesson
    s.hudNextAt=s.time+0.125
    local line,bossFrac=HUD.format(s,encStatus)
    -- s.noWords: the fight without a word on screen. Health, crosshair and the heart's bar stay.
    local mute=s.noWords and machine~=nil and not machine.impervious
    if mute then line="" end
    local w=findHud(s)
    if not w then return end
    if machine then health(p,s,w) end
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
            s.hudBarText=mute and " " or HUD.heartName(machine) or HUD.HEARTS.bell
            if machine then nameBar(s,s.hudBarText) end
        end
        -- A dead heart keeps its name on the empty bar.
        local n=s.hudBarName
        local text=mute and " " or HUD.heartName(machine) or s.hudBarText~=" " and s.hudBarText or HUD.HEARTS.bell
        if n and s.hudBarText~=text then pcall(function() if n.tb:IsValid() then n.tb:SetText(FText(text)) end end) end
        s.hudBarText=text
        pcall(function() w["Update Boss Healthbar"](w,bossFrac) end)
    elseif s.hudBossBar then
        s.hudBarBack=s.time+2      -- the bar fades out with our name still on it
        pcall(function() w["Remove Boss Healthbar from UI"](w) end)
        s.hudBossBar=false
    elseif s.hudBarBack and s.time>=s.hudBarBack then nameBar(s) end
end

return HUD
