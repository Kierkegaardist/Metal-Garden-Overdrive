-- The Stack runs in the same game process as the campaign. The menu row
-- travels to TestMap; F7, death, an error or the pause menu's Return to Menu
-- travels back. guard.lua keeps the campaign save, achievements and game
-- instance state out of reach while a run is live.
local K=require("guard")
local MENU_MAP="/Game/CustomContent/Maps/MainMenuLevel"
local STACK_MAP="/Game/CustomContent/Maps/TestMap"
local TRAVEL_TIMEOUT=20000

local function install(m,p,title)
    local ref=m.Widget_MainSelection_160
    local box=ref:GetParent()
    local lib=StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local w=lib:Create(p,ref:GetClass(),p.Controller)
    w.Parent=m
    -- Enum_MAX is outside the native action switch. Never dispatch New Game.
    w["Effect - Main Menu"]=9
    w["Effect - Pause Menu"]=9
    local label=FText("Overdrive "..title)
    w["Main Menu Text"]=label
    box:AddChildToVerticalBox(w)
    w.Text_01:SetText(label)
    w.Text_02:SetText(label)
    print("[OD] row ",w:GetFullName(),w.Text_01:GetText():ToString(),box:GetChildrenCount(),"\n")
    return w
end

local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
local BLACK={R=0,G=0,B=0,A=1}
-- startup -> menu -> travel -> playing -> leaving -> menu
local phase,generation,menuPawn,active,run="startup"
local row,arenaRow,spillwayRow,dredgerRow,colossusRow,tourRow,penitentRow,installed,hooked,arena
local legacyDredger=false
local function legacyDredgerEnabled()
    return legacyDredger or (os and os.getenv and os.getenv("MG_LEGACY_DREDGER")=="1")
end
-- The public mod is The Scrape alone. The Stack, The Pit and The Breakwater
-- are playtest maps: MG_PLAYTEST=1 puts their rows back on the menu.
local playtest=false
local function playtestEnabled()
    return playtest or (os and os.getenv and os.getenv("MG_PLAYTEST")=="1")
end
local runId=0
local current -- per-run token handed to main.lua; a new one means a new run

local function context(p)
    if p and p:IsValid() then return p end
    return FindFirstOf("PlayerController")
end
local function open(p,map)
    local ctx=context(p)
    if ctx and ctx:IsValid() then sys:ExecuteConsoleCommand(ctx,"open "..map,nil) end
end
local function fade(p,to)
    pcall(function() p.Controller.PlayerCameraManager:StartCameraFade(1-to,to,0.3,BLACK,false,true) end)
end
-- Timers stay on the game thread. LoopAsync and ExecuteWithDelay run their Lua on
-- another thread, inside the same Lua state the game thread is busy in, and that
-- crashed the game about once in thirty launches (seen in the crash dumps).
local function later(ms,fn)
    if ExecuteInGameThreadWithDelay then ExecuteInGameThreadWithDelay(ms,fn)
    else ExecuteWithDelay(ms,function() ExecuteInGameThread(fn) end) end
end
local polling=false
local function every(ms,fn)
    if LoopInGameThreadWithDelay then LoopInGameThreadWithDelay(ms,fn)
    else LoopAsync(ms,function() ExecuteInGameThread(fn) return false end) end
end

local function finish(why)
    print("[OD] stack run over (",why,")\n")
    phase="menu"
    active,current=nil,nil
    local ok,err=pcall(K.disarm)
    if not ok then print("[OD] guard disarm failed ",err,"\n") end
end

local function leave(why)
    if phase~="playing" then return end
    phase="leaving"
    local p,id=active,runId
    print("[OD] leaving the stack (",why,")\n")
    -- Never travel from inside the pawn tick that asked to leave.
    later(0,function()
        local ok,err=pcall(K.restore)
        if not ok then print("[OD] guard restore failed ",err,"\n") end
        fade(p,1)
        later(320,function() if phase=="leaving" and runId==id then open(p,MENU_MAP) end end)
    end)
    later(TRAVEL_TIMEOUT,function()
        if phase=="leaving" and runId==id then
            print("[OD] menu travel timed out, retrying\n")
            open(nil,MENU_MAP)
        end
    end)
end

local function enter(layout)
    if phase~="menu" or not menuPawn or not menuPawn:IsValid() then return end
    local ok,err=pcall(K.arm)
    if not ok then print("[OD] guard failed, stack not started ",err,"\n") return end
    arena=layout
    phase="travel"
    runId=runId+1
    local p,id=menuPawn,runId
    fade(p,1)
    later(350,function() if phase=="travel" and runId==id then open(p,layout and layout.map or STACK_MAP) end end)
    later(TRAVEL_TIMEOUT,function()
        if phase=="travel" and runId==id then
            finish("travel timed out")
            if p:IsValid() then fade(p,0) end
        end
    end)
end

local function click(ctx)
    local id=ctx:get():GetAddress()
    local function selected(w) return w and w:IsValid() and w:GetAddress()==id end
    local layout
    if selected(colossusRow) then layout=require("colossus")
    elseif selected(penitentRow) then layout=require("penitent_arena")
    elseif selected(tourRow) then layout=require("scrape_impervious")
    elseif selected(dredgerRow) then layout=require("dredger")
    elseif selected(spillwayRow) then layout=require("spillway")
    elseif selected(arenaRow) then layout=require("pit")
    elseif not (row and selected(row)) then return end
    -- Both the UButton event and Call Button Click land here for one press.
    later(0,function() enter(layout) end)
