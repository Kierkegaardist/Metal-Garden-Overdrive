-- Star Fox-style CRT Radio Comms HUD Renderer (Native UE5 UMG overlay on PlayerHUD_C).
-- Non-blocking corner comms widget featuring:
--   * Brutalist CRT bezel frame (T_Radio_Frame)
--   * Live-swapping animated portrait box (Operator / Boss / Firmware / Enemy + static snow)
--   * 8-band real-time phosphor oscilloscope waveform bars
--   * 5-bar signal strength indicator + live drifting frequency / callsign header
--   * Typewriter caption TextBlock (populated only when dialogue lines exist)
--   * Graceful fallback if MGOverdriveRadio_P textures are not yet cooked/installed.
--
-- Pure-Lua safe: can be required and tested offline without UE4SS globals.

local Catalog = require("radio_catalog")
local RadioUI = {}
RadioUI.__index = RadioUI

RadioUI.CONFIG = {
    anchorX = 36.0,    -- left margin in 1080p canvas units
    anchorY = 44.0,    -- top margin
    width   = 512.0,
    height  = 176.0,
    portX   = 15.0,
    portY   = 15.0,
    portW   = 130.0,
    portH   = 146.0,
    waveX   = 162.0,
    waveY   = 133.0,
    waveW   = 9.0,
    waveGap = 4.0,
    waveMaxH = 25.0,   -- clear of a fourth row of text
}

local texCache = {}

local function valid(u)
    return u ~= nil and u.IsValid ~= nil and u:IsValid()
end

local function loadAsset(path)
    if not path then return nil end
    if valid(texCache[path]) then return texCache[path] end
    if not StaticFindObject then return nil end
    local full = path .. "." .. path:match("[^/]+$")
    local obj = StaticFindObject(full)
    -- LoadAsset does not see packages mounted from ~mods; the asset registry does.
    if not valid(obj) then
        pcall(function()
            obj = StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers"):GetAsset({ ObjectPath = FName(full, EFindName.FNAME_Add) })
        end)
    end
    if not valid(obj) and LoadAsset then
        local ok, loaded = pcall(LoadAsset, full)
        if ok then obj = loaded end
    end
    if valid(obj) then
        texCache[path] = obj
        local okW, W = pcall(require, "world")
        if okW and W and W.pin then W.pin(obj) end
    end
    return valid(obj) and obj or nil
end

--- Preload & GC-pin all radio textures/materials on the game thread before gameplay ticks.
function RadioUI.prepare()
    local count = 0
    local function grab(p) if loadAsset(p) then count = count + 1 end end
    for _, ch in pairs(Catalog.CHANNELS) do
        for _, p in pairs(ch.portraits or {}) do grab(p) end
    end
    for _, p in ipairs(Catalog.STATIC_TEXTURES) do grab(p) end
    for _, p in pairs(Catalog.CHROME) do grab(p) end
    return count
end

local function findPlayerHud()
    if not FindFirstOf then return nil end
    local ok, w = pcall(FindFirstOf, "PlayerHUD_C")
    if ok and valid(w) then return w end
    return nil
end

local function constructWidget(clsName, outer)
    if not StaticConstructObject or not StaticFindObject then return nil end
    local cls = StaticFindObject("/Script/UMG." .. clsName)
    if not valid(cls) then return nil end
    local ok, obj = pcall(StaticConstructObject, cls, outer)
    if ok and valid(obj) then return obj end
    return nil
end

local function placeOnCanvas(canvas, child, x, y, w, h, zOrder)
    local slot = canvas:AddChildToCanvas(child)
    if not valid(slot) then return nil end
    pcall(function()
        slot:SetPosition({ X = x, Y = y })
        slot:SetSize({ X = w, Y = h })
        if zOrder and slot.SetZOrder then slot:SetZOrder(zOrder) end
    end)
    return slot
end

local function setSlateColor(widget, c, alphaMult)
    if not valid(widget) or not c then return end
    local a = (c.A or 1.0) * (alphaMult or 1.0)
    local col = { R = c.R, G = c.G, B = c.B, A = a }
    pcall(function()
        if widget.SetColorAndOpacity then
            widget:SetColorAndOpacity({ SpecifiedColor = col, ColorUseRule = 0 })
        elseif widget.SetBrushTintColor then
            widget:SetBrushTintColor({ SpecifiedColor = col, ColorUseRule = 0 })
        end
    end)
end

local function setImageTint(img, c, alphaMult)
    if not valid(img) or not c then return end
    local col = { R = c.R, G = c.G, B = c.B, A = (c.A or 1.0) * (alphaMult or 1.0) }
    pcall(function()
        if img.SetColorAndOpacity then
            img:SetColorAndOpacity(col)
        end
    end)
end

