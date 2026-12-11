local sources = {
  "batterySource", "battery2Source", "totalBatterySource", "rssiSource",
  "field1Source", "field2Source", "field3Source", "field4Source", "telemetry4Source",
  "statusSource", "timerSource", "inFlight1Source", "inFlight2Source",
  "inFlight3Source", "inFlight4Source", "currentSource", "rpmSource", "armSwitch", "consumedSource",
}
local function resolve(value)
  if type(value) ~= "string" or value == "" then return nil end
  local category, member, options = value:match("^(%d+):(%d+):(%d+)$")
  local ok, src
  if category then
    ok, src = pcall(system.getSource, {category = tonumber(category), member = tonumber(member), options = tonumber(options)})
    if ok and src then return src end
  end
  for _, key in ipairs({value, value:upper(), value:lower()}) do
    ok, src = pcall(system.getSource, tonumber(key) or key)
    if ok and src then return src end
  end
  local base = value:match("^([Ss][A-Za-z])%f[%W]")
  if base then
    ok, src = pcall(system.getSource, base:upper())
    if ok then return src end
  end
end
local function specification(src)
  if not src then return "" end
  if type(src) == "string" then return src end
  -- Let the protected save fail instead of erasing a source on an API error.
  return src:category() .. ":" .. src:member() .. ":" .. src:options()
end
local function mark(w)
  w.dirty, w.dirtyAt, w._revision = true, os.clock(), (w._revision or 0) + 1
end
local function flush(w)
  if not w.dirty then return true end
  local ok, err = pcall(model.dirty)
  if ok then w.dirty, w.savePending = false, true else w.saveError = tostring(err) end
  return ok
end
local function reference(id, owner)
  storage.write("mdVersion", 5)
  storage.write("data", id)
  storage.write("owner", owner)
  storage.write("end", 5)
end
return {sources = sources, resolve = resolve, specification = specification, mark = mark, flush = flush, reference = reference}
