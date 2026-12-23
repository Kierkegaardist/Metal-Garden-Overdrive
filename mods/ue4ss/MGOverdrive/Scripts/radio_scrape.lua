-- The operator's radio in The Scrape. It only watches m.hunt and talks; it changes nothing in the
-- fight. Until its slots in radio_catalog.lua have lines, or without the radio package, it is not
-- there at all: no card, no static, no [G].
local W=require("world")
local Catalog=require("radio_catalog")
local Radio=require("radio")
local Triggers=require("radio_triggers")
local RadioUI=require("radio_ui")
local S={}
S.SLOTS={"op_scrape_entry","op_scrape_act2","op_scrape_act3","op_scrape_won",
    "nudge_scrape_act1_t1","nudge_scrape_act1_t2","nudge_scrape_act2_t1","nudge_scrape_act2_t2",
    "nudge_scrape_act3_t1","nudge_scrape_act3_t2","enemy_patrol_intercept","enemy_alert_intercept"}
S.PATROL,S.ALERT=45,60      -- seconds between two of the same kind from the crew
S.STUCK={t1Delay=45,t2Delay=90,t1Immune=4,t2Immune=9,t2Attempts=2}     -- since the last thing you broke

local function written(id)
    local s=Catalog.SLOTS[id]
    if type(s and s.lines)=="string" then return s.lines~="" end
    return s~=nil and s.lines~=nil and #s.lines>0
end
function S.written()
    for _,id in ipairs(S.SLOTS) do if written(id) then return true end end
    return false
end
-- Only while the level loads: fetching a picture in the middle of a fight freezes the game.
local pictures=0
function S.preload()
    pictures=S.written() and RadioUI.prepare() or 0
end
function S.build(m)
    m.comms=nil
    if m.impervious or not m.hunt or m.hunt.all or not S.written() or pictures==0 then return end
    local r=Radio.new()
    m.comms={radio=r,triggers=Triggers.new(r),ui=RadioUI.new()}
end
function S.reset(m)
    local c=m.comms
    if not c then return end
    c.radio:reset()
    c.triggers:reset()
    c.act,c.phase,c.mark,c.said,c.t,c.bounced=nil,nil,nil,nil,0,m.hunt.bounced or 0
    c.up,c.saw=m.crewUp or 0,m.crewSaw or 0
end
function S.clear(m)
    if m.comms then m.comms.ui:unmount() m.comms=nil end
end

-- Everything you have broken so far. A change starts the wait for a hint again.
local function mark(m,h)
    local n=#h.order
    for _,o in ipairs(h.hearts) do if o.dead then n=n+100 end end
    return n
end
local function goal(c,act)
    local a,b="nudge_scrape_act"..act.."_t1","nudge_scrape_act"..act.."_t2"
    a,b=written(a) and a or nil,written(b) and b or nil
    c.triggers:completeObjective()
    if not (a or b) then return end
    local o={id="act"..act,tier1Slot=a,tier2Slot=b}
    for k,x in pairs(S.STUCK) do o[k]=x end
    c.triggers:beginObjective(o)
end
function S.tick(m,p,dt,run)
    local c,h=m.comms,m.hunt
    if not c or not h then return end
    c.t=(c.t or 0)+dt
    local on=m.stage=="hunt" and h.phase~="turn" and h.phase~="won"
    if on then
        if not c.said and c.t>2 and h.act==1 then c.said=true c.radio:transmit("op_scrape_entry",nil,p) end
        local k=mark(m,h)
        if c.act~=h.act or c.mark~=k then c.act,c.mark=h.act,k goal(c,h.act) end
        -- A gold heart shot at, or a chance at one gone by.
        local b=h.bounced or 0
        if b>(c.bounced or 0) then c.triggers:noteImmuneHit(b-(c.bounced or 0)) end
        c.bounced=b
        -- The crew, overheard: one squad landing, or one of them seeing you. Never over anyone else.
        local up,saw=m.crewUp or 0,m.crewSaw or 0
        if c.radio.state=="idle" then
            if saw>(c.saw or 0) then c.radio:transmit("enemy_alert_intercept",{cooldown=S.ALERT},p)
            elseif up>(c.up or 0) then c.radio:transmit("enemy_patrol_intercept",{cooldown=S.PATROL},p) end
        end
        c.up,c.saw=up,saw
        if c.phase=="down" and h.phase=="rise" then c.triggers:noteFailedAttempt() end
    elseif c.act then
        c.act,c.mark=nil,nil
        c.triggers:completeObjective()
    end
    -- Only a real change of act is news, not a restart from its checkpoint.
    if h.phase~=c.phase then
        if h.phase=="turn" and c.phase then c.radio:transmit("op_scrape_act"..h.act,nil,p)
        elseif h.phase=="won" then c.radio:transmit("op_scrape_won",nil,p) end
        c.phase=h.phase
    end
    local pc=p.Controller
    c.key=c.key or {KeyName=FName("G")}
    local down=W.valid(pc) and pc:IsInputKeyDown(c.key)
    if down and not c.pinged then c.triggers:pingOperator(p) end
    c.pinged=down
    c.triggers:tick(dt,p)
    c.ui:apply(c.radio:tick(dt,p),run and (run.hudHidden or run.noWords))
end
return S