-- The game's own HUD face at our size. A fresh TextBlock is 24 pt Roboto, far too big for the bezel.
local function setFont(tb, hud, size)
    pcall(function()
        local src = hud.Text_Autosave
        if valid(src) then tb:SetFont(src.Font) end
    end)
    pcall(function()
        local f = tb.Font
        f.Size = size
        tb:SetFont(f)
    end)
end

function RadioUI.new()
    return setmetatable({
        mounted = false,
        hud = nil,
        root = nil,
        rootSlot = nil,
        frameImg = nil,
        portraitImg = nil,
        staticImg = nil,
        scanImg = nil,
        headerText = nil,
        bodyText = nil,
        pingText = nil,
        waveBars = {},
        waveSlots = {},
        sigBars = {},
        lastPortrait = nil,
        lastStatic = nil,
        lastHeader = nil,
        lastBody = nil,
        lastVisible = false,
    }, RadioUI)
end

--- Build and attach the native UMG widget tree into PlayerHUD_C.MainCanvasPanel.
function RadioUI.mount(self)
    if self.mounted and valid(self.root) and valid(self.hud) then return true end
    local hud = findPlayerHud()
    if not valid(hud) then return false end
    local mainCanvas = hud.MainCanvasPanel
    if not valid(mainCanvas) then return false end

    local tree = hud.WidgetTree or hud
    local root = constructWidget("CanvasPanel", tree)
    if not valid(root) then return false end

    local cfg = RadioUI.CONFIG
    local rootSlot = placeOnCanvas(mainCanvas, root, cfg.anchorX, cfg.anchorY, cfg.width, cfg.height, 45)
    if not valid(rootSlot) then return false end

    -- 1. Bezel frame
    local frameImg = constructWidget("Image", tree)
    if valid(frameImg) then
        local tex = loadAsset(Catalog.CHROME.frame)
        if tex and frameImg.SetBrushFromTexture then pcall(frameImg.SetBrushFromTexture, frameImg, tex, false) end
        placeOnCanvas(root, frameImg, 0, 0, cfg.width, cfg.height, 1)
    end

    -- 2. Portrait image + overlaid static snow + CRT scanlines
    local portraitImg = constructWidget("Image", tree)
    if valid(portraitImg) then
        placeOnCanvas(root, portraitImg, cfg.portX, cfg.portY, cfg.portW, cfg.portH, 2)
    end
    local staticImg = constructWidget("Image", tree)
    if valid(staticImg) then
        placeOnCanvas(root, staticImg, cfg.portX, cfg.portY, cfg.portW, cfg.portH, 3)
    end
    local scanImg = constructWidget("Image", tree)
    if valid(scanImg) then
        local stex = loadAsset(Catalog.CHROME.scanlines)
        if stex and scanImg.SetBrushFromTexture then pcall(scanImg.SetBrushFromTexture, scanImg, stex, false) end
        placeOnCanvas(root, scanImg, cfg.portX, cfg.portY, cfg.portW, cfg.portH, 4)
    end

    -- 3. Header (Frequency + Callsign) & Caption Body TextBlocks
    local headerText = constructWidget("TextBlock", tree)
    if valid(headerText) then
        setFont(headerText, hud, 13)
        placeOnCanvas(root, headerText, 162, 17, 286, 22, 5)
    end
    local bodyText = constructWidget("TextBlock", tree)
    if valid(bodyText) then
        pcall(function() bodyText.AutoWrapText = true end)
        setFont(bodyText, hud, 13)
        placeOnCanvas(root, bodyText, 162, 46, 336, 72, 5)
    end
    local pingText = constructWidget("TextBlock", tree)
    if valid(pingText) then
        setFont(pingText, hud, 11)
        pcall(function() pingText:SetJustification(2) end)
        placeOnCanvas(root, pingText, 360, 146, 136, 20, 5)
    end

    -- 4. 8-band Oscilloscope Waveform Bars
    local waveTex = loadAsset(Catalog.CHROME.waveBar)
    local waveBars, waveSlots = {}, {}
    for i = 1, 8 do
        local bar = constructWidget("Image", tree)
        if valid(bar) then
            if waveTex and bar.SetBrushFromTexture then pcall(bar.SetBrushFromTexture, bar, waveTex, false) end
            local bx = cfg.waveX + (i - 1) * (cfg.waveW + cfg.waveGap)
            local bslot = placeOnCanvas(root, bar, bx, cfg.waveY + cfg.waveMaxH - 6, cfg.waveW, 6, 5)
            waveBars[i] = bar
            waveSlots[i] = bslot
        end
    end

    -- 5. 5-bar Signal Strength Meter (top-right inside header)
    local sigBars = {}
    for i = 1, 5 do
        local sb = constructWidget("Image", tree)
        if valid(sb) then
            local sh = 4 + (i - 1) * 3
            placeOnCanvas(root, sb, 452 + (i - 1) * 9, 34 - sh, 6, sh, 5)
            sigBars[i] = sb
        end
    end

    pcall(function() root:SetVisibility(2) end) -- Collapsed initially

    self.mounted = true
    self.hud = hud
    self.root = root
    self.rootSlot = rootSlot
    self.frameImg = frameImg
    self.portraitImg = portraitImg
    self.staticImg = staticImg
    self.scanImg = scanImg
    self.headerText = headerText
    self.bodyText = bodyText
    self.pingText = pingText
    self.waveBars = waveBars
    self.waveSlots = waveSlots
    self.sigBars = sigBars
    return true
