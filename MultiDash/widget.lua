local i18n = assert(loadfile("SCRIPTS:/MultiDash/i18n.lua"))()
local telemetry = assert(loadfile("SCRIPTS:/MultiDash/telemetry.lua"))()
local settings = telemetry.settings
local BLACK = lcd.RGB(0, 0, 0)
local LINK_MIN_GRACE = 5
local AUDIO_PATH = "SCRIPTS:/MultiDash/audio/"
local currentFont
local pairedFooterFont
local currentFontSetting = 2
local currentTextScale = 1
local metricText, metricFont, metricW, metricH
local TEXT_SCALE_SMALL, TEXT_SCALE_MEDIUM, TEXT_SCALE_LARGE = 0.82, 1.70, 2.28
local fontS, fontL, fontXL, fontXXL = _G.FONT_S, _G.FONT_L, _G.FONT_XL, _G.FONT_XXL
local fontXS, fontXXS = _G.FONT_XS, _G.FONT_XXS
local MAX_MODEL_IMAGE_BYTES = 350 * 1024
local MAX_MODEL_IMAGE_WIDTH, MAX_MODEL_IMAGE_HEIGHT = 480, 320
local MIN_MODEL_IMAGE_RAM = MAX_MODEL_IMAGE_WIDTH * MAX_MODEL_IMAGE_HEIGHT * 4 + 128 * 1024

local function preset(small, medium, large)
    return currentFontSetting == 1 and small or (currentFontSetting == 3 and large or medium)
end
local function gaugeFooterHeight() return preset(28, 36, 44) end
local T = i18n.text
local function playCue(name)
    local fn = system and system.playFile
    if type(fn) == "function" then
        pcall(fn, AUDIO_PATH .. name .. ".wav")
    end
end
local drawText = lcd.drawText
local function textMetrics(txt)
    txt = tostring(txt or "")
    if txt ~= metricText or currentFont ~= metricFont then
        metricText, metricFont = txt, currentFont
        metricW, metricH = lcd.getTextSize(txt)
    end
    return metricW or 0, metricH or 18
end
local function getTextW(txt)
    return textMetrics(txt)
end
local function getTextH(txt)
    local _, h = textMetrics(txt)
    return h
end
local function finiteNumber(v)
    if type(v) == "boolean" then return v and 1 or 0 end
    v = tonumber(v)
    return v and v == v and v ~= math.huge and v ~= -math.huge and v or nil
end
local function clamp(v, lo, hi)
    v = tonumber(v) or 0
    if lo and v < lo then
        v = lo
    end
    if hi and v > hi then
        v = hi
    end
    return v
end
local function scaleFor(w, h)
    w, h = math.floor(finiteNumber(w) or 0), math.floor(finiteNumber(h) or 0)
    if w == 472 and (h == 191 or h == 210) then
        return 0.45
    end
    local ratio = h > 0 and w / h or 0
    if w >= 460 and h >= 185 and ratio >= 1.95 and ratio <= 3.35 then
        return 0.45
    end
    return clamp(math.min(w / 800, h / 480), 0.45, 1.35)
end
local function windowSize(a, b, c, d)
    local w, h
    if type(a) == "table" then
        w = a.w or a.width or a[3]
        h = a.h or a.height or a[4]
    elseif type(c) == "number" and type(d) == "number" then
        w, h = c, d
    elseif type(a) == "number" and type(b) == "number" then
        w, h = a, b
    end
    if (not w or not h) and lcd and type(lcd.getWindowSize) == "function" then
        local ok, x, y, lw, lh = pcall(lcd.getWindowSize)
        if ok then
            if type(lw) == "number" and type(lh) == "number" then
                w, h = lw, lh
            elseif type(x) == "table" then
                w = x.w or x.width or x[3]
                h = x.h or x.height or x[4]
            else
                w, h = x, y
            end
        end
    end
    return finiteNumber(w) or 480, finiteNumber(h) or 320
end
local function isUsableWidgetSize(w, h)
    w, h = math.floor(w), math.floor(h)
    -- Native fonts cannot fit two gauges in the shorter zones.
    if h < 236 then return false end
    if (w == 784 and (h == 236 or h == 258 or h == 270 or h == 294 or h == 316))
        or (w == 630 and (h == 236 or h == 258)) then
        return true
    end
    if w < 460 then return false end
    local ratio = w / h
    return ratio >= 1.45 and ratio <= 3.35
end
local function railWidthFor(w)
    local ratio = preset(0.28, 0.31, 0.35)
    if w >= 900 then
        ratio = ratio + 0.01
    elseif w >= 600 and w < 760 then
        ratio = ratio - 0.01
    end
    return clamp(math.floor(w * ratio), math.floor(w * 0.27), math.floor(w * 0.36))
end
local function px(v, scale, lo, hi)
    local n = math.floor(v * scale + 0.5)
    if hi and lo and hi < lo then
        lo = hi
    end
    if lo and n < lo then n = lo end
    if hi and n > hi then n = hi end
    return n
end
local function roundPanel(x, y, w, h, fill, outline)
    if w <= 0 or h <= 0 then return end
    if outline and w > 2 and h > 2 then
        lcd.color(outline)
        lcd.drawFilledRectangle(x, y, w, h)
        lcd.color(fill)
        lcd.drawFilledRectangle(x + 1, y + 1, w - 2, h - 2)
    else
        lcd.color(fill)
        lcd.drawFilledRectangle(x, y, w, h)
    end
end
local palettes = {
    dark = {
        bg = lcd.RGB(13, 18, 23),
        panel = lcd.RGB(25, 32, 39),
        panelAlt = lcd.RGB(33, 42, 51),
        text = lcd.RGB(245, 248, 250),
        muted = lcd.RGB(148, 163, 178),
        secondary = lcd.RGB(203, 213, 225),
        neutral = lcd.RGB(226, 232, 240),
        outline = lcd.RGB(78, 96, 113),
        batteryEmpty = lcd.RGB(12, 16, 20),
        good = lcd.RGB(48, 209, 133),
        warn = lcd.RGB(255, 174, 66),
        bad = lcd.RGB(255, 90, 90),
        alertBg = lcd.RGB(34, 8, 12),
        alertOutline = lcd.RGB(255, 90, 90),
        alertText = lcd.RGB(255, 235, 238),
    },
    light = {
        bg = lcd.RGB(235, 240, 245),
        panel = lcd.RGB(255, 255, 255),
        panelAlt = lcd.RGB(226, 233, 240),
        text = lcd.RGB(21, 30, 40),
        muted = lcd.RGB(78, 91, 105),
        secondary = lcd.RGB(61, 74, 88),
        neutral = lcd.RGB(42, 55, 69),
        outline = lcd.RGB(151, 165, 180),
        batteryEmpty = lcd.RGB(222, 228, 235),
        good = lcd.RGB(0, 145, 91),
        warn = lcd.RGB(205, 104, 0),
        bad = lcd.RGB(200, 40, 55),
        alertBg = lcd.RGB(255, 239, 241),
        alertOutline = lcd.RGB(200, 40, 55),
        alertText = lcd.RGB(150, 18, 35),
    },
}
local function theme(widget)
    local mode = widget and widget.themeMode or 3
    if mode == 3 then mode = (not lcd.darkMode or lcd.darkMode()) and 1 or 2 end
    return mode == 2 and palettes.light or palettes.dark
end
local function setAvailableFont(a, b, c, d)
    local font = a or b or c or d
    if font == nil or font == currentFont then return end
    currentFont = font
    lcd.font(font)
end
local function setExactFont(font)
    if font == nil or font == currentFont then return end
    currentFont = font
    lcd.font(font)
end
local function setFontSize(size)
    if currentFontSetting == 1 then
        if size == "huge" then setAvailableFont(fontL, fontXL, fontXXL, fontS)
        else setAvailableFont(fontS, fontL, fontXL) end
    elseif currentFontSetting == 3 then
        if size == "huge" then setAvailableFont(fontXXL, fontXL, fontL, fontS)
        else setAvailableFont(fontXL, fontL, fontS) end
    else
        if size == "huge" then setAvailableFont(fontXL, fontXXL, fontL, fontS)
        else setAvailableFont(fontL, fontS, fontXL) end
    end
end
local function textFits(text, maxW, maxH)
    -- Some radios omit Chinese glyphs from XL/XXL; use the smaller text fonts.
    if (currentFont == fontXL or currentFont == fontXXL) and text:find("[\228-\233]") then return false end
    local width, height = textMetrics(text)
    return (not maxW or width <= maxW) and (not maxH or height <= maxH)
end
local function setFittingFont(size, text, maxW, maxH)
    setFontSize(size)
    if textFits(text, maxW, maxH) then return end
    if size == "huge" then
        setFontSize("small")
        if textFits(text, maxW, maxH) then return end
    end
    if currentFontSetting == 3 then
        setAvailableFont(fontL, fontS, fontXL)
        if textFits(text, maxW, maxH) then return end
    end
    setAvailableFont(fontS, fontL, fontXL, fontXXL)
    if textFits(text, maxW, maxH) then return end
    setAvailableFont(fontXS, fontS, fontL)
    if textFits(text, maxW, maxH) then return end
    setAvailableFont(fontXXS, fontXS, fontS)
end
local fitText
local function drawSizePrompt(w, c, scale, scrW, scrH)
    lcd.color(c.bg)
    lcd.drawFilledRectangle(0, 0, scrW, scrH)
    local msg = T(w, "Widget too small")
    setFittingFont("huge", msg, math.max(1, scrW - 12), math.max(1, scrH - 4))
    msg = fitText(msg, math.max(1, scrW - 12))
    local tw = getTextW(msg) or 0
    local x = math.max(0, math.floor((scrW - tw) / 2))
    if getTextH(msg) > scrH then return end
    local y = math.max(0, math.floor((scrH - getTextH(msg)) / 2))
    lcd.color(c.bad)
    drawText(x, y, msg)
    for i = 1, px(2, scale, 1, 3) do
        drawText(x + i, y, msg)
    end
end
local bitmapScaleSupported
local bitmapBasicSupported
local defaultIconBmp
local defaultIconAttempted = false
local function drawBitmapBox(x, y, w, h, bmp)
    if not bmp then
        return
    end
    if bitmapScaleSupported == true then
        lcd.drawBitmap(x, y, bmp, w, h)
        return
    elseif bitmapScaleSupported == nil then
        local ok = pcall(lcd.drawBitmap, x, y, bmp, w, h)
        bitmapScaleSupported = ok
        if ok then
            return
        end
    end
    local bmpW, bmpH = w, h
    if type(bmp.width) == "function" then
        local ok, value = pcall(bmp.width, bmp)
        if ok and value then bmpW = value end
    end
    if type(bmp.height) == "function" then
        local ok, value = pcall(bmp.height, bmp)
        if ok and value then bmpH = value end
    end
    local bx = x + math.max(0, math.floor((w - bmpW) / 2))
    local by = y + math.max(0, math.floor((h - bmpH) / 2))
    if type(lcd.setClipping) == "function" then
        pcall(lcd.setClipping, x, y, w, h)
    end
    if bitmapBasicSupported == true then
        lcd.drawBitmap(bx, by, bmp)
    elseif bitmapBasicSupported == nil then
        local ok = pcall(lcd.drawBitmap, bx, by, bmp)
        bitmapBasicSupported = ok
    end
    if type(lcd.setClipping) == "function" then
        pcall(lcd.setClipping)
    end
end
local function polarPoint(cx, cy, deg, radius)
    local angle = deg * 0.017453292519943
    local x, y = math.cos(angle) * radius, math.sin(angle) * radius
    x = x >= 0 and math.floor(x + 0.5) or math.ceil(x - 0.5)
    y = y >= 0 and math.floor(y + 0.5) or math.ceil(y - 0.5)
    return cx + x, cy + y
end
local function drawHeavyLine(x1, y1, x2, y2)
    lcd.drawLine(x1, y1, x2, y2)
    lcd.drawLine(x1 + 1, y1, x2 + 1, y2)
end
local function drawHeavyText(x, y, text, weight)
    drawText(x, y, text)
    if weight and weight > 0 then drawText(x + 1, y, text) end
end
local function member(obj, key) return obj[key] end
local function safeMember(obj, key)
    local ok, value = pcall(member, obj, key)
    return ok and value or nil
end
local getVal = telemetry.get
local sourceName = telemetry.name
local function sourceConfigured(src)
    return src ~= nil and src ~= false and src ~= 0 and src ~= "" and src ~= "---"
end
local function sourcePresent(src)
    if not sourceConfigured(src) then return false end
    if type(src) == "string" then return true end
    if CATEGORY_NONE ~= nil and telemetry.call(src, "category") == CATEGORY_NONE then return false end
    local name = telemetry.call(src, "name")
    return name == nil or (name ~= "" and name ~= "---")
