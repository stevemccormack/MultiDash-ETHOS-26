local settings = assert(loadfile("SCRIPTS:/MultiDash/bindings.lua"))()
local function finite(value)
  if type(value) == "boolean" then return value and 1 or 0 end
  return type(value) == "number" and value == value and math.abs(value) < math.huge and value or nil
end
local function invoke(src, method, ...) return src[method](src, ...) end
local function call(src, method, ...)
  if not src or type(src) == "string" then return nil end
  local ok, value = pcall(invoke, src, method, ...)
  if ok then return value end
end
local function entry(w, src)
  return w._samples and w._samples[src]
end
local function sample(w, now)
  local changed = false
  w._samples = w._samples or {}
  local retry = now >= (w._resolveAt or 0)
  if retry then w._resolveAt = now + 2 end
  if retry and not w._telemetrySource and _G.CATEGORY_SYSTEM_EVENT then
    local member = _G.SYSTEM_EVENT_TELEMETRY_ACTIVE or _G.TELEMETRY_ACTIVE
    if member then
      local ok, src = pcall(system.getSource, {category = CATEGORY_SYSTEM_EVENT, member = member})
      if ok then w._telemetrySource = src end
    end
  end
  local connected = call(w._telemetrySource, "state")
  local telemetry = false
  for _, key in ipairs(settings.sources) do
    local src = w[key]
    if retry and type(src) == "string" then
      local resolved = settings.resolve(src)
      if resolved then w[key], src, changed = resolved, resolved, true; settings.mark(w) end
    end
    if src and type(src) ~= "string" then
      local state = w._samples[src]
      if not state then state = {}; w._samples[src] = state end
      if state.sampledAt ~= now then
        state.sampledAt = now
        if retry or not state.name then
          local oldName, oldUnit, oldDecimals = state.name, state.unitText, state.decimals
          local category = call(src, "category")
          local empty = CATEGORY_NONE ~= nil and category == CATEGORY_NONE
          state.name = empty and "" or (call(src, "name") or "")
          state.unit = call(src, "unit")
          state.unitText = call(src, "stringUnit") or ""
          state.unitKey = state.unitText:lower()
          state.decimals = math.floor(math.max(0, math.min(4, finite(call(src, "decimals")) or 0)))
          state.remote = CATEGORY_TELEMETRY_SENSOR ~= nil and category == CATEGORY_TELEMETRY_SENSOR
          if oldName ~= state.name or oldUnit ~= state.unitText or oldDecimals ~= state.decimals then
            state.precision = 10 ^ state.decimals
            state.format = "%." .. state.decimals .. "f"
            state.text, changed = nil, true
          end
        end
        local raw = finite(call(src, "value"))
        local age = state.remote and finite(call(src, "age")) or nil
        local valid = raw ~= nil and (not state.remote or (connected ~= false and age ~= nil and age >= 0 and age <= 3000))
        local shown = valid and math.floor(raw * state.precision + 0.5) or nil
        local different = shown ~= state.shown or valid ~= state.valid
        if different then changed = true end
        state.raw, state.valid, state.shown = raw, valid, shown
        if different or not state.text then
          state.text = valid and (string.format(state.format, raw) .. state.unitText) or "--"
        end
      end
      if state.remote and state.valid then telemetry = true end
    end
  end
  for src, state in pairs(w._samples) do
    if state.sampledAt ~= now then w._samples[src] = nil end
  end
  local online
  if connected ~= nil then online = connected else online = telemetry end
  if online ~= w.telemetryOnline then changed = true end
  w.telemetryOnline = online
  return changed
end
local function get(w, src)
  local state = entry(w, src)
  return state and state.valid and state.raw or 0, state and state.valid or false
end
local function scaled(w, src, quantity)
  local state = entry(w, src)
  if not state or not state.valid then return 0, false end
  local value, valid = state.raw or 0, state.valid
  local unit, suffix = state.unit, state.unitKey
  if quantity == "V" then
    if (_G.UNIT_MILLIVOLT and unit == UNIT_MILLIVOLT) or suffix == "mv" then value = value / 1000
    elseif unit ~= _G.UNIT_VOLT and suffix ~= "v" and suffix ~= "" then valid = false end
  elseif quantity == "A" then
    if (_G.UNIT_MILLIAMPERE and unit == UNIT_MILLIAMPERE) or suffix == "ma" then value = value / 1000
    elseif unit ~= _G.UNIT_AMPERE and suffix ~= "a" and suffix ~= "" then valid = false end
  elseif quantity == "mAh" then
    if (_G.UNIT_AMPERE_HOUR and unit == UNIT_AMPERE_HOUR) or suffix == "ah" then value = value * 1000
    elseif unit ~= _G.UNIT_MILLIAMPERE_HOUR and suffix ~= "mah" then valid = false end
  end
  return value, valid
end
local function name(w, src, fallback)
  local state = entry(w, src)
  return state and state.name ~= "" and state.name ~= "---" and state.name or fallback
end
local function clear(w)
  w._samples, w._filtered, w._batteryLevels, w._resolveAt = nil, nil, nil, 0
end
return {sample = sample, get = get, scaled = scaled, entry = entry, name = name, call = call, clear = clear, settings = settings}