end

function RadioUI.unmount(self)
    if valid(self.root) then
        pcall(function() self.root:RemoveFromParent() end)
    end
    self.mounted = false
    self.hud = nil
    self.root = nil
    self.rootSlot = nil
    self.lastVisible = false
    self.lastPortrait = nil
    self.lastHeader = nil
    self.lastBody = nil
end

--- Apply a Radio.view snapshot to the live UMG overlay.
function RadioUI.apply(self, view, hudHidden)
    if not view then return end
    if hudHidden or not view.visible or (view.opacity or 0) <= 0.01 then
        if self.lastVisible and valid(self.root) then
            pcall(function() self.root:SetVisibility(2) end)
            self.lastVisible = false
        end
        return
    end

    if not self.mounted or not valid(self.root) then
        if not RadioUI.mount(self) then return end
    end

    if not self.lastVisible then
        pcall(function() self.root:SetVisibility(3) end) -- HitTestInvisible
        self.lastVisible = true
    end

    local cfg = RadioUI.CONFIG
    local op = view.opacity or 1.0
    pcall(function() if self.root.SetRenderOpacity then self.root:SetRenderOpacity(op) end end)

    -- Subtle screen-space hijack shake/jitter on boss channel overrides
    if valid(self.rootSlot) then
        local j = (view.glitchJitter or 0) * 4.0
        local jx = j > 0.05 and math.sin((view.staticFrame or 1) * 9.7) * j or 0
        local jy = j > 0.05 and math.cos((view.staticFrame or 1) * 13.1) * j * 0.5 or 0
        pcall(self.rootSlot.SetPosition, self.rootSlot, { X = cfg.anchorX + jx, Y = cfg.anchorY + jy })
    end

    -- Portrait texture swap
    if valid(self.portraitImg) and view.portraitPath ~= self.lastPortrait then
        local tex = loadAsset(view.portraitPath)
        if tex and self.portraitImg.SetBrushFromTexture then
            pcall(self.portraitImg.SetBrushFromTexture, self.portraitImg, tex, false)
        end
        self.lastPortrait = view.portraitPath
    end

    -- Static snow overlay intensity & animated frame swap
    if valid(self.staticImg) then
        local spath = Catalog.STATIC_TEXTURES[view.staticFrame or 1]
        if spath ~= self.lastStatic then
            local stex = loadAsset(spath)
            if stex and self.staticImg.SetBrushFromTexture then
                pcall(self.staticImg.SetBrushFromTexture, self.staticImg, stex, false)
            end
            self.lastStatic = spath
        end
        setImageTint(self.staticImg, view.color, (view.staticBlend or 0.0) * 0.92)
    end

    -- Header frequency + callsign
    local hdr = string.format("%s  //  %s", view.freq or "", view.callsign or "")
    if valid(self.headerText) and hdr ~= self.lastHeader then
        pcall(function() self.headerText:SetText(FText(hdr)) end)
        setSlateColor(self.headerText, view.color, 1.0)
        self.lastHeader = hdr
    end

    -- Typewriter caption body
    local body = view.revealedText or ""
    if valid(self.bodyText) and body ~= self.lastBody then
        pcall(function() self.bodyText:SetText(FText(body)) end)
        self.lastBody = body
    end

    -- Ping prompt indicator
    if valid(self.pingText) then
        pcall(function()
            self.pingText:SetText(FText(view.pingPrompt and "[G] INTEL" or ""))
        end)
    end

    -- Live 8-band oscilloscope bars
    local wave = view.wave or {}
    for i = 1, 8 do
        local bar = self.waveBars[i]
        local slot = self.waveSlots[i]
        if valid(bar) and valid(slot) then
            local h = math.max(4.0, (wave[i] or 0.08) * cfg.waveMaxH)
            local bx = cfg.waveX + (i - 1) * (cfg.waveW + cfg.waveGap)
            pcall(slot.SetPosition, slot, { X = bx, Y = cfg.waveY + cfg.waveMaxH - h })
            pcall(slot.SetSize, slot, { X = cfg.waveW, Y = h })
            setImageTint(bar, view.color, 0.95)
        end
    end

    -- 5-bar signal strength readout
    local lit = math.floor((view.signal or 1.0) * 5.0 + 0.5)
    local dim = { R = 0.20, G = 0.22, B = 0.24, A = 0.7 }
    for i = 1, 5 do
        local sb = self.sigBars[i]
        if valid(sb) then
            setImageTint(sb, i <= lit and view.color or dim, 1.0)
        end
    end
end

return RadioUI