end
local function sourceUnit(w, src)
    local state = telemetry.entry(w, src)
    return state and state.unitText or ""
end
local function filteredValue(w, key, raw)
    return w._filtered and w._filtered[key] or raw
end
local function formatTime(seconds)
    local m = math.floor(seconds / 60)
    local s = seconds % 60
    return string.format("%02d:%02d", m, s)
end

local sourceHasValue
local function timerSeconds(w)
    if w and w.timerSource then
        local value, readable = getVal(w, w.timerSource)
        return sourceHasValue(w, w.timerSource, true, value, readable) and value or nil
    end
    return (w and w.flightTime) or 0
end

local function timerText(w)
    local measured = finiteNumber(timerSeconds(w))
    if measured == nil then return "--" end
    local seconds = clamp(math.floor(measured), 0, 359999)
    if w._timerTextSeconds ~= seconds then
        w._timerTextSeconds, w._timerText = seconds, formatTime(seconds)
    end
    return w._timerText
end

local function flightCountText(w)
    local count = clamp(math.floor(finiteNumber(w.flightCount) or 0), 0, 9999)
    if w._flightLabelCount ~= count or w._flightLabelLanguage ~= w.language then
        w._flightLabelCount, w._flightLabelLanguage = count, w.language
        w._flightLabel = tostring(count) .. " " .. T(w, "Flights")
    end
    return w._flightLabel
end

local function formatValue(v)
    if v == nil then
        return "--"
    end
    v = finiteNumber(v)
    if not v then
        return "--"
    end
    local nearest = v >= 0 and math.floor(v + 0.5) or math.ceil(v - 0.5)
    if math.abs(v - nearest) < 0.005 then
        return tostring(nearest)
    end
    local one = v >= 0 and math.floor(v * 10 + 0.5) / 10 or math.ceil(v * 10 - 0.5) / 10
    if math.abs(v - one) < 0.005 then
        return string.format("%.1f", v)
    end
    return string.format("%.2f", v)
end
local function wholeNumber(v)
    return v >= 0 and math.floor(v + 0.5) or math.ceil(v - 0.5)
end
local function formatAmps(v)
    v = tonumber(v) or 0
    if math.abs(v) >= 1000 then return formatValue(v / 1000) .. "kA" end
    return formatValue(v) .. "A"
