local discovery
local function configure(w, api)
  local function T(key) return api.tr(w, key) end
  local function section(label) form.addLine(T(label)) end
  local function number(label, key, low, high, decimals, get, set)
    local factor = 10 ^ (decimals or 0)
    local field = form.addNumberField(form.addLine(T(label)), nil, math.floor(low * factor), math.floor(high * factor),
      function() return math.floor((get and get() or w[key] or 0) * factor + 0.5) end,
      function(value)
        value = api.clamp(value / factor, low, high)
        if set then set(value) else w[key] = value end
        api.changed()
      end)
    if decimals then field:decimals(decimals) end
  end
  local function choice(label, choices, get, set, rebuild)
    local values = {}
    for i, text in ipairs(choices) do values[i] = {T(text), i} end
    form.addChoiceField(form.addLine(T(label)), nil, values, get, function(value)
      if value == get() then return end
      set(value)
      api.changed()
      if rebuild then
        form.clear()
        if api.setupMemoryAvailable() then configure(w, api) end
      end
    end)
  end
  local function toggle(label, key)
    form.addBooleanField(form.addLine(T(label)), nil,
      function() return w[key] == 2 end,
      function(value) w[key] = value and 2 or 1; api.changed() end)
  end
  local function source(label, key, switch)
    local add = switch and form.addSwitchField or form.addSourceField
    add(form.addLine(T(label)), nil,
      function()
        local value = w[key]
        return type(value) ~= "string" and api.sourcePresent(value) and value or nil
      end,
      function(value)
        w[key] = api.sourcePresent(value) and value or nil
        if key == "rssiSource" then w.linkMin, w.linkMinSource, w.linkSeenAt = nil, nil, nil end
        api.changed()
      end)
  end
  local function thresholds(prefix, label, decimals, max)
    local minimum = prefix == "link" and -200 or -100000
    for _, suffix in ipairs({"High", "Mid"}) do
      number(T(label) .. " " .. T(suffix:lower()), prefix .. suffix, minimum, max or 100000, decimals)
    end
    if w[prefix .. "Mode"] then
      choice(T(label) .. " " .. T("Scoring"), {"High is good", "Low is good"},
        function() return w[prefix .. "Mode"] end, function(value) w[prefix .. "Mode"] = value end)
    end
  end
  if system.getSources and form.openWaitDialog then
    local plan, reviewField
    form.addButton(form.addLine(T("Telemetry")), nil, {
      text = T("Detect sensors"),
      press = function()
        if not api.setupMemoryAvailable() then return end
        if not discovery then
          discovery = assert(loadfile("SCRIPTS:/MultiDash/discovery.lua"))(api.telemetry)
        end
        plan = nil
        reviewField:enable(false)
        discovery.detect(w, api, function(result)
          plan = result
          reviewField:enable(result ~= nil)
        end)
      end,
    })
    reviewField = form.addButton(form.addLine(""), nil, {
      text = T("Review results"),
      press = function()
        local result = plan
        plan = nil
        reviewField:enable(false)
        if discovery then discovery.review(w, api, result, function() configure(w, api) end) end
      end,
    })
    reviewField:enable(false)
  end
  section("Display")
  if os.mkdir and os.stat and not os.stat("BITMAPS:/models") then
    if not os.stat("BITMAPS:") then os.mkdir("BITMAPS:") end
    os.mkdir("BITMAPS:/models")
  end
  form.addFileField(form.addLine(T("Image")), nil, "BITMAPS:/models", "image+ext",
    function() return w.imageFile and w.imageFile:match("[^/]+$") or "" end,
    function(value)
      local name = value and tostring(value):match("([^/\\]+)$")
      w.imageFile = name and ("BITMAPS:/models/" .. name) or nil
      w.selectedBmp, w.selectedFile = nil, nil
      api.changed()
    end)
  choice("Theme", {"Dark", "Light", "Auto"}, function() return w.themeMode end, function(value) w.themeMode = value end)
  choice("Font size", {"Small", "Medium", "Large"}, function() return w.fontSize end, function(value) w.fontSize = value end)
  toggle("Dial gauge", "batteryStyle")

  section("MODEL SETTINGS")
  choice("Operating profile", {"Electric", "Electric Dual Battery", "Rotorwing", "Fuel", "General"},
    function() return w.powerProfile end, function(value) api.applyProfile(w, value) end, true)
  source("Arm", "armSwitch", true)
  number("Delay", "armDelay", 0, 60)
  number("Minimum flight seconds", "flightMinSeconds", 0, 300)
  number("Flights", "flightCount", 0, 9999, nil, function() return w._modelSession.count end,
    function(value)
      local session = w._modelSession
      local count = math.floor(value + 0.5)
      if count ~= session.count then
        session.count, session.countEdited = count, true
        w.flightCount = count
      end
    end)
  source("Timer", "timerSource")
  source("Status source", "statusSource")
  toggle("Status pos/neg", "statusMode")

  local profile = w.powerProfile
  section("Power")
  source(profile == 2 and "Battery 1 Power Source" or "Power source", "batterySource")
  if profile == 2 then
    source("Battery 2 Power Source", "battery2Source")
    source("Total Pack Voltage Source", "totalBatterySource")
  end
  if profile == 4 then
    source("Batt/Fuel %", "field4Source")
    toggle("Fuel %", "fuelShowPercent")
    thresholds("fuel", "Fuel", 0, 100)
  else
    if profile ~= 2 then source("Batt/Fuel %", "field4Source") end
    number(profile == 2 and "Cells per battery" or "Cells", "cellCount", 0, 12)
    choice("Battery type", {"LiPo", "LiHV", "Li-ion", "LiFe", "NiCd"}, function() return w.batteryType end,
      function(value) api.applyBatteryType(w, value) end)
    number("Battery capacity (mAh)", "capacity", 0, 100000, 0)
    number("Usable capacity %", "usablePercent", 1, 100)
    source("Consumed mAh", "consumedSource")
    number("Cell V high", "battHigh", 0, 4.35, 2)
    number("Cell V medium", "battMid", 0, 4.35, 2)
    number("Cell V low", "battLow", 0, 4.35, 2)
    if profile ~= 2 then thresholds("field4", "Batt/Fuel %", 0, 100) end
    if profile == 2 then
      number("Pack mismatch warning", "packWarn", 0, 1, 2)
      number("Pack mismatch alert", "packBad", 0, 1, 2)
    end
  end
  source("RPM", "rpmSource")
  number("RPM warning", "rpmWarn", 0, 50000)
  number("RPM max", "rpmMax", 1000, 50000)
  source("Current", "currentSource")
  number("Current high", "currentHigh", 0, 10000, 1)

  section("Link")
  source("LQ", "rssiSource")
  thresholds("link", "LQ", 0)
  section("TELEMETRY")
  for i, prefix in ipairs({"field1", "field2", "field3", "telemetry4"}) do
    source("Tlm " .. i, prefix .. "Source")
  end
  section("In flight")
  form.addBooleanField(form.addLine(T("In flight screen")), nil,
    function() return w.inFlightScreen ~= 2 end,
    function(value) w.inFlightScreen = value and 1 or 2; api.changed() end)
  for i = 1, 4 do source("In flight stat " .. i, "inFlight" .. i .. "Source") end
  choice("Language", {"English", "Deutsch", "Español", "Français", "Italiano", "Polski", "Português", "中文 (CN)", "中文 (TW)"},
    function()
      for i, code in ipairs(api.languageCodes) do if code == w.language then return i end end
      return 1
    end, function(value) w.language = api.languageCodes[value] end, true)
end
return {configure = configure}