end
local function menu(p)
    local m=FindFirstOf("MainMenu_C")
    if not m or not m:IsValid() or not m:IsInViewport() or m["Is a Pause Menu?"] then return end
    local first=row or colossusRow
    -- After travel a recycled UObject address can pass IsValid while
    -- referring to a different class. Keep rows if the menu survived.
    if first and first:IsValid() then
        local ok,attached=pcall(function()
            return first.Parent:GetAddress()==m:GetAddress() and first:GetParent():IsValid()
        end)
        if ok and attached then return end
    end
    if not m.Widget_MainSelection_160:IsValid() then return end
    if not installed then
        local path="/Game/CustomContent/Player/UI/Widget_MainSelection.Widget_MainSelection_C:"
        RegisterHook(path.."Call Button Click",click)
        RegisterHook(path.."BndEvt__Widget_MainSelection_Button_K2Node_ComponentBoundEvent_2_OnButtonClickedEvent__DelegateSignature",click)
        installed=true
    end
    local tests=playtestEnabled()
    row=tests and install(m,p,"The Stack") or nil
    arenaRow=tests and install(m,p,"The Pit") or nil
    spillwayRow=tests and install(m,p,"The Breakwater") or nil
    dredgerRow=legacyDredgerEnabled() and install(m,p,"The Dredger") or nil
    colossusRow=install(m,p,"The Scrape")
    tourRow=install(m,p,"The Scrape (Impervious)")
    -- Its package is separate, so no package, no row.
    penitentRow=require("penitent_arena").installed() and install(m,p,"The Penitent") or nil
end

local function hookPawn()
    if hooked then return end
    hooked=true
    -- A lethal hit can pause the game before another pawn tick arrives.
    RegisterHook("/Game/CustomContent/Player/BP_PlayerCharacter.BP_PlayerCharacter_C:Create Game Over Menu",function(obj)
        if phase=="playing" and active and obj:get():GetAddress()==active:GetAddress() then leave("death") end
    end)
    RegisterHook("/Game/CustomContent/Player/BP_PlayerCharacter.BP_PlayerCharacter_C:ReceiveTick",function(obj,dt)
        if phase=="playing" and active and current and obj:get():GetAddress()==active:GetAddress() then
            run(obj,dt,current,arena)
        end
    end)
end

local function arrive(p)
    phase="playing"
    active=p
    local id=runId
    current=function() if runId==id then leave("quit") end end
    hookPawn()
    -- The menu leaves the viewport in UI-only input with a cursor.
    pcall(function()
        local pc=p.Controller
        StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):SetInputMode_GameOnly(pc)
        pc.bShowMouseCursor=false
    end)
    print("[OD] stack run ",id," started\n")
end

-- Drowning stops the world without a game over menu and without another pawn tick, so nothing
-- else would ever end the run. Zero health for this long, with nobody restarting it, does.
local deadPolls=0
local function watch()
    local dead=false
    if phase=="playing" and active then
        pcall(function() dead=active:IsValid() and (active["Is Player Dead?"]==true or active.BP_PlayerTools["Current Player Health"]<=0) end)
    end
    deadPolls=dead and deadPolls+1 or 0
    if deadPolls>=5 then deadPolls=0 leave("death") end
end

return function(fn)
    run=fn
    local function restarted(p)
        if not p or not p:IsValid() or p:GetClass():GetFName():ToString()~="BP_PlayerCharacter_C" then return end
        local name=p:GetFullName()
        local inMenu=name:find("/Maps/MainMenuLevel%.")~=nil
        local inStack=name:find(arena and arena.map and "/Maps/MetalGardenMap." or "/Maps/TestMap.",1,true)~=nil
        if phase=="startup" then
            local saved=sys:GetProjectSavedDirectory():ToString()
            print("[OD] saved ",saved,"\n")
            K.startup(saved)
            K.install()
            phase="menu"
        end
        if phase=="travel" and inStack then arrive(p) return end
        if phase=="playing" or phase=="leaving" then
            -- Any other possession ends the run, including the game's own
            -- Return to Menu. A second TestMap pawn is never adopted.
            if inStack and phase=="playing" then leave("respawn") return end
            if inStack then return end
            finish(inMenu and "back at the menu" or "travelled elsewhere")
        end
        generation=p
        if inMenu and phase=="menu" then
            menuPawn=p
            if not polling then
                -- One poll for the whole session; it idles outside the menu.
                polling=true
                every(350,function()
                    watch()
                    local at=menuPawn
                    if at and generation==at and phase=="menu" and at:IsValid() then menu(at) end
                end)
            end
        end
    end
    RegisterHook("/Script/Engine.PlayerController:ClientRestart",function(_,arg) restarted(arg:get()) end)
    -- The menu's own ClientRestart can come before this script has loaded. Nothing would ever
    -- start then, and the menu would have no Overdrive rows: look for the pawn it was for.
    local function late()
        if phase~="startup" then return end
        local ok,err=pcall(function()
            local p=FindFirstOf("BP_PlayerCharacter_C")
            if p and p:IsValid() and p.Controller:IsValid() then
                print("[OD] the menu was here first\n")
                restarted(p)
            end
        end)
        if not ok then print("[OD] late start failed ",err,"\n") end
        if phase=="startup" then later(1000,late) end
    end
    later(1000,late)
    -- For tools/tests only. The menu row is the real entry point.
    return {
        enter=enter,
        phase=function() return phase end,
        setLegacyDredger=function(flag) legacyDredger=flag==true end,
        setPlaytest=function(flag) playtest=flag==true end,
    }
end
