local aliases = {
  battery = "batterySource", battery2 = "battery2Source", totalBattery = "totalBatterySource", link = "rssiSource",
  field1 = "field1Source", field2 = "field2Source", field3 = "field3Source", field4 = "field4Source",
  telemetry4 = "telemetry4Source", status = "statusSource", timer = "timerSource", arm = "armSwitch",
  inFlight1 = "inFlight1Source", inFlight2 = "inFlight2Source", inFlight3 = "inFlight3Source", inFlight4 = "inFlight4Source",
  current = "currentSource", rpm = "rpmSource", cells = "cellCount", theme = "themeMode", image = "imageFile", profile = "powerProfile",
}
local function readMap(path)
  local stat = os.stat and os.stat(path)
  if stat and stat.size and stat.size > 32768 then return nil, "Legacy settings too large" end
  local file = io.open(path, "r")
  if not file then return nil end
  local map, count = {}, 0
  local ok = pcall(function()
    for _ = 1, 128 do
      local line = file:read("*l")
      if not line then break end
      if #line > 1024 then error("Legacy settings line too long") end
      local key, value = line:match("^(%w+)=(.*)$")
      if key then map[key], count = value:match("^%s*(.-)%s*$"), count + 1 end
    end
  end)
  file:close()
  if not ok or count < 3 then return nil, "Incomplete legacy settings" end
  if tonumber(map.schema) and tonumber(map.schema) > 2 then return nil, "Unsupported legacy settings version" end
  if tonumber(map.schema) == 2 and (not tonumber(map.flightCount) or not tonumber(map.cells) or not map.language
      or not tonumber(map.telemetry4Mode)) then
    return nil, "Incomplete legacy settings"
  end
  return map
end
return function(w, allowed)
  local name = tostring(model.name() or "default")
  local stem = name:gsub("%W", "_"):gsub("_+", "_"):gsub("^_+", ""):gsub("_+$", "")
  if stem == "" then stem = "model" end
  local hash = 5381
  for i = 1, #name do hash = (hash * 33 + name:byte(i)) % 16777213 end
  local base = "SCRIPTS:/MultiDash/models/"
  local current = base .. stem:sub(1, 36) .. "_" .. string.format("%06x", hash) .. ".cfg"
  local map, reason, used
  for _, path in ipairs({current, current .. ".bak", current .. ".tmp", base .. name:gsub("%W", "_") .. ".cfg"}) do
    local candidate, err = readMap(path)
    reason = reason or err
    if candidate then map, used, reason = candidate, path, nil; break end
  end
  if not map then return nil, reason end
  for key, value in pairs(map) do
    local target = aliases[key] or key
    if aliases[key] and (target:match("Source$") or target == "armSwitch" or target == "imageFile") then
      w[target] = value ~= "" and value or nil
    elseif target == "language" then w.language = value
    elseif allowed[target] and tonumber(value) and math.abs(tonumber(value)) < math.huge then w[target] = tonumber(value) end
  end
  if not tonumber(map.profile) or tonumber(map.profile) < 1 or tonumber(map.profile) > 5 then
    w.powerProfile = tonumber(map.powerSourceType) == 2 and 4
      or (tonumber(map.batteryMode) == 2 and 2 or (tonumber(map.rotorwingMode) == 2 and 3 or 1))
  end
  if (tonumber(map.schema) or 1) < 2 and ((w.battHigh == 3.9 and w.battMid == 3.7 and w.battLow == 3.5)
      or (w.batteryType ~= 1 and w.battHigh == 4.15 and w.battMid == 3.75 and w.battLow == 3.45)) then
    local presets = {{4.15, 3.75, 3.45}, {4.25, 3.85, 3.5}, {4.1, 3.6, 3.2}, {3.4, 3.25, 3.1}, {1.35, 1.15, 1}}
    local preset = presets[math.max(1, math.min(5, math.floor(w.batteryType)))]
    w.battHigh, w.battMid, w.battLow = preset[1], preset[2], preset[3]
  end
  return used
end
