local limits = {
  armDelay = {0, 60}, flightMinSeconds = {0, 300}, inFlightScreen = {1, 2},
  cellCount = {0, 12}, batteryType = {1, 5}, themeMode = {1, 3}, fontSize = {1, 3},
  batteryStyle = {1, 2}, powerProfile = {1, 5}, rpmMax = {1000, 50000}, rpmWarn = {0, 50000},
  packWarn = {0, 1}, packBad = {0, 1}, fuelShowPercent = {1, 2}, statusMode = {1, 2},
  flightCount = {0, 9999}, capacity = {0, 100000}, usablePercent = {1, 100},
  battHigh = {0, 4.35}, battMid = {0, 4.35}, battLow = {0, 4.35},
}
for _, prefix in ipairs({"fuel", "link", "current", "field4"}) do
  limits[prefix .. "High"] = {prefix == "link" and -200 or -100000, 100000}
  if prefix ~= "current" then limits[prefix .. "Mid"] = limits[prefix .. "High"] end
end
limits.linkMode = {1, 2}
-- Reserved schema-6 fields keep older readers and positional migration compatible.
local retired = {
  autoCells = 1, batteryPreset = 1, consumedOffset = 0, currentMid = 0,
  field1High = 0, field1Mid = 0, field1Mode = 1,
  field2High = 0, field2Mid = 0, field2Mode = 1,
  field3High = 0, field3Mid = 0, field3Mode = 1,
  field4Mode = 1, fuelMode = 1,
  pack1Capacity = 0, pack2Capacity = 0, pack3Capacity = 0,
  pack1Chemistry = 1, pack2Chemistry = 1, pack3Chemistry = 1,
  telemetry4High = 0, telemetry4Mid = 0, telemetry4Mode = 1,
}
local texts = {"imageFile", "language"}
local numericKeys = {}
for key in pairs(limits) do numericKeys[#numericKeys + 1] = key end
table.sort(numericKeys)
local function number(value)
  value = tonumber(value)
  return value and value == value and math.abs(value) < math.huge and value or nil
end
local function normalize(w)
  for key, range in pairs(limits) do
    local value = number(w[key])
    if value then
      value = math.max(range[1], math.min(range[2], value))
      if key:match("Mode$") or key == "batteryType" or key == "cellCount" or key == "fontSize"
          or key == "powerProfile" or key == "flightCount" or key == "batteryStyle"
          or key == "capacity" or key == "inFlightScreen" then
        value = math.floor(value)
      end
      w[key] = value
    end
  end
  if w.battHigh < w.battMid then w.battHigh, w.battMid = w.battMid, w.battHigh end
  if w.battMid < w.battLow then w.battMid, w.battLow = w.battLow, w.battMid end
  if w.battHigh < w.battMid then w.battHigh, w.battMid = w.battMid, w.battHigh end
  w.rpmWarn = math.min(w.rpmWarn, w.rpmMax)
  if w.packWarn > w.packBad then w.packWarn, w.packBad = w.packBad, w.packWarn end
end
local function read(w, validLanguage, bindings)
  local sources = bindings.sources
  local version = storage.read("mdVersion")
  if version and version ~= 5 then w.saveError = "Unsupported MultiDash settings version"; return false end
  if version then
    w._cfgId, w._cfgOwner = storage.read("data"), storage.read("owner")
    w._storedId, w._storedOwner = w._cfgId, w._cfgOwner
    local values = assert(loadfile("SCRIPTS:/MultiDash/filedata.lua"))().read(w._cfgId)
    if storage.read("end") ~= 5 or not values then w.saveError = "Cannot recover MultiDash settings file"; return false end
    local numbers = values
    if not values.schema then
      -- Preserve the original positional field order when importing 2.1.0.
      local oldKeys = {"alarmAudio", "historyEnabled"}
      for _, key in ipairs(numericKeys) do if key ~= "capacity" then oldKeys[#oldKeys + 1] = key end end
      for key in pairs(retired) do oldKeys[#oldKeys + 1] = key end
      table.sort(oldKeys)
      numbers = {}
      local index = 1
      for part = 1, math.ceil(#oldKeys / 20) do
        local packed = values["n" .. part]
        if type(packed) ~= "string" then w.saveError = "Incomplete MultiDash settings"; return false end
        local count = 0
        for item in packed:gmatch("[^,]+") do
          local key, value = oldKeys[index], number(item)
          if not key or not value then w.saveError = "Invalid MultiDash settings"; return false end
          numbers[key] = value
          index, count = index + 1, count + 1
        end
        if count ~= math.min(20, #oldKeys - (part - 1) * 20) then w.saveError = "Incomplete MultiDash settings"; return false end
      end
    elseif values.schema ~= "6" then
      w.saveError = "Unsupported MultiDash settings file version"; return false
    end
    if numbers.capacity == nil then
      local preset = number(numbers.batteryPreset)
      if not preset then w.saveError = "Incomplete MultiDash capacity settings"; return false end
      preset = math.floor(math.max(1, math.min(3, preset)))
      numbers.capacity = number(numbers["pack" .. preset .. "Capacity"])
    end
    for _, key in ipairs(numericKeys) do
      local value = number(numbers[key])
      if not value then w.saveError = "Incomplete MultiDash settings"; return false end
      numbers[key] = value
    end
    for _, key in ipairs(numericKeys) do w[key] = numbers[key] end
    for i, key in ipairs(texts) do
      local value = values["t" .. i]
      if type(value) == "string" then w[key] = value end
    end
    for i, key in ipairs(sources) do
      local value = values["s" .. i]
      w[key] = value and value ~= "" and (bindings.resolve(value) or value) or nil
    end
  else
    local chunk, err = loadfile("SCRIPTS:/MultiDash/legacy.lua")
    if not chunk then w.saveError = err; return false end
    local imported, reason = chunk()(w, limits)
    w.importedFrom, w.saveError = imported, reason
    if reason then return false end
    w.dirty, w.dirtyAt = true, os.clock()
  end
  w.language = validLanguage(w.language)
  if w.imageFile then
    local name = w.imageFile:match("([^/\\]+)$")
    w.imageFile = name and ("BITMAPS:/models/" .. name) or nil
  end
  normalize(w)
  return true
end
local function write(w, validLanguage, bindings)
  local sources = bindings.sources
  if w._readFailed or w._armed or w.flightActive or w.armSeenAt then
    if w._storedId then bindings.reference(w._storedId, w._storedOwner) end
    return not w._readFailed and not w.dirty
  end
  normalize(w)
  -- Only the file reference fits reliably in ETHOS's per-widget storage block.
  local data = {schema = 6}
  for key, value in pairs(retired) do data[key] = value end
  data.pack1Capacity, data.pack1Chemistry = w.capacity, w.batteryType
  for _, key in ipairs(numericKeys) do data[key] = w[key] end
  for i, key in ipairs(texts) do data["t" .. i] = w[key] or "" end
  for i, key in ipairs(sources) do
    data["s" .. i] = bindings.specification(w[key])
  end
  local saved, reason = assert(loadfile("SCRIPTS:/MultiDash/filedata.lua"))().write(w, data)
  if not saved then
    if w._storedId then bindings.reference(w._storedId, w._storedOwner) end
    w.saveError, w.dirty, w.dirtyAt = reason, true, os.clock() + 4.5
    return false
  end
  bindings.reference(w._cfgId, w._cfgOwner)
  w._storedId, w._storedOwner = w._cfgId, w._cfgOwner
  w.dirty, w.savePending, w.saveError = false, false, nil
  return true
end
return {read = read, write = write}