end
local batteryCurves = {
    {3.0, 0, 3.58, 10, 3.66, 20, 3.72, 30, 3.77, 40, 3.81, 50,
        3.86, 60, 3.90, 70, 3.95, 80, 4.01, 90, 4.15, 100, 4.2, 100},
    {3.0, 0, 3.44, 10, 3.54, 20, 3.61, 30, 3.68, 40, 3.74, 50,
        3.82, 60, 3.90, 70, 3.98, 80, 4.05, 90, 4.30, 100, 4.35, 100},
    {2.85, 0, 3.20, 10, 3.38, 20, 3.53, 30, 3.61, 40, 3.72, 50,
        3.82, 60, 3.90, 70, 3.99, 80, 4.07, 90, 4.16, 100, 4.2, 100},
    {2.0, 0, 3.15, 10, 3.22, 20, 3.25, 30, 3.26, 40, 3.27, 50,
        3.28, 60, 3.29, 70, 3.30, 80, 3.31, 90, 3.35, 100, 3.6, 100},
    {1.0, 0, 1.16, 10, 1.20, 20, 1.22, 30, 1.24, 40, 1.25, 50,
        1.26, 60, 1.27, 70, 1.28, 80, 1.31, 90, 1.40, 100, 1.45, 100},
}
local function batteryCurve(w)
    return batteryCurves[clamp(math.floor(tonumber(w.batteryType) or 1), 1, #batteryCurves)]
end
local batteryThresholds = {
    {4.15, 3.75, 3.45}, {4.25, 3.85, 3.50}, {4.10, 3.60, 3.20},
    {3.40, 3.25, 3.10}, {1.35, 1.15, 1.00},
}
local function sameThresholds(w, values)
    return math.abs((w.battHigh or 0) - values[1]) < 0.001
        and math.abs((w.battMid or 0) - values[2]) < 0.001
        and math.abs((w.battLow or 0) - values[3]) < 0.001
end
local function applyBatteryType(w, value)
    local oldType = clamp(math.floor(tonumber(w.batteryType) or 1), 1, #batteryThresholds)
    local newType = clamp(math.floor(tonumber(value) or 1), 1, #batteryThresholds)
    if sameThresholds(w, batteryThresholds[oldType]) then
        local defaults = batteryThresholds[newType]
        w.battHigh, w.battMid, w.battLow = defaults[1], defaults[2], defaults[3]
    end
    w.batteryType = newType
    w._batteryLevels = nil
end
local function applyProfile(w, value)
    w.powerProfile = clamp(math.floor(tonumber(value) or 1), 1, 5)
end

local function textPrefix(text, count, utf8Text)
    if not utf8Text then
        while count > 0 and text:byte(count + 1) and text:byte(count + 1) >= 128 and text:byte(count + 1) < 192 do count = count - 1 end
        return text:sub(1, count)
    end
    local nextByte = utf8.offset(text, count + 1)
    return text:sub(1, nextByte and nextByte - 1 or #text)
end
fitText = function(txt, maxW)
    txt = tostring(txt or "")
    if maxW <= 0 then
        return ""
    end
    if getTextW(txt) <= maxW then
        return txt
    end
    if getTextW(".") > maxW then
        return ""
    end
    local utf8Length = utf8 and utf8.len and utf8.len(txt)
    local length = utf8Length or #txt
    local low, high = 0, length - 1
    while low < high do
        local middle = math.ceil((low + high) / 2)
        if getTextW(textPrefix(txt, middle, utf8Length) .. ".") <= maxW then low = middle
        else high = middle - 1 end
    end
    return textPrefix(txt, low, utf8Length) .. "."
end
local function fitStatusText(label, state, maxW)
    local suffix = ": " .. state
    local txt = label .. suffix
    setFontSize("large")
    if getTextW(txt) <= maxW then
        return txt
    end
    setFontSize("small")
    if getTextW(txt) <= maxW then
        return txt
    end
    local suffixW = getTextW(suffix)
    if suffixW >= maxW then
        return fitText(txt, maxW)
    end
    return fitText(label, maxW - suffixW) .. suffix
end
local function switchActive(w)
    local value, valid = getVal(w, w.armSwitch)
    if not valid then return w._armed or false end
    return value > 0
end
local modelSession = {count = 0}
local function attachModel(w, restored)
    local key = model.path and model.path() or model.name()
    if modelSession.key ~= key then modelSession = {key = key, count = 0} end
    -- A widget loaded later may still have the higher total from before an edit.
    if restored and not modelSession.countEdited then
        modelSession.count = math.max(modelSession.count, w.flightCount or 0)
    end
    w._modelSession, w.flightCount = modelSession, modelSession.count
end
local function create()
    local w = {
        armDelay = 5,
        inFlightScreen = 1,
        cellCount = 0,
        batteryType = 1,
        language = i18n.systemDefault(),
        themeMode = 3,
        fontSize = 2,
        batteryStyle = 1,
        powerProfile = 1,
        rpmMax = 8000,
        rpmWarn = 6400,
        flightMinSeconds = 15,
        packWarn = 0.10,
        packBad = 0.20,
        fuelShowPercent = 1,
        statusMode = 1,
        battHigh = 4.15,
        battMid = 3.75,
        battLow = 3.45,
        linkHigh = 98,
        linkMid = 80,
        linkMode = 1,
        currentHigh = 60,
        fuelHigh = 40,
        fuelMid = 20,
        field4High = 80,
        field4Mid = 30,
        flightActive = false,
        flightStart = 0,
        flightTime = 0,
        flightCount = 0,
        dirty = false,
        dirtyAt = 0,
        nextRefresh = 0,
        usablePercent = 80,
        capacity = 0,
        _revision = 0,
    }
    attachModel(w)
    i18n.prepare(w)
    return w
end
local function storageCall(method, w)
    local chunk, err = loadfile("SCRIPTS:/MultiDash/storage.lua")
    if not chunk then return false, err end
    local ok, module = pcall(chunk)
    if not ok then return false, module end
    return pcall(module[method], w, i18n.valid, settings)
end
local function read(w)
    local ok, loaded = storageCall("read", w)
    w._loaded = ok and loaded or false
    w._readFailed = not w._loaded
    if not ok then w.saveError = tostring(loaded) end
    if w._loaded then attachModel(w, true) end
    i18n.prepare(w)
    telemetry.clear(w)
    return w._loaded
end
local function write(w)
    local session = w._modelSession
    if session then
        w.flightCount = session.count
    end
    local armValue = finiteNumber(telemetry.call(w.armSwitch, "value"))
    local ok, saved
    if w._armed or w.flightActive or w.armSeenAt or (armValue and armValue > 0) then
        if w.savePending then settings.mark(w) end
        ok, saved = pcall(function()
            if w._storedId then settings.reference(w._storedId, w._storedOwner) end
            return not w._readFailed and not w.dirty
        end)
    else
        ok, saved = storageCall("write", w)
    end
    if not ok then
        if w._storedId then pcall(settings.reference, w._storedId, w._storedOwner) end
        w.saveError = tostring(saved); w.dirty, w.dirtyAt = true, os.clock() + 4.5
    end
    return ok and saved
end
local function setupMemoryAvailable(w)
    local getMemory = system.getMemoryUsage
    -- Leave room for the dashboard when older firmware retains settings handlers.
    if not getMemory or (getMemory().luaRamAvailable or math.huge) >= 256 * 1024 then return true end
    collectgarbage("collect")
    if (getMemory().luaRamAvailable or math.huge) >= 256 * 1024 then return true end
    form.addLine(T(w, "Low Lua memory"))
    form.addLine(T(w, "Restart to edit setup"))
    return false
end
local config
local function configure(w)
    if not setupMemoryAvailable(w) then return end
    if not config then
        local chunk, err = loadfile("SCRIPTS:/MultiDash/config.lua")
        if not chunk then w.saveError = err; return end
        config = chunk()
    end
    config.configure(w, {
        clamp = clamp, languageCodes = i18n.codes, sourcePresent = sourcePresent,
        tr = i18n.text, applyBatteryType = applyBatteryType, applyProfile = applyProfile,
        setupMemoryAvailable = function() return setupMemoryAvailable(w) end, armed = switchActive, telemetry = telemetry,
        changed = function()
            i18n.prepare(w); telemetry.clear(w); settings.mark(w)
        end,
    })
end
local function score(w, value, c)
    local high, mid = w.linkHigh or 0, w.linkMid or 0
    if high == 0 and mid == 0 then return c.neutral, "INFO" end
    if high < mid then
        high, mid = mid, high
    end
    if w.linkMode == 2 then
        if value < mid then
            return c.good, ":)"
        end
        if value < high then
            return c.warn, ":|"
        end
        return c.bad, ":("
    end
    if value >= high then
        return c.good, ":)"
    end
    if value >= mid then
        return c.warn, ":|"
    end
    return c.bad, ":("
end
local function powerValue(w, src)
    if w.powerProfile == 4 and (not w.field4Source or src == w.field4Source) then return getVal(w, src) end
    return telemetry.scaled(w, src, "V")
end
local function capacityPercent(w)
    local capacity = w.capacity or 0
    if capacity <= 0 or not w.consumedSource then return nil end
    local used, valid = telemetry.scaled(w, w.consumedSource, "mAh")
    if not valid or used < 0 then return nil end
    return clamp(100 * (1 - used / (capacity * w.usablePercent / 100)), 0, 100)
end
local function curvePercent(curve, voltage)
    if voltage <= curve[1] then
        return 0
    end
    for i = 3, #curve, 2 do
        local lowV, lowPct = curve[i - 2], curve[i - 1]
        local highV, highPct = curve[i], curve[i + 1]
        if voltage <= highV then
            local span = highV - lowV
            if span <= 0 then
                return highPct
            end
            return lowPct + (highPct - lowPct) * (voltage - lowV) / span
        end
    end
    return 100
end
local function batteryFuelPercent(w, batt, readable)
    if w.field4Source then
        local value, fieldReadable = getVal(w, w.field4Source)
        if sourceHasValue(w, w.field4Source, true, value, fieldReadable) then
            return clamp(value, 0, 100)
        end
        return nil
    end
    local remaining = capacityPercent(w)
    if remaining ~= nil and w.powerProfile ~= 4 then return remaining end
    if not w.batterySource then return nil end
    batt = finiteNumber(batt) or 0
    if not sourceHasValue(w, w.batterySource, w.powerProfile == 4, batt, readable) then
        return nil
    end
    if w.powerProfile == 4 then
        return clamp(batt, 0, 100)
    end
    if batt <= 0 then
        return 0
    end
    local cells = w.cellCount
    if cells < 1 then
        return nil
    end
    return clamp(curvePercent(batteryCurve(w), batt / cells), 0, 100)
end
local function batteryIconRatio(w, perCell, batt)
    if not batt or batt <= 0 or not perCell or perCell <= 0 then
        return 0
    end
    local emptyV = w.battLow or 3.45
    local fullV = w.battHigh or 4.15
    if fullV <= emptyV then
        fullV = emptyV + 0.01
    end
    if perCell <= emptyV then
        return 0
    end
    if perCell >= fullV then
        return 1
    end
    return (perCell - emptyV) / (fullV - emptyV)
end
local function batteryIconSlicesFor(ratio, segments)
    segments = math.max(1, math.floor(tonumber(segments) or 1))
    ratio = clamp(tonumber(ratio) or 0, 0, 1)
    if ratio <= 0.03 then
        return 0
    end
    if ratio >= 0.95 then
        return segments
    end
    return clamp(math.ceil(ratio * segments), 1, segments)
end
local function batteryColor(w, c, key, perCell)
    w._batteryLevels = w._batteryLevels or {}
    local previous = w._batteryLevels[key]
    local high, mid, margin = w.battHigh or 4.15, w.battMid or 3.75, 0.03
    if high < mid then high, mid = mid, high end
    local level = perCell >= high and 3 or (perCell >= mid and 2 or 1)
    if previous == 3 and perCell >= high - margin then level = 3 end
    if previous == 2 then
        if perCell >= high + margin then level = 3
        elseif perCell >= mid - margin then level = 2 end
    end
    if previous == 1 and perCell < mid + margin then level = 1 end
    w._batteryLevels[key] = level
    return level == 3 and c.good or (level == 2 and c.warn or c.bad)
end
local function powerInfo(w, c)
    local fuelMode = w.powerProfile == 4
    local source = fuelMode and (w.field4Source or w.batterySource) or w.batterySource
    local measured, readable = powerValue(w, source)
    local online = sourceHasValue(w, source, fuelMode, measured, readable)
        and (fuelMode or measured > 0)
    local raw = online and filteredValue(w, fuelMode and "fuel" or "battery1", measured) or 0
    local percent
    local ratio = 0
    local perCell = 0
    local color = c.bad
    if fuelMode then
        percent = clamp(raw, 0, 100)
        color = percent >= (w.fuelHigh or 40) and c.good or (percent >= (w.fuelMid or 20) and c.warn or c.bad)
    else
        local cells = w.cellCount
        if raw > 0 and cells > 0 then
            perCell = raw / cells
        end
        percent = batteryFuelPercent(w, raw, readable)
        ratio = batteryIconRatio(w, perCell, raw)
        color = batteryColor(w, c, "battery1", measured / math.max(1, cells))
    end
    local info = w._powerInfo
    if not info then info = {}; w._powerInfo = info end
    local voltage
    if fuelMode and w.field4Source then
        local measuredVoltage, voltageReadable = telemetry.scaled(w, w.batterySource, "V")
        if measuredVoltage > 0 and sourceHasValue(w, w.batterySource, false, measuredVoltage, voltageReadable) then
            voltage = filteredValue(w, "battery1", measuredVoltage)
        end
    end
    info.raw, info.percent, info.ratio, info.voltage = raw, percent, ratio, voltage
    info.color, info.fuelMode = color, fuelMode
    info.online, info.needsCells = online, online and not fuelMode and w.cellCount < 1
    return info
end

local function batteryPackInfo(w, c, src, slot, info)
    info = info or {}
    local measured, readable = telemetry.scaled(w, src, "V")
    local online = measured > 0 and sourceHasValue(w, src, false, measured, readable)
    local raw = online and filteredValue(w, "battery" .. slot, measured) or 0
    local cells = w.cellCount
    local perCell = raw > 0 and cells > 0 and raw / cells or 0
    local percent = capacityPercent(w) or (perCell > 0 and clamp(curvePercent(batteryCurve(w), perCell), 0, 100) or nil)
    local color = batteryColor(w, c, "battery" .. slot, measured / math.max(1, cells))
    info.raw, info.cells, info.perCell, info.percent = raw, cells, perCell, percent
    info.ratio, info.color = batteryIconRatio(w, perCell, raw), color
    info.online, info.needsCells = online, online and cells < 1
    return info
end

local function dualPowerInfo(w, c)
    local info = w._dualPowerInfo
    if not info then info = {{}, {}}; w._dualPowerInfo = info end
    local first = batteryPackInfo(w, c, w.batterySource, 1, info[1])
    local second = batteryPackInfo(w, c, w.battery2Source, 2, info[2])
    local totalRaw, totalReadable = telemetry.scaled(w, w.totalBatterySource, "V")
    local measuredTotal = totalRaw > 0
        and sourceHasValue(w, w.totalBatterySource, false, totalRaw, totalReadable)
        and filteredValue(w, "batteryTotal", totalRaw) or nil
    info.total = measuredTotal or (first.online and second.online and (first.raw + second.raw) or nil)
    info.cells = first.cells + second.cells
    info.deltaPerCell = first.perCell > 0 and second.perCell > 0
        and math.abs(first.perCell - second.perCell) or nil
    info.color = (first.color == c.bad or second.color == c.bad) and c.bad
        or (first.color == c.warn or second.color == c.warn) and c.warn or c.good
    local packWarn, packBad = w.packWarn or 0.10, w.packBad or 0.20
    if packBad < packWarn then packWarn, packBad = packBad, packWarn end
    if info.deltaPerCell and info.deltaPerCell >= packBad then info.color = c.bad
    elseif info.deltaPerCell and info.deltaPerCell >= packWarn and info.color ~= c.bad then
        info.color = c.warn
    end
    return info
end

local flightStatSources = {
    {"batterySource", "Battery", "V"}, {"battery2Source", "Battery 2", "V"},
    {"rssiSource", "Link"}, {"currentSource", "Current", "A"}, {"rpmSource", "RPM"},
    {"field1Source", "Tlm 1"}, {"field2Source", "Tlm 2"}, {"field3Source", "Tlm 3"},
    {"telemetry4Source", "Tlm 4"}, {"field4Source", "Batt/Fuel %"},
}
local function updateFlightStats(w)
    for i, spec in ipairs(flightStatSources) do
        local src, unit = w[spec[1]], spec[3]
        if i == 2 and w.powerProfile ~= 2 then src = nil end
        if w.powerProfile == 4 then
            if i == 1 then src, unit = w.field4Source or w.batterySource, nil end
            if i == 10 then src = nil end
        end
        local value, valid
        if unit then value, valid = telemetry.scaled(w, src, unit)
        else value, valid = getVal(w, src) end
        local statUnit = unit or sourceUnit(w, src)
        local stat = w.flightStats[i]
        if stat and (stat.source ~= src or stat.unit ~= statUnit) then w.flightStats[i], stat = nil, nil end
        if sourceHasValue(w, src, true, value, valid) and (unit ~= "V" or value > 0) then
            if not stat then
                w.flightStats[i] = {source = src, label = sourceName(w, src, T(w, spec[2])),
                    unit = statUnit, min = value, max = value}
            else
                stat.min, stat.max = math.min(stat.min, value), math.max(stat.max, value)
            end
        end
    end
end
local function updateFlight(w, now)
    now = now or os.clock()
    local session = w._modelSession
    if not session.owner and w.armSwitch and type(w.armSwitch) ~= "string" then session.owner = w end
    if session.owner and session.owner ~= w then
        local owner = session.owner
        w.flightActive, w.flightStart, w.flightTime = owner.flightActive, owner.flightStart, owner.flightTime
        w.armSeenAt = owner.armSeenAt
        w.flightCount = session.count
        w._armed = owner._armed or false
        return w._armed
    end
    w.flightCount = session.count
    local armed = switchActive(w)
    w._armed = armed
    if armed then
        if not w.armSeenAt then
            w.armSeenAt = now
        end
        if not w.flightActive and now - w.armSeenAt >= (w.armDelay or 5) then
            w.flightActive = true
            w.flightStart = now
            w.flightTime = 0
        end
    end
    if w.flightActive then
        w.flightTime = now - (w.flightStart or now)
    end
    if not armed then
        w.armSeenAt = nil
        if w.flightActive then
            w.flightActive = false
            if (w.flightTime or 0) >= (w.flightMinSeconds or 15) then
                w.flightCount = math.min(9999, (tonumber(w.flightCount) or 0) + 1)
                session.count = w.flightCount
                settings.mark(w)
            end
        end
    end
    return armed
end
local function updateLinkMinimum(w, now)
    local src = w.rssiSource
    if not src then
        w.linkMin, w.linkMinSource, w.linkSeenAt = nil, nil, nil
        return
    end
    if w.linkMinSource ~= src then
        w.linkMinSource, w.linkSeenAt, w.linkMin = src, nil, nil
    end
    local measured, readable = getVal(w, src)
    local link = wholeNumber(measured)
    if not w.linkSeenAt then
        if sourceHasValue(w, src, true, measured, readable) then
            w.linkSeenAt = now
        end
        return
    end
    if now - w.linkSeenAt < LINK_MIN_GRACE then
        return
    end
    if not sourceHasValue(w, src, true, measured, readable) then return end
    if w.linkMin == nil or link < w.linkMin then
        w.linkMin = link
    end
end
local compactPairedFonts = {
    {fontS or fontL}, {fontL or fontS, fontS or fontL},
    {fontXL or fontL or fontS, fontL or fontS, fontS or fontL},
}
local widePairedFonts = {
    {fontL or fontS, fontS or fontL},
    {fontXL or fontL or fontS, fontL or fontS, fontS or fontL},
    {fontXXL or fontXL or fontL or fontS, fontXL or fontL or fontS,
        fontL or fontS, fontS or fontL},
}
sourceHasValue = function(w, src, allowZero, measured, readable)
    local state = telemetry.entry(w, src)
    if not state or not state.valid or readable == false then return false end
    if measured == nil then measured = state.raw end
    return measured ~= nil and (allowZero or measured ~= 0)
end
local function liveValue(w, src)
    local value, readable = getVal(w, src)
    return sourceHasValue(w, src, true, value, readable) and value or nil
end
local function sourceText(w, src)
    local state = telemetry.entry(w, src)
    return state and state.text or "--"
end
local function currentText(w)
    local value, valid = telemetry.scaled(w, w.currentSource, "A")
    return valid and formatAmps(filteredValue(w, "current", value)) or "--"
end
local function telemetryPresent(w) return w.telemetryOnline == true end
local function updateAudioCues(w, armed)
    local cue
    local armSource = w.armSwitch
    if sourceConfigured(armSource) then
        if w._audioArmSource ~= armSource then
            w._audioArmSource, w._audioArmed = armSource, armed
            if armed then cue = "armed" end
        elseif w._audioArmed ~= armed then
            cue = armed and "armed" or "disarm"
            w._audioArmed = armed
        end
    else
        w._audioArmSource, w._audioArmed = nil, nil
    end
    local firstTelemetry = not w._modelSession.telemetryCuePlayed and telemetryPresent(w)
    if firstTelemetry then
        w._modelSession.telemetryCuePlayed = true
        if not cue then cue = "beep" end
    end
    if cue then playCue(cue) end
end
local function drawNoTelemetry(w, c, scrW, scrH)
    if math.floor(os.clock() * 2) % 2 == 0 then
        local scale = scaleFor(scrW, scrH)
        local warnH = math.max(36, math.floor(scrH * 0.18))
        local warnY = math.floor(scrH * 0.34)
        local warnX = px(8, scale, 4, 12)
        roundPanel(warnX, warnY, scrW - warnX * 2, warnH, c.alertBg, c.alertOutline)
        local msg = T(w, "NO TELEMETRY")
        setFittingFont("large", msg, scrW - warnX * 2 - 8, warnH - 4)
        local msgW = getTextW(msg) or 0
        local x = math.floor((scrW - msgW) / 2)
        local y = warnY + math.max(1, math.floor((warnH - getTextH(msg)) / 2))
        if c.alertOutline then
            local o = px(2, scale, 1, 2)
            lcd.color(c.alertOutline)
            drawText(x - o, y, msg)
            drawText(x + o, y, msg)
            drawText(x, y - o, msg)
            drawText(x, y + o, msg)
        end
        lcd.color(c.alertText)
        drawText(x, y, msg)
    end
end
local function statusActive(w)
    local value, valid = getVal(w, w.statusSource)
    if not valid then return nil end
    local mode = tonumber(w.statusMode) or 1
    if mode == 2 then
        return value < 0
    end
    return value > 0
end
local function drawStatusBar(w, c, scale, x, y, width, height, label)
    local active = statusActive(w)
    local fill = active == nil and c.neutral or (active and c.good or c.bad)
    local state = active == nil and "--" or T(w, active and "On" or "Off")
    local pad = px(8, scale, 4, 12)
    local txt = fitStatusText(label, state, width - pad * 2)
    roundPanel(x, y, width, height, fill, c.outline)
    setFittingFont("large", txt, width - pad * 2 - px(2, scale, 1, 2), height - 2)
    txt = fitText(txt, width - pad * 2 - px(2, scale, 1, 2))
    local tx = x + math.floor((width - (getTextW(txt) or 0)) / 2)
    local ty = y + math.max(1, math.floor((height - getTextH(txt)) / 2))
    local bold = px(1, scale, 1, 2)
    lcd.color(BLACK)
    drawText(tx, ty, txt)
    drawText(tx + bold, ty, txt)
end
local function gaugeColor(c, value, lowGood, mid, high)
    if lowGood then
        if value >= high then return c.bad end
        if value >= mid then return c.warn end
        return c.good
    end
    if value < mid then return c.bad end
    if value < high then return c.warn end
    return c.good
end
local function drawGaugeLabel(cx, cy, text, deg, radius, mainLeft, mainW, topY, cutY, weight)
    local lx, ly = polarPoint(cx, cy, deg, radius)
    local tw, th = getTextW(text) or 0, getTextH(text)
    local tx = clamp(lx - math.floor(tw / 2), mainLeft + 3, mainLeft + mainW - tw - 3)
    local ty = clamp(ly - math.floor(th / 2), topY + 2, cutY - th - 2)
    drawHeavyText(tx, ty, text, weight)
end
local function drawFooterCurrent(w, c, scale, left, right, y, height, centerX)
    if not sourceConfigured(w.currentSource) or right <= left then return end
    local maxW = right - left
    if centerX then
        maxW = math.min(maxW, math.max(1,
            math.floor(math.min(centerX - left, right - centerX) * 2 + 1)))
    end
    local text = currentText(w)
    setFittingFont("small", text, maxW, height)
    text = fitText(text, maxW)
    local tw, th = getTextW(text) or 0, getTextH(text)
    local textX = left + math.floor((right - left - tw) / 2)
    if centerX then textX = clamp(centerX - math.floor(tw / 2), left, right - tw) end
    lcd.color(c.muted)
    drawText(textX, y + math.max(0, math.floor((height - th) / 2)), text)
end
local function drawFuelGauge(w, c, scale, mainLeft, mainW, topY, bottomY, fuelValue, sizeScale, centerX, centerY, batteryGauge, packVoltage, voltageColor, splitFooter, lowGood, gaugeMid, gaugeHigh, footerText, leftText, midText, rightText, halfGauge)
    local pct = clamp(tonumber(fuelValue) or 0, 0, 100)
    local verticalSide = halfGauge == "left" or halfGauge == "right"
    local largeFooter = currentTextScale >= TEXT_SCALE_LARGE
    local cx = centerX or (mainLeft + math.floor(mainW / 2))
    local showPercent = footerText ~= nil or batteryGauge or (w.fuelShowPercent or 1) ~= 2
    local showCurrent = not verticalSide and sourceConfigured(w.currentSource)
    local footerSpan = math.max(1, bottomY - topY)
    local gaugeFooter = math.min(math.max(1, footerSpan - 1), gaugeFooterHeight())
    local percentReserve = showPercent and gaugeFooter
        or (showCurrent and px(34, scale, 24, 40) or px(8, scale, 4, 12))
    local gaugeBottom = math.max(topY + 1, bottomY - percentReserve)
    local areaH = math.max(1, gaugeBottom - topY)
    if verticalSide then
        cx = halfGauge == "left" and (mainLeft + mainW) or mainLeft
    end
    local cy = verticalSide and gaugeBottom or (centerY or (topY + math.floor(areaH * 0.74)))
    local hScale = verticalSide and 0.96 or 0.74
    local wScale = verticalSide and 0.96 or 0.49
    local cap = verticalSide and math.max(mainW, areaH) or px(215, scale, 132, 245)
    local r = math.floor(math.min(mainW * wScale, areaH * hScale, cap) * (sizeScale or 1))
    r = math.min(r, math.floor(areaH * (verticalSide and 0.98 or 0.76)))
    if verticalSide then
        r = math.min(r, math.max(1, mainW - 1), math.max(1, areaH - 1))
    end
    if r < px(38, scale, 24, 50) then
        lcd.color(c.text)
        local footerY = topY + math.floor(areaH / 2)
        local fallback = showPercent and (tostring(math.floor(pct + 0.5)) .. "%")
        or (showCurrent and currentText(w) or T(w, "Fuel"))
        setFittingFont("large", fallback, mainW, percentReserve)
        if splitFooter and packVoltage then
            local voltageText = string.format("%.2fV", packVoltage)
            local voltageX = mainLeft
            local fallbackW = getTextW(fallback) or 0
            local fallbackX = mainLeft + mainW - fallbackW
            local footerTextH = getTextH(fallback)
            lcd.color(voltageColor or c.text)
            drawText(voltageX, footerY, voltageText)
            drawText(fallbackX, footerY, fallback)
            if not verticalSide then
                drawFooterCurrent(w, c, scale, voltageX + (getTextW(voltageText) or 0),
                    fallbackX, footerY, footerTextH, cx)
            end
        else
            drawText(mainLeft + math.floor((mainW - (getTextW(fallback) or 0)) / 2), footerY, fallback)
            if batteryGauge and packVoltage then
                local voltageText = string.format("%.2fV", packVoltage)
                lcd.color(voltageColor or c.text)
                drawText(mainLeft + math.floor((mainW - (getTextW(voltageText) or 0)) / 2), footerY + px(42, scale, 28, 50), voltageText)
            end
        end
        return
    end
    local cutDepth = verticalSide and 0 or math.floor(r * 0.3)
    cy = math.min(cy, gaugeBottom - cutDepth)
    local cutY = cy + cutDepth
    if type(lcd.setClipping) == "function" then
        lcd.setClipping(mainLeft, topY, mainW, math.max(1, cutY - topY))
    end
    local face = lcd.RGB(0, 0, 0)
    local rim = lcd.RGB(235, 240, 240)
    local red = lcd.RGB(255, 35, 25)
    local gaugeText = lcd.RGB(255, 255, 255)
    local fuelHigh = gaugeHigh or (batteryGauge and (w.field4High or 80) or (w.fuelHigh or 40))
    local fuelMid = gaugeMid or (batteryGauge and (w.field4Mid or 30) or (w.fuelMid or 20))
    if fuelHigh < fuelMid then
        fuelHigh, fuelMid = fuelMid, fuelHigh
    end
    lcd.color(face)
    lcd.drawFilledCircle(cx, cy, r)
    local innerRim = r - px(6, scale, 3, 9)
    lcd.color(rim)
    lcd.drawCircle(cx, cy, r)
    lcd.drawCircle(cx, cy, innerRim)
    local startDeg, sweepDeg = 180, 180
    if halfGauge == "left" then
        startDeg, sweepDeg = 180, 90
    elseif halfGauge == "right" then
        startDeg, sweepDeg = 360, -90
    end
    for i = 0, 4 do
        local deg = startDeg + i * (sweepDeg / 4)
        local major = i == 0 or i == 2 or i == 4
        local x1, y1 = polarPoint(cx, cy, deg, r - px(major and 10 or 8, scale, 5, 14))
        local x2, y2 = polarPoint(cx, cy, deg, r - px(major and 34 or 24, scale, 14, 40))
        local tickPct = i * 25
        lcd.color(gaugeColor(c, tickPct, lowGood, fuelMid, fuelHigh))
        drawHeavyLine(x1, y1, x2, y2)
    end
    setFontSize("small")
    lcd.color(gaugeText)
    local labelWeight = r < 120 and 1 or preset(1, 2, 3)
    leftText = leftText or "E"
    midText = midText or "1/2"
    rightText = rightText or "F"
    local labelR = r - px(48, scale, 30, 62)
    local labelH = math.max(1, math.floor((verticalSide and labelR or r) * 0.24))
    setFittingFont("small", leftText .. midText .. rightText, r * 1.7, labelH)
    if verticalSide and r >= 60 then
        drawGaugeLabel(cx, cy, leftText, startDeg, labelR, mainLeft, mainW, topY, cutY, labelWeight)
        if getTextH(midText) <= labelH then
            drawGaugeLabel(cx, cy, midText, startDeg + sweepDeg / 2, labelR, mainLeft, mainW, topY, cutY, labelWeight)
        end
        drawGaugeLabel(cx, cy, rightText, startDeg + sweepDeg, labelR, mainLeft, mainW, topY, cutY, labelWeight)
    elseif not verticalSide and r >= 60 then
        drawGaugeLabel(cx, cy, leftText, 180, r - px(56, scale, 34, 68), mainLeft, mainW, topY, cutY, labelWeight)
        drawGaugeLabel(cx, cy, midText, 270, r - px(70, scale, 44, 82), mainLeft, mainW, topY, cutY, labelWeight)
        drawGaugeLabel(cx, cy, rightText, 360, r - px(56, scale, 34, 68), mainLeft, mainW, topY, cutY, labelWeight)
    end
    local needleDeg = startDeg + pct * sweepDeg / 100
    local nx, ny = polarPoint(cx, cy, needleDeg, math.floor(r * 0.86))
    local needleLift = px(4, scale, 3, 6)
    local hubY = cy - needleLift
    ny = ny - needleLift
    lcd.color(red)
    drawHeavyLine(cx, hubY, nx, ny)
    lcd.drawFilledCircle(cx, hubY, px(9, scale, 6, 12))
    lcd.color(face)
    lcd.drawFilledCircle(cx, hubY, px(4, scale, 2, 6))
    if type(lcd.setClipping) == "function" then
        lcd.setClipping()
    end
    lcd.color(rim)
    if verticalSide then
        local seamX = halfGauge == "left" and (mainLeft + mainW - 1) or mainLeft
        drawHeavyLine(seamX, math.max(topY, cy - r + px(8, scale, 4, 12)), seamX, cutY)
        if halfGauge == "left" then
            drawHeavyLine(math.max(mainLeft, cx - r), cutY, seamX, cutY)
        else
            drawHeavyLine(seamX, cutY, math.min(mainLeft + mainW - 1, cx + r), cutY)
        end
    else
        lcd.drawLine(cx - r + px(10, scale, 5, 16), cutY, cx + r - px(10, scale, 5, 16), cutY)
    end
    if showPercent then
        if footerText then packVoltage = nil end
        local percentText = footerText or (splitFooter and (tostring(math.floor(pct + 0.5)) .. "%")
        or (T(w, batteryGauge and "Batt" or "Dash Fuel") .. " " .. tostring(math.floor(pct + 0.5)) .. "%")
        )
        local footerMaxH = math.max(12, percentReserve - 1)
        local footerMaxW = math.max(1, mainW - labelWeight * 2)
        if not (splitFooter and packVoltage) then
            if verticalSide and pairedFooterFont then
                setExactFont(pairedFooterFont)
            else
                setFittingFont("huge", percentText, footerMaxW, footerMaxH)
            end
        end
        local percentColor = gaugeColor(c, pct, lowGood, fuelMid, fuelHigh)
        lcd.color(percentColor)
        if splitFooter and packVoltage then
            local voltageText = string.format("%.2fV", packVoltage)
            local inset = px(12, scale, 6, 18)
            if verticalSide and pairedFooterFont then
                setExactFont(pairedFooterFont)
            else
                setFittingFont("huge",
                    voltageText .. percentText,
                    largeFooter and math.max(1, mainW - 2) or (mainW - inset * 2),
                    footerMaxH)
            end
            local inset = largeFooter and px(5, scale, 3, 6) or inset
            percentText = fitText(percentText, math.max(0,
                mainW - inset * 2 - (getTextW(voltageText) or 0) - px(5, scale, 3, 8) - labelWeight * 2))
            local voltageW = getTextW(voltageText) or 0
            local percentW = getTextW(percentText) or 0
            local footerTextH = getTextH(percentText)
            local percentY = math.max(cutY,
                bottomY - footerTextH - px(6, scale, 4, 8))
            local voltageX, percentX
            if largeFooter then
                local edgeInset = px(5, scale, 3, 6)
                voltageX = mainLeft + edgeInset
                percentX = mainLeft + mainW - percentW - edgeInset
            else
                voltageX = verticalSide and (mainLeft + px(5, scale, 3, 8)) or (mainLeft + inset)
                percentX = verticalSide and (mainLeft + mainW - percentW - px(5, scale, 3, 8))
                    or (mainLeft + mainW - inset - percentW)
            end
            lcd.color(voltageColor or percentColor)
            drawHeavyText(voltageX, percentY, voltageText, labelWeight)
            lcd.color(percentColor)
            drawHeavyText(percentX, percentY, percentText, labelWeight)
            if not verticalSide then
                local gap = px(5, scale, 3, 8)
                drawFooterCurrent(w, c, scale, voltageX + voltageW + gap,
                    percentX - gap, percentY, footerTextH, cx)
            end
        else
            percentText = fitText(percentText, footerMaxW)
            local footerTextH = getTextH(percentText)
            local percentY = math.max(cutY,
                bottomY - footerTextH - px(6, scale, 4, 8))
            if verticalSide then
                local textW = getTextW(percentText) or 0
                local footerCenter = halfGauge == "left" and (cx - math.floor(r / 2))
                    or (mainLeft + math.floor(mainW / 2))
                local textX = clamp(footerCenter - math.floor(textW / 2),
                    mainLeft, mainLeft + mainW - textW - labelWeight)
                drawHeavyText(textX, percentY, percentText, labelWeight)
            else
                drawHeavyText(cx - math.floor((getTextW(percentText) or 0) / 2), percentY, percentText, labelWeight)
            end
            if batteryGauge and packVoltage then
                local voltageText = string.format("%.2fV", packVoltage)
                setFittingFont("huge", voltageText, mainW, footerMaxH)
                lcd.color(voltageColor or percentColor)
                local voltageY = percentY + px(42, scale, 28, 50)
                drawHeavyText(cx - math.floor((getTextW(voltageText) or 0) / 2), voltageY, voltageText, labelWeight)
            end
        end
    elseif showCurrent then
        drawFooterCurrent(w, c, scale, mainLeft + 1, mainLeft + mainW - 1,
            bottomY - percentReserve, percentReserve, cx)
    end
end
local function drawCardInline(c, scale, x, y, width, height, pad, label, value, color)
    local weight = currentFontSetting == 3 and 1 or 0
    setFittingFont("small", tostring(value or ""), width - pad * 2 - weight,
        math.max(1, height - 2))
    if currentFont == fontXL and (label or ""):find("[\228-\233]") then setAvailableFont(fontL, fontS) end
    lcd.color(color or c.text)
    value = fitText(value, width - pad * 2)
    local valueW = getTextW(value) or 0
    local textY = y + math.max(1, math.floor((height - getTextH(value)) / 2))
    drawText(x + pad, textY, fitText(label or "", math.max(0, width - pad * 3 - valueW)))
    if weight > 0 then drawHeavyText(x + width - pad - valueW - weight, textY, value, weight)
    else drawText(x + width - pad - valueW, textY, value) end
end

local function drawCardV2(c, scale, x, y, width, height, label, value, color)
    if height <= 0 or width <= 0 then return end
    local pad = px(8, scale, 4, 12)
    roundPanel(x, y, width, height, c.panel, c.outline)
    drawCardInline(c, scale, x, y, width, height, pad, label, value or "--", color)
end

local function drawCenteredText(text, x, width, y, color, weight)
    weight = weight or 0
    local extent = weight
    text = fitText(text, math.max(0, width - extent))
    lcd.color(color)
    local textX = x + math.floor((width - (getTextW(text) or 0) - extent) / 2)
    if weight > 0 then
        drawHeavyText(textX, y, text, weight)
    else
        drawText(textX, y, text)
    end
end

local function drawTimerCardV2(w, c, scale, x, y, width, height, label)
    if height <= 0 or width <= 0 then return end
    local pad = px(8, scale, 4, 12)
    roundPanel(x, y, width, height, c.panel, c.outline)
    local value = timerText(w)
    local labelText = label or T(w, "Timer")
    local weight = px(2, scale, 1, 3)
    setFontSize("small")
    local minLabelW = math.min(getTextW(labelText) or 0, math.floor(width * 0.45))
    local valueMaxW = math.max(1, width - pad * 3 - minLabelW)
    local valueMaxH = math.max(1, height - 2 - weight * 2)
    setFittingFont("huge", value, math.max(1, valueMaxW - weight), valueMaxH)
    local valueFont = currentFont
    local valueW = getTextW(value) or 0
    local labelW = math.max(0, width - pad * 3 - valueW)
    setFittingFont("small", labelText, labelW, height - 2)
    lcd.color(c.muted)
    drawText(x + pad, y + math.max(1, math.floor((height - getTextH(labelText)) / 2)), fitText(labelText, labelW))
    setExactFont(valueFont)
    valueW = getTextW(value) or 0
    local valueX = math.min(x + width - pad - valueW - weight, x + width - valueW - weight)
    local valueY = y + math.max(1 + weight, math.floor((height - getTextH(value)) / 2))
    lcd.color(c.text)
    drawHeavyText(valueX, valueY, value, weight)
end

local function imageWithinLimit(path)
    local stat = os.stat and os.stat(path)
    if stat and stat.size and stat.size > MAX_MODEL_IMAGE_BYTES then return false, nil, "Image exceeds 350 KiB" end
    local file = io.open(path, "rb")
    if not file then return false, nil, "Image missing" end
    local head = file:read(32) or ""
    local jpeg = head:sub(1, 2) == "\255\216"
    if jpeg then head = head .. (file:read(32768 - #head) or "") end
    file:close()
    local width, height
    if #head >= 24 and head:sub(1, 8) == "\137PNG\r\n\26\n" then
        width, height = string.unpack(">I4I4", head, 17)
    elseif #head >= 26 and head:sub(1, 2) == "BM" then
        width, height = string.unpack("<i4i4", head, 19)
        height = math.abs(height)
    elseif jpeg then
        local pos = 3
        while pos + 8 <= #head and head:byte(pos) == 255 do
            local marker = head:byte(pos + 1)
            if marker == 255 then pos = pos + 1
            else
                local length = string.unpack(">I2", head, pos + 2)
                if length < 2 or pos + 1 + length > #head then break end
                if marker >= 192 and marker <= 207 and marker ~= 196 and marker ~= 200 and marker ~= 204 then
                    height, width = string.unpack(">I2I2", head, pos + 5)
                    break
                end
                pos = pos + 2 + length
            end
        end
    end
    if not width then return false, nil, "Use PNG, BMP or JPEG with a standard image header" end
    if width and (width <= 0 or height <= 0 or width > MAX_MODEL_IMAGE_WIDTH or height > MAX_MODEL_IMAGE_HEIGHT) then
        return false, nil, "Image exceeds 480x320"
    end
    return true, width and (width * height * 4 + 128 * 1024) or MIN_MODEL_IMAGE_RAM
end

local function bitmapMemoryAvailable(needed)
    local fn = system and system.getMemoryUsage
    if type(fn) ~= "function" then return true end
    local ok, memory = pcall(fn)
    if not ok or type(memory) ~= "table" then return true end
    local free = tonumber(memory.luaBitmapsRamAvailable)
    return not free or free >= (needed or MIN_MODEL_IMAGE_RAM)
end

local function bitmapDimensionsWithinLimit(bitmap)
    if not bitmap then return false end
    local function dimension(name)
        local fn = safeMember(bitmap, name)
        if type(fn) ~= "function" then return nil end
        local ok, value = pcall(fn, bitmap)
        return ok and tonumber(value) or nil
    end
    local width, height = dimension("width"), dimension("height")
    return (not width or width <= MAX_MODEL_IMAGE_WIDTH)
        and (not height or height <= MAX_MODEL_IMAGE_HEIGHT)
end

local function bundledBitmap()
    if not defaultIconAttempted and lcd.loadBitmap then
        defaultIconAttempted = true
        local ok, loaded = pcall(lcd.loadBitmap, "SCRIPTS:/MultiDash/MultiDash.png")
        if ok then defaultIconBmp = loaded end
    end
    return defaultIconBmp
end

local function prepareBitmap(w)
    if w.imageFile and w.imageFile ~= "" then
        if w.selectedFile ~= w.imageFile then
            w.selectedBmp, w.selectedFile, w.imageError = nil, w.imageFile, nil
            local ok, allowed, needed, reason = pcall(imageWithinLimit, w.imageFile)
            if not ok then reason, allowed = tostring(allowed), false end
            if not allowed then w.imageError = reason
            elseif not bitmapMemoryAvailable(needed) then w.imageError = "Not enough bitmap memory"
            elseif lcd.loadBitmap then
                local ok, loaded = pcall(lcd.loadBitmap, w.imageFile)
                if ok and bitmapDimensionsWithinLimit(loaded) then w.selectedBmp = loaded
                else w.imageError = "Image missing, invalid or larger than 480x320" end
            end
        end
    else w.selectedBmp, w.selectedFile, w.imageError = nil, nil, nil end
    bundledBitmap()
end
local function modelBitmap(w) return w.selectedBmp or defaultIconBmp end

local function drawTopStatusStripV2(w, c, scale, x, y, width, height, armed)
    if height <= 0 then return end
    roundPanel(x, y, width, height, c.panel, c.outline)
    local pad = px(5, scale, 3, 8)
    local imgPad = px(1, scale, 1, 2)
    local imgW = math.min(height - imgPad * 2, px(87, scale, 42, 90), math.floor(width * 0.28))
    drawBitmapBox(x + imgPad, y + imgPad, imgW, height - imgPad * 2, modelBitmap(w))
    setFontSize("small")
    local armedText = T(w, "ARMED")
    local pillPad = px(16, scale, 10, 22)
    local pillW = clamp((getTextW(armedText) or 0) + pillPad * 2, px(70, scale, 58, 86), math.floor(width * 0.38))
    local textX = x + imgPad + imgW + px(8, scale, 4, 12)
    local textW = math.max(0, width - (textX - x) - pad * 2 - pillW)
    local statusLabel = sourceName(w, w.statusSource)
    if statusLabel and textW > 0 then
        drawStatusBar(w, c, scale, textX, y + imgPad, textW, height - imgPad * 2, statusLabel)
    end
    if armed then
        setFittingFont("small", armedText, pillW - px(8, scale, 4, 10), height - 4)
        local pillH = clamp(getTextH(armedText) + px(8, scale, 5, 10), px(20, scale, 17, 24), height - 4)
        local pillX = x + width - pad - pillW
        local pillY = y + math.floor((height - pillH) / 2)
        roundPanel(pillX, pillY, pillW, pillH, c.warn, c.outline)
        local txt = fitText(armedText, pillW - px(8, scale, 4, 10))
        lcd.color(BLACK)
        drawText(pillX + math.floor((pillW - (getTextW(txt) or 0)) / 2),
            pillY + math.max(1, math.floor((pillH - getTextH(txt)) / 2)), txt)
    end
end

local function drawLinkCardV2(w, c, scale, x, y, width, height)
    local raw, readable = getVal(w, w.rssiSource)
    local online = sourceHasValue(w, w.rssiSource, true, raw, readable)
    local link = online and wholeNumber(filteredValue(w, "link", raw)) or 0
    local unit = sourceUnit(w, w.rssiSource)
    local sourceLabel = sourceName(w, w.rssiSource, "")
    local linkName = string.lower(sourceLabel)
    local percentUnit = unit == "%" or unit:lower():find("percent", 1, true) ~= nil
        or (unit == "" and (linkName:find("lq", 1, true)
            or linkName:find("rqly", 1, true) or linkName:find("quality", 1, true)
            or linkName:find("vfr", 1, true)))
    local col = online and score(w, link, c) or c.neutral
    roundPanel(x, y, width, height, c.panel, c.outline)
    local savedScale = currentTextScale
    local pad = px(8, scale, 4, 12)
    local innerX, innerY = x + 2, y + 2
    local innerW, innerH = math.max(1, width - 4), math.max(1, height - 4)
    roundPanel(innerX, innerY, innerW, innerH, col)
    local label = sourceLabel ~= "" and sourceLabel or T(w, "Link")
    local suffix = percentUnit and "%" or unit
    local txt = online and (tostring(percentUnit and clamp(link, 0, 100) or link) .. suffix) or "--"
    local minText = T(w, "Min") .. ": " .. (w.linkMin ~= nil and (tostring(wholeNumber(w.linkMin)) .. suffix) or "--")
    local maxH = math.max(1, height - 4)
    local usableX, usableW = x + pad, math.max(1, width - pad * 2)
    local linkWeight = savedScale >= TEXT_SCALE_LARGE and 1 or 0
    setFittingFont("large", label .. minText .. txt,
        math.max(1, usableW - linkWeight * 3), maxH)
    local labelNeed = (getTextW(label) or 0) + linkWeight
    local minNeed = (getTextW(minText) or 0) + linkWeight
    local valueNeed = (getTextW(txt) or 0) + linkWeight
    local totalNeed = math.max(1, labelNeed + minNeed + valueNeed)
    local labelW, minW, valueW
    if totalNeed <= usableW then
        local share = math.floor((usableW - totalNeed) / 3)
        labelW, minW = labelNeed + share, minNeed + share
        valueW = usableW - labelW - minW
    else
        valueW = math.min(valueNeed, math.max(1, usableW - 2))
        local remaining = math.max(2, usableW - valueW)
        labelW = math.max(1, math.floor(remaining * labelNeed / math.max(1, labelNeed + minNeed)))
        minW = math.max(1, remaining - labelW)
    end
    local textY = y + math.max(1, math.floor((height - getTextH(txt)) / 2))
    local foreground = BLACK
    drawCenteredText(label, usableX, labelW, textY, foreground, linkWeight)
    drawCenteredText(minText, usableX + labelW, minW, textY, foreground, linkWeight)
    drawCenteredText(txt, usableX + labelW + minW, valueW, textY,
        foreground, linkWeight)
end

local function drawBatteryTowerV2(w, c, scale, x, y, width, height, info)
    local pad = px(12, scale, 6, 18)
    local largeFooter = currentTextScale >= TEXT_SCALE_LARGE
    local footerH = math.min(math.max(1, height - 1), gaugeFooterHeight())
    local bodyH = math.max(1, height - footerH - pad * 2)
    local capW = px(11, scale, 7, 16)
    local capGap = px(3, scale, 2, 5)
    local batteryW = math.max(1, width - pad * 2 - capW - capGap)
    local batteryH = math.max(1, math.min(math.floor(bodyH * 0.94), math.floor(batteryW * 0.38)))
    local bx = x + pad
    local by = y + pad + math.floor((bodyH - batteryH) / 2)
    local segments = 8
    local gap = px(3, scale, 1, 5)
    local innerX, innerY = bx + 4, by + 4
    local innerW, innerH = math.max(1, batteryW - 8), math.max(1, batteryH - 8)
    local segW = math.floor((innerW - (segments - 1) * gap) / segments)
    local slices = batteryIconSlicesFor(info.ratio, segments)
    roundPanel(bx, by, batteryW, batteryH, c.bg, c.outline)
    for i = 1, segments do
        local filled = i <= slices
        lcd.color(filled and info.color or c.batteryEmpty)
        lcd.drawFilledRectangle(innerX + (i - 1) * (segW + gap), innerY, segW, innerH)
    end
    lcd.color(c.outline)
    lcd.drawFilledRectangle(bx + batteryW + capGap, by + math.floor(batteryH * 0.28), capW, math.floor(batteryH * 0.44))
    local vText = string.format("%.2fV", info.raw)
    local pText = info.needsCells and T(w, "SET CELLS")
        or (info.percent ~= nil and string.format("%d%%", math.floor(info.percent + 0.5)) or "--")
    local weight = currentFontSetting == 3 and 2 or 0
    local footerW = math.max(1, width - pad * 2 - weight * 2 - px(5, scale, 3, 8))
    if largeFooter then
        setFittingFont("huge", vText .. pText, footerW,
            math.max(1, footerH - px(2, scale, 1, 3)))
    else
        setFittingFont("large", vText .. pText, footerW,
            math.max(1, footerH - px(4, scale, 2, 6)))
    end
    vText = fitText(vText, math.max(1, footerW - (getTextW(pText) or 0)))
    local vW, pW = getTextW(vText) or 0, getTextW(pText) or 0
    local footerTextH = getTextH(vText)
    local footerY = largeFooter and (y + height - footerTextH - px(6, scale, 4, 8))
        or (y + height - footerH + px(4, scale, 2, 8))
    local vX, pX = x + pad, x + width - pad - pW - weight
    lcd.color(info.color)
    if weight > 0 then
        drawHeavyText(vX, footerY, vText, weight)
        drawHeavyText(pX, footerY, pText, weight)
    else
        drawText(vX, footerY, vText)
        drawText(pX, footerY, pText)
    end
    gap = px(5, scale, 3, 8)
    drawFooterCurrent(w, c, scale, vX + vW + gap, pX - gap, footerY, footerTextH,
        x + math.floor(width / 2))
end

local function drawMiniBattery(c, scale, x, y, width, height, info)
    local capW = clamp(math.floor(height * 0.18), px(5, scale, 3, 7), px(15, scale, 9, 18))
    local capGap = clamp(math.floor(height * 0.05), 1, px(4, scale, 2, 6))
    local bodyW = math.max(1, width - capW - capGap)
    roundPanel(x, y, bodyW, height, c.bg, c.outline)
    local inset = clamp(math.floor(height * 0.12), px(3, scale, 2, 4), px(7, scale, 5, 9))
    local gap = clamp(math.floor(height * 0.06), 1, px(5, scale, 3, 6))
    local segments = 8
    local innerW = math.max(1, bodyW - inset * 2)
    local segmentW = math.max(1, math.floor((innerW - gap * (segments - 1)) / segments))
    local slices = batteryIconSlicesFor(info.ratio, segments)
    for i = 1, segments do
        lcd.color(i <= slices and info.color or c.batteryEmpty)
        lcd.drawFilledRectangle(x + inset + (i - 1) * (segmentW + gap), y + inset,
            segmentW, math.max(1, height - inset * 2))
    end
    lcd.color(c.outline)
    lcd.drawFilledRectangle(x + bodyW + capGap, y + math.floor(height * 0.28),
        capW, math.max(1, math.floor(height * 0.44)))
end

local function drawDualFooterValue(scale, x, y, width, height, value, detail, color)
    local pad = px(4, scale, 2, 6)
    local gap = px(2, scale, 1, 3)
    local weight = preset(0, 1, 2)
    setFittingFont("small", detail, width - pad * 2, math.floor(height * 0.38))
    local detailFont = currentFont
    local detailH = getTextH(detail)
    local valueH = math.max(1, height - pad * 2 - gap - detailH)
    setFittingFont("huge", value, width - pad * 2 - weight, valueH)
    local valueTextH = getTextH(value)
    local top = y + math.max(pad, math.floor((height - valueTextH - gap - detailH) / 2))
    drawCenteredText(value, x + pad, width - pad * 2, top, color, weight)
    setExactFont(detailFont)
    drawCenteredText(detail, x + pad, width - pad * 2, top + valueTextH + gap, color, weight)
end

local function drawDualBatteryCockpitV2(w, c, scale, x, y, width, height)
    local info = dualPowerInfo(w, c)
    roundPanel(x, y, width, height, c.panel, c.outline)
    local pad = px(6, scale, 3, 9)
    local gap = px(8, scale, 4, 12)
    local contentY = y + pad
    local contentH = math.max(1, y + height - pad - contentY)
    local contentX, contentW = x + pad, width - pad * 2

    local footerH = math.min(math.max(1, contentH - 1), gaugeFooterHeight() + 18)
    local footerY = contentY + contentH - footerH
    local gaugeW = math.floor(contentW / 2)
    local secondW = contentW - gaugeW
    local gaugeBoxH = math.max(1, footerY - gap - contentY)
    roundPanel(contentX, contentY, contentW, gaugeBoxH, c.panelAlt, c.outline)
    lcd.color(c.outline)
    lcd.drawFilledRectangle(contentX + gaugeW, contentY + 1, 1, math.max(1, gaugeBoxH - 2))
    local labelY = contentY + pad
    setFittingFont("small", T(w, "Battery 1"), math.min(gaugeW, secondW) - pad * 2,
        math.max(1, gaugeBoxH - pad * 2))
    local labelH = getTextH(T(w, "Battery 1"))
    drawCenteredText(T(w, "Battery 1"), contentX + pad, gaugeW - pad * 2,
        labelY, c.muted, px(1, scale, 1, 2))
    drawCenteredText(T(w, "Battery 2"), contentX + gaugeW + pad,
        secondW - pad * 2, labelY, c.muted, px(1, scale, 1, 2))

    local gaugeTop = labelY + labelH + px(3, scale, 2, 5)
    local gaugeBottom = contentY + gaugeBoxH - pad
    local gaugeAreaH = math.max(1, gaugeBottom - gaugeTop)
    local availableW = math.min(gaugeW, secondW) - pad * 2
    local iconH = math.max(px(20, scale, 17, 26),
        math.min(math.floor(gaugeAreaH * 0.98), math.floor(availableW * 0.47)))
    iconH = math.min(iconH, gaugeAreaH)
    local iconW = math.min(availableW, math.floor(iconH * 3.7))
    local iconY = gaugeTop + math.max(0, math.floor((gaugeAreaH - iconH) / 2))
    drawMiniBattery(c, scale, contentX + math.floor((gaugeW - iconW) / 2),
        iconY, iconW, iconH, info[1])
    drawMiniBattery(c, scale, contentX + gaugeW + math.floor((secondW - iconW) / 2),
        iconY, iconW, iconH, info[2])

    local centerW = math.floor(contentW * 0.34)
    local sideW = math.floor((contentW - centerW) / 2)
    local rightW = contentW - centerW - sideW
    local compactFooter = sideW < 115
    roundPanel(contentX, footerY, contentW, footerH, c.bg, c.outline)
    lcd.color(c.outline)
    lcd.drawFilledRectangle(contentX + sideW, footerY + 1, 1, math.max(1, footerH - 2))
    lcd.drawFilledRectangle(contentX + sideW + centerW, footerY + 1, 1, math.max(1, footerH - 2))
    lcd.color(info.color)
    lcd.drawFilledRectangle(contentX + sideW + 1, footerY + 1,
        math.max(1, centerW - 1), px(3, scale, 2, 4))

    local firstValue = info[1].online and string.format("%.2fV", info[1].raw) or "--"
    local firstDetail = info[1].needsCells and T(w, "SET CELLS") or (info[1].online
        and string.format(compactFooter and "%.2f/C %d%%" or "%.2fV/C %d%%",
            info[1].perCell, math.floor(info[1].percent + 0.5))
        or T(w, "NO SENSOR"))
    local secondValue = info[2].online and string.format("%.2fV", info[2].raw) or "--"
    local secondDetail = info[2].needsCells and T(w, "SET CELLS") or (info[2].online
        and string.format(compactFooter and "%.2f/C %d%%" or "%.2fV/C %d%%",
            info[2].perCell, math.floor(info[2].percent + 0.5))
        or T(w, "NO SENSOR"))
    local totalValue = info.total and string.format("%.2fV", info.total) or "--"
    local totalDetail = info.total
        and (compactFooter and (tostring(info.cells) .. "S " .. T(w, "Series"))
            or (tostring(info.cells) .. "S " .. string.format("%.2fV/C ", info.deltaPerCell or 0)
                .. T(w, "Diff")))
        or T(w, "WAITING")
    drawDualFooterValue(scale, contentX, footerY, sideW, footerH,
        firstValue, firstDetail, info[1].online and info[1].color or c.bad)
    drawDualFooterValue(scale, contentX + sideW, footerY, centerW, footerH,
        totalValue, totalDetail, info.total and info.color or c.bad)
    drawDualFooterValue(scale, contentX + sideW + centerW, footerY, rightW, footerH,
        secondValue, secondDetail, info[2].online and info[2].color or c.bad)
end

local function drawPowerCockpitV2(w, c, scale, x, y, width, height, halfGauge, forceGauge, pairedMainW, info)
    info = info or powerInfo(w, c)
    roundPanel(x, y, width, height, c.panel, c.outline)
    local sliced = halfGauge == "left" or halfGauge == "right"
    local pad = sliced and px(5, scale, 3, 8) or px(8, scale, 4, 12)
    local title = info.fuelMode and T(w, "Fuel") or T(w, "Battery")
    local titleY = y + px(5, scale, 3, 8)
    setFittingFont("small", title, width - pad * 2, math.max(1, height - pad * 2))
    local titleFont = currentFont
    local titleBottom = titleY + getTextH(title) + px(3, scale, 2, 5)
    local innerX = x + pad
    local innerY = y + (sliced and px(12, scale, 8, 16) or px(18, scale, 12, 24))
    innerY = math.max(innerY, titleBottom + (sliced and 3 or 0))
    local innerW, innerBottom = width - pad * 2, y + height - pad
    if pairedMainW then
        innerW = math.min(innerW, pairedMainW)
        if halfGauge == "left" then innerX = x + width - pad - innerW end
    end
    if info.fuelMode or tonumber(w.batteryStyle) == 2 or forceGauge then
        local gaugeValue = info.percent or 0
        local gaugeShift = sliced and 3 or 0
        local leftText, midText, rightText
        local footerText = not info.online and T(w, "NO SENSOR")
            or (info.needsCells and T(w, "SET CELLS") or nil)
        local packVoltage = info.raw
        if info.fuelMode then packVoltage = info.voltage end
        if not info.online then packVoltage = nil end
        if not info.fuelMode then leftText, midText, rightText = "0", "50", "100" end
        drawFuelGauge(w, c, scale, innerX, innerW, innerY - gaugeShift, innerBottom - gaugeShift, gaugeValue,
            width > height and 1.22 or 1.06, x + math.floor(width / 2), innerBottom - gaugeShift,
            not info.fuelMode, packVoltage, info.color, true, nil, nil, nil, footerText,
            leftText, midText, rightText, halfGauge)
    else
        drawBatteryTowerV2(w, c, scale, innerX, innerY + 10, innerW, innerBottom - innerY - 10, info)
    end
    setExactFont(titleFont)
    lcd.color(c.muted)
    drawText(x + pad, titleY, fitText(title, width - pad * 2))
end

local function formatRpmScale(value)
    value = math.floor((tonumber(value) or 0) + 0.5)
    if value >= 1000 then return tostring(math.floor(value / 1000 + 0.5)) .. "K" end
    return tostring(value)
end

local function drawRpmCockpitV2(w, c, scale, x, y, width, height, halfGauge, pairedMainW, rpm)
    local maxRpm = clamp(math.floor(tonumber(w.rpmMax) or 8000), 1000, 50000)
    local warnRpm = clamp(math.floor(tonumber(w.rpmWarn) or maxRpm * 0.8), 0, maxRpm)
    local online = rpm ~= nil
    rpm = rpm or 0
    local pct = clamp(rpm * 100 / maxRpm, 0, 100)
    local warnPct = warnRpm * 100 / maxRpm
    local col = not online and c.bad
        or (rpm >= maxRpm and c.bad or (rpm >= warnRpm and c.warn or c.good))
    roundPanel(x, y, width, height, c.panel, c.outline)
    local sliced = halfGauge == "left" or halfGauge == "right"
    local pad = sliced and px(5, scale, 3, 8) or px(8, scale, 4, 12)
    setFontSize("small")
    lcd.color(c.muted)
    local title = T(w, "RPM")
    local titleY = y + px(5, scale, 3, 8)
    setFittingFont("small", title, width - pad * 2, math.max(1, height - pad * 2))
    title = fitText(title, width - pad * 2)
    drawText(x + width - pad - (getTextW(title) or 0), titleY, title)
    local topPad = halfGauge == "right" and px(12, scale, 8, 16) or px(18, scale, 12, 24)
    local gaugeShift = sliced and 3 or 0
    local gaugeTop = math.max(y + topPad - gaugeShift,
        titleY + getTextH(title) + px(3, scale, 2, 5))
    local innerW = pairedMainW and math.min(width - pad * 2, pairedMainW) or (width - pad * 2)
    drawFuelGauge(w, c, scale, x + pad, innerW, gaugeTop, y + height - pad - gaugeShift,
        pct, width > height and 1.22 or 1.06, x + math.floor(width / 2), y + height - pad - gaugeShift,
        false, nil, col, false, true, warnPct, 100,
        online and (formatValue(rpm) .. " " .. T(w, "RPM")) or T(w, "NO SENSOR"),
        "0", formatRpmScale(maxRpm / 2), formatRpmScale(maxRpm), halfGauge)
end

local function drawGaugePairV2(w, c, scale, x, y, width, height)
    local gaugeW = math.floor(width / 2)
    local pad = px(5, scale, 3, 8)
    local mainW = math.max(1, math.min(gaugeW, width - gaugeW) - pad * 2)
    local span = math.max(1, height - pad - px(12, scale, 8, 16))
    local footerH = math.min(math.max(1, span - 1), gaugeFooterHeight())
    local radius = math.max(1, math.min(mainW - 1, math.floor((span - footerH) * 0.98)))
    local info = powerInfo(w, c)
    local powerValue = info.percent or 0
    local powerText = string.format("%.2fV", info.raw) .. tostring(math.floor(powerValue + 0.5)) .. "%"
    if not info.online then powerText = T(w, "NO SENSOR")
    elseif info.needsCells then powerText = T(w, "SET CELLS") end
    local measuredRpm, rpmReadable = getVal(w, w.rpmSource)
    local rpm = sourceHasValue(w, w.rpmSource, true, measuredRpm, rpmReadable)
        and math.max(0, filteredValue(w, "rpm", measuredRpm)) or nil
    local rpmText = rpm ~= nil and (formatValue(rpm) .. " " .. T(w, "RPM")) or T(w, "NO SENSOR")
    local footerMaxH = math.max(12, footerH - 1)
    local inset = math.max(px(5, scale, 3, 7), math.floor(radius * 0.06))
    local batteryMaxW = math.max(1, mainW - inset * 2)
    local rpmMaxW = math.max(1, mainW - inset * 2)
    local textSetting = currentTextScale >= TEXT_SCALE_LARGE and 3
        or (currentTextScale <= TEXT_SCALE_SMALL and 1 or 2)
    local ladders = mainW < 180 and compactPairedFonts or widePairedFonts
    for i = 1, #ladders[textSetting] do
        local font = ladders[textSetting][i]
        if font ~= nil then
            setExactFont(font)
            if textFits(powerText, batteryMaxW, footerMaxH) and textFits(rpmText, rpmMaxW, footerMaxH) then
                pairedFooterFont = font
                break
            end
        end
    end
    if pairedFooterFont == nil then
        setFittingFont("small", powerText .. rpmText, math.min(batteryMaxW, rpmMaxW), footerMaxH)
        pairedFooterFont = currentFont
    end
    drawPowerCockpitV2(w, c, scale, x, y, gaugeW, height, "left", true, mainW, info)
    drawRpmCockpitV2(w, c, scale, x + gaugeW, y, width - gaugeW, height, "right", mainW, rpm)
    pairedFooterFont = nil
end

local function flightSource(w, index)
    if index == 1 then return w.inFlight1Source, T(w, "Stat 1") end
    if index == 2 then return w.inFlight2Source, T(w, "Stat 2") end
    if index == 3 then return w.inFlight3Source, T(w, "Stat 3") end
    return w.inFlight4Source, T(w, "Stat 4")
end

local function telemetrySource(w, index)
    if index == 1 then return w.field1Source, T(w, "Tlm 1") end
    if index == 2 then return w.field2Source, T(w, "Tlm 2") end
    if index == 3 then return w.field3Source, T(w, "Tlm 3") end
    return w.telemetry4Source, T(w, "Tlm 4")
end

local function drawRailItem(w, c, scale, x, cursor, width, height, kind, label, value, color)
    if kind == "link" then
        drawLinkCardV2(w, c, scale, x, cursor, width, height)
    elseif kind == "timer" then
        drawTimerCardV2(w, c, scale, x, cursor, width, height, label)
    else
        drawCardV2(c, scale, x, cursor, width, height, label, value, color)
    end
    return cursor + height
end

local function drawRailV2(w, c, scale, x, y, width, height, flightMode)
    local compact = height < px(230, scale, 168, 250)
    local gap = compact and 1 or px(3, scale, 1, 5)
    local cursor = y
    if flightMode then
        local showCurrent = sourceConfigured(w.currentSource)
        local showRpm = sourceConfigured(w.rpmSource)
        local rowCount = (showCurrent and 1 or 0) + (showRpm and 1 or 0)
            + (w.inFlight1Source and 1 or 0) + (w.inFlight2Source and 1 or 0)
            + (w.inFlight3Source and 1 or 0) + (w.inFlight4Source and 1 or 0)
        local denseRows = compact and rowCount > 4
        local rowGap = denseRows and math.max(1, gap - 1) or gap
        local timerH = denseRows and px(58, scale, 40, 64) or px(64, scale, 46, 72)
        local rowAreaH = math.max(0, height - timerH - rowGap)
        local rowH = rowCount > 0 and math.max(1,
            math.floor((rowAreaH - rowGap * (rowCount - 1)) / rowCount)) or 0
        local function row(src, label, value)
            drawCardV2(c, scale, x, cursor, width, rowH, sourceName(w, src, label), value, c.text)
            cursor = cursor + rowH + rowGap
        end
        if showCurrent then
            row(w.currentSource, T(w, "Current"), currentText(w))
        end
        if showRpm then
            local rpm = liveValue(w, w.rpmSource)
            row(w.rpmSource, T(w, "RPM"), rpm ~= nil and formatValue(filteredValue(w, "rpm", rpm)) or "--")
        end
        for i = 1, 4 do
            local src, label = flightSource(w, i)
            if src then
                row(src, label, sourceText(w, src))
            end
        end
        drawTimerCardV2(w, c, scale, x, y + height - timerH, width, timerH, T(w, "Timer"))
        return
    end
    local currentInRail = sourceConfigured(w.currentSource)
        and (w.powerProfile == 2 or w.powerProfile == 3)
    local rpmInRail = sourceConfigured(w.rpmSource)
        and w.powerProfile ~= 3
    local telemetryRows = (w.field1Source and 1 or 0) + (w.field2Source and 1 or 0)
        + (w.field3Source and 1 or 0) + (w.telemetry4Source and 1 or 0)
    local count = 2 + (currentInRail and 1 or 0) + (rpmInRail and 1 or 0) + telemetryRows
    local availableH = math.max(1, height - gap * (count - 1))
    local unitH = math.max(1, math.floor(availableH / count))
    local extra = availableH - unitH * count
    local linkH = unitH + math.floor(extra / 2)
    local timerH = unitH + extra - math.floor(extra / 2)
    cursor = drawRailItem(w, c, scale, x, cursor, width, linkH, "link") + gap
    cursor = drawRailItem(w, c, scale, x, cursor, width, timerH, "timer", flightCountText(w)) + gap
    if currentInRail then
        cursor = drawRailItem(w, c, scale, x, cursor, width, unitH, "card", T(w, "Current"),
            currentText(w), c.secondary) + gap
    end
    if rpmInRail then
        local rpm = liveValue(w, w.rpmSource)
        cursor = drawRailItem(w, c, scale, x, cursor, width, unitH, "card",
            sourceName(w, w.rpmSource, T(w, "RPM")),
            rpm ~= nil and formatValue(filteredValue(w, "rpm", rpm)) or "--", c.secondary) + gap
    end
    for i = 1, 4 do
        local src, label = telemetrySource(w, i)
        if src then
            cursor = drawRailItem(w, c, scale, x, cursor, width, unitH, "card",
                sourceName(w, src, label), sourceText(w, src), c.text) + gap
        end
    end
end

local function drawMainV2(w, c, scale, scrW, scrH, telemetryOk)
    lcd.color(c.bg)
    lcd.drawFilledRectangle(0, 0, scrW, scrH)
    local margin = px(10, scale, 5, math.floor(scrW * 0.035))
    local gap = px(7, scale, 4, 10)
    local railW = railWidthFor(scrW)
    local powerW = scrW - margin * 2 - gap - railW
    if powerW < scrW * 0.52 then
        railW = math.floor(scrW * 0.32)
        powerW = scrW - margin * 2 - gap - railW
    end
    local showRpmGauge = w.powerProfile == 3
    local dualMode = w.powerProfile == 2
    local modelH = px(preset(44, 48, 58), scale,
        preset(40, 44, 50), preset(56, 64, 74))
    local modelGap = px(5, scale, 3, 7)
    local gaugeY = margin + modelH + modelGap
    local gaugeH = scrH - margin - gaugeY
    drawTopStatusStripV2(w, c, scale, margin, margin, powerW, modelH, w.armSeenAt ~= nil)
    if dualMode then
        drawDualBatteryCockpitV2(w, c, scale, margin, gaugeY, powerW, gaugeH)
    elseif showRpmGauge then
        drawGaugePairV2(w, c, scale, margin, gaugeY, powerW, gaugeH)
    else
        drawPowerCockpitV2(w, c, scale, margin, gaugeY, powerW, gaugeH)
    end
    drawRailV2(w, c, scale, margin + powerW + gap, margin, railW, scrH - margin * 2, false)
    if not telemetryOk then drawNoTelemetry(w, c, scrW, scrH) end
end

local function drawInFlightV2(w, c, scale, scrW, scrH)
    lcd.color(c.bg)
    lcd.drawFilledRectangle(0, 0, scrW, scrH)
    local compact = scrH < px(250, scale, 190, 280)
    local margin = compact and px(7, scale, 4, 9) or px(9, scale, 4, math.floor(scrW * 0.035))
    local gap = compact and px(5, scale, 3, 7) or px(7, scale, 4, 10)
    local showRpmGauge = w.powerProfile == 3
    local dualMode = w.powerProfile == 2
    local linkH = showRpmGauge and px(preset(42, 46, 56), scale,
            preset(38, 42, 48), preset(50, 54, 68))
        or (compact and px(preset(42, 46, 56), scale,
                preset(38, 42, 48), preset(50, 52, 68))
            or px(preset(50, 58, 68), scale,
                preset(42, 44, 54), preset(62, 70, 84)))
    drawLinkCardV2(w, c, scale, margin, margin, scrW - margin * 2, linkH)
    local top = margin + linkH + gap
    local railW = railWidthFor(scrW)
    local powerW = scrW - margin * 2 - gap - railW
    local contentH = scrH - top - margin
    if dualMode then
        drawDualBatteryCockpitV2(w, c, scale, margin, top, powerW, contentH)
    elseif showRpmGauge then
        drawGaugePairV2(w, c, scale, margin, top, powerW, contentH)
    else
        drawPowerCockpitV2(w, c, scale, margin, top, powerW, contentH)
    end
    drawRailV2(w, c, scale, margin + powerW + gap, top, railW, scrH - top - margin, true)
end

local function drawCompact(w, c, scrW, scrH)
    lcd.color(c.bg)
    lcd.drawFilledRectangle(0, 0, scrW, scrH)
    local margin = math.min(4, math.floor(math.min(scrW, scrH) / 8))
    if scrW < 70 or scrH < 24 then drawSizePrompt(w, c, 0.45, scrW, scrH); return end
    local rows = scrH >= 100 and 3 or (scrH >= 58 and 2 or 1)
    local height = math.max(1, math.floor((scrH - margin * 2 - (rows - 1) * 2) / rows))
    local value, valid = powerValue(w, w.powerProfile == 4 and (w.field4Source or w.batterySource) or w.batterySource)
    local powerText = valid and (w.powerProfile == 4 and (formatValue(value) .. "%") or string.format("%.2fV", value)) or "--"
    if w.powerProfile == 2 then
        local second, secondOk = telemetry.scaled(w, w.battery2Source, "V")
        powerText = powerText .. " / " .. (secondOk and string.format("%.2fV", second) or "--")
    elseif w.powerProfile == 3 then
        local rpm, rpmOk = getVal(w, w.rpmSource)
        powerText = powerText .. " / " .. (rpmOk and formatValue(rpm) or "--") .. " RPM"
    end
    drawCardV2(c, 0.45, margin, margin, scrW - margin * 2, height,
        T(w, w.powerProfile == 4 and "Fuel" or "Battery"), powerText, valid and c.text or c.bad)
    if rows >= 2 then
        if w.telemetryOnline then drawLinkCardV2(w, c, 0.45, margin, margin + height + 2, scrW - margin * 2, height)
        else drawCardV2(c, 0.45, margin, margin + height + 2, scrW - margin * 2, height, T(w, "NO TELEMETRY"), "--", c.bad) end
    end
    if rows >= 3 then drawTimerCardV2(w, c, 0.45, margin, margin + (height + 2) * 2, scrW - margin * 2, height) end
end
local function drawPostFlight(w, c, scale, scrW, scrH)
    lcd.color(c.bg)
    lcd.drawFilledRectangle(0, 0, scrW, scrH)
    local margin = math.min(4, math.floor(scrH / 8))
    local width = scrW - margin * 2
    local showTable = scrH >= 236 and scrW >= 240
    local headerH = showTable and math.min(58, math.floor(scrH * 0.15)) or scrH - margin * 2
    drawCardV2(c, scale, margin, margin, width, headerH,
        T(w, "Flight summary") .. " / " .. flightCountText(w),
        formatTime(clamp(math.floor(w.flightTime or 0), 0, 359999)), c.text)
    if not showTable then return end
    local count = 0
    for i = 1, #flightStatSources do if w.flightStats and w.flightStats[i] then count = count + 1 end end
    local top = margin + headerH + 2
    local rowH = math.floor((scrH - top - margin) / (count + 1))
    local nameW, valueW = math.floor(width * 0.50), math.floor(width * 0.25)
    setFittingFont("small", "0", nil, rowH - 2)
    local rowFont = currentFont
    local function cell(text, x, cellW, y, color)
        setExactFont(rowFont)
        if not textFits(text, cellW - 8, rowH - 2) then
            setFittingFont("small", text, cellW - 8, rowH - 2)
        end
        text = fitText(text, cellW - 8)
        local height = getTextH(text)
        if height > rowH - 2 then return end
        lcd.color(color)
        drawText(x + 4, y + math.floor((rowH - height) / 2), text)
    end
    cell(T(w, "Sensor"), margin, nameW, top, c.muted)
    cell(T(w, "Min"), margin + nameW, valueW, top, c.muted)
    cell(T(w, "Max"), margin + nameW + valueW, valueW, top, c.muted)
    for i = 1, #flightStatSources do
        local stat = w.flightStats and w.flightStats[i]
        if stat then
            top = top + rowH
            roundPanel(margin, top, width, rowH, c.panel, c.outline)
            local label = stat.label .. (stat.unit ~= "" and (" (" .. stat.unit .. ")") or "")
            cell(label, margin, nameW, top, c.text)
            cell(formatValue(stat.min), margin + nameW, valueW, top, c.text)
            cell(formatValue(stat.max), margin + nameW + valueW, valueW, top, c.text)
        end
    end
end
local function paint(w, ...)
    currentFont, metricText, metricFont = nil, nil, nil
    currentFontSetting = clamp(math.floor(finiteNumber(w.fontSize) or 2), 1, 3)
    currentTextScale = currentFontSetting == 1 and TEXT_SCALE_SMALL
        or (currentFontSetting == 3 and TEXT_SCALE_LARGE or TEXT_SCALE_MEDIUM)
    local scrW, scrH = windowSize(...)
    local scale, c = scaleFor(scrW, scrH), theme(w)
    if w.postFlight and not w.flightActive and scrW >= 70 and scrH >= 24 then
        drawPostFlight(w, c, scale, scrW, scrH)
    elseif not isUsableWidgetSize(scrW, scrH) then
        drawCompact(w, c, scrW, scrH)
    elseif w.flightActive and w.inFlightScreen ~= 2 then
        drawInFlightV2(w, c, scale, scrW, scrH)
        if not telemetryPresent(w) then drawNoTelemetry(w, c, scrW, scrH) end
    else drawMainV2(w, c, scale, scrW, scrH, telemetryPresent(w)) end
    if w.alarmText and (w.alarmText ~= "Battery warning" or w._blink ~= 1)
        and not w.postFlight and scrW >= 70 and scrH >= 24 then
        setFittingFont("small", T(w, w.alarmText), scrW - 8, scrH - 8)
        local text = fitText(T(w, w.alarmText), scrW - 8)
        local height = getTextH(text) + 4
        roundPanel(4, scrH - height - 2, scrW - 8, height, c.alertBg, c.alertOutline)
        lcd.color(c.alertText); drawText(math.floor((scrW - getTextW(text)) / 2), scrH - height, text)
    end
end
local function advanceFilter(w, key, value, valid)
    local previous = w._filtered[key]
    local filtered = valid and (previous and previous + (value - previous) * 0.3 or value) or nil
    w._filtered[key] = filtered
    if previous == nil or filtered == nil then return previous ~= filtered end
    return math.floor(previous * 100 + 0.5) ~= math.floor(filtered * 100 + 0.5)
end
local function updateFilters(w)
    w._filtered = w._filtered or {}
    local value, valid = powerValue(w, w.batterySource)
    local changed = advanceFilter(w, "battery1", value, valid)
    value, valid = telemetry.scaled(w, w.battery2Source, "V"); changed = advanceFilter(w, "battery2", value, valid) or changed
    value, valid = telemetry.scaled(w, w.totalBatterySource, "V"); changed = advanceFilter(w, "batteryTotal", value, valid) or changed
    value, valid = telemetry.scaled(w, w.currentSource, "A"); changed = advanceFilter(w, "current", value, valid) or changed
    value, valid = getVal(w, w.rpmSource); changed = advanceFilter(w, "rpm", value, valid) or changed
    value, valid = getVal(w, w.rssiSource); changed = advanceFilter(w, "link", value, valid) or changed
    value, valid = getVal(w, w.field4Source or w.batterySource); changed = advanceFilter(w, "fuel", value, valid) or changed
    return changed
end
local function updateAlarms(w, now, armed)
    local message
    if armed then
        if not w.telemetryOnline then message = "NO TELEMETRY"
        elseif w.powerProfile == 2 then
            local first, firstOk = telemetry.scaled(w, w.batterySource, "V")
            local second, secondOk = telemetry.scaled(w, w.battery2Source, "V")
            local cells = w.cellCount
            if not firstOk or not secondOk then message = "NO SENSOR"
            elseif cells > 0 then
                local firstCell, secondCell = first / cells, second / cells
                if math.min(firstCell, secondCell) < w.battMid then message = "Battery warning"
                elseif math.abs(firstCell - secondCell) >= w.packWarn then message = "Pack mismatch warning" end
            end
        else
            local value, valid = powerValue(w, w.powerProfile == 4 and (w.field4Source or w.batterySource) or w.batterySource)
            local cells = w.cellCount
            if valid and w.powerProfile == 4 and value < w.fuelMid then message = "Fuel warning"
            elseif valid and w.powerProfile ~= 4 and cells > 0 and value / cells < w.battMid then message = "Battery warning" end
        end
        local amps, ampOk = telemetry.scaled(w, w.currentSource, "A")
        local rpm, rpmOk = getVal(w, w.rpmSource)
        local link, linkOk = getVal(w, w.rssiSource)
        if not message and ampOk and w.currentHigh > 0 and amps >= w.currentHigh then message = "Current warning" end
        if not message and rpmOk and rpm >= w.rpmWarn then message = "RPM warning" end
        if not message and linkOk and select(2, score(w, link, theme(w))) == ":(" then message = "Link warning" end
    end
    if message ~= w._alarmCandidate then w._alarmCandidate, w._alarmSince = message, now end
    local changed = false
    if not message then
        if w.alarmText and now - (w._alarmClearAt or now) >= 1 then w.alarmText, changed = nil, true end
        w._alarmClearAt = w._alarmClearAt or now
    else
        w._alarmClearAt = nil
        if now - (w._alarmSince or now) >= 0.5 and w.alarmText ~= message then w.alarmText, changed = message, true end
    end
    return changed
end
local function wakeup(w)
    if not w then return end
    local now = os.clock()
    if now < (w.nextRefresh or 0) then return end
    w.nextRefresh = now + 0.1
    local changed = telemetry.sample(w, now)
    i18n.prepare(w)
    changed = updateFilters(w) or changed
    local wasFlight, wasPostFlight, oldSeconds = w.flightActive, w.postFlight, math.floor(w.flightTime or 0)
    local oldCount = w.flightCount
    local armed = updateFlight(w, now)
    if armed then w.postFlight = nil end
    if w.flightActive then
        if not wasFlight or not w.flightStats then w.flightStats = {} end
        updateFlightStats(w)
    elseif wasFlight then
        w.postFlight = not armed and w.flightTime >= (w.flightMinSeconds or 15) or nil
        if not w.postFlight then w.flightStats = nil end
    end
    local oldMinimum = w.linkMin
    updateLinkMinimum(w, now)
    changed = changed or oldMinimum ~= w.linkMin
    if not w._modelSession.owner or w._modelSession.owner == w then updateAudioCues(w, armed) end
    changed = updateAlarms(w, now, armed) or changed
    if not armed then prepareBitmap(w) end
    local blink = not w.telemetryOnline and math.floor(now * 2) % 2
        or (w.alarmText == "Battery warning" and math.floor(w.flightActive and w.flightTime or now) % 2 or -1)
    local timer = math.floor(timerSeconds(w) or -1)
    local palette = theme(w)
    changed = changed or wasFlight ~= w.flightActive or wasPostFlight ~= w.postFlight or oldCount ~= w.flightCount
        or oldSeconds ~= math.floor(w.flightTime or 0) or blink ~= w._blink
        or timer ~= w._displayTimer or w._revision ~= w._paintRevision or palette ~= w._palette
    w._blink, w._displayTimer, w._paintRevision, w._palette = blink, timer, w._revision, palette
    if changed and lcd.isVisible() then lcd.invalidate() end
    if w.dirty and not armed and now - (w.dirtyAt or 0) >= 0.5 then
        if not settings.flush(w) then w.dirtyAt = now + 4.5 end
    end
end
local function destroy(w)
    if not w then return end
    if w._modelSession and w._modelSession.owner == w then w._modelSession.owner = nil end
    settings.flush(w)
    telemetry.clear(w)
    w.selectedBmp, w.selectedFile, w._powerInfo, w._dualPowerInfo = nil, nil, nil, nil
    w.flightStats, w.postFlight = nil, nil
    w._timerTextSeconds, w._timerText = nil, nil
    w._flightLabelCount, w._flightLabelLanguage, w._flightLabel = nil, nil, nil
    w._audioArmSource, w._audioArmed = nil, nil
    w._labels, w._labelCode, w._modelSession = nil, nil, nil
end

return {
    create = create,
    paint = paint,
    wakeup = wakeup,
    configure = configure,
    read = read,
    write = write,
    destroy = destroy,
}
