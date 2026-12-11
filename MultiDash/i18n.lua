local codes = {
  "en", "de", "es", "fr", "it", "pl", "pt", "zh_cn", "zh_tw",
}
local defaultCode = "en"
local english = {Scoring = "scoring", ["Dash Fuel"] = "Fuel"}

local function valid(code)
  local legacyIndex = tonumber(code)
  if legacyIndex then
    return codes[math.max(1, math.min(#codes, math.floor(legacyIndex)))]
  end
  for i = 1, #codes do
    if codes[i] == code then return code end
  end
  return defaultCode
end

local function systemDefault()
  local locale
  if system and type(system.getLocale) == "function" then
    local ok, value = pcall(system.getLocale)
    if ok then locale = value end
  end
  locale = tostring(locale or ""):lower():gsub("%-", "_")
  if locale:match("^zh") and (locale:find("tw", 1, true) or locale:find("hk", 1, true)
      or locale:find("hant", 1, true)) then return "zh_tw" end
  if locale:match("^zh") then return "zh_cn" end
  local short = locale:match("^([a-z][a-z])")
  return valid(short or defaultCode)
end

local function loadLabels(code)
  local chunk = loadfile("SCRIPTS:/MultiDash/lang/" .. code .. ".lua")
  if not chunk then return {} end
  local ok, labels = pcall(chunk)
  if not ok or type(labels) ~= "table" then return {} end
  if FONT_S then
    local previousFont, supported = lcd.font(), {}
    lcd.font(FONT_S)
    for key, label in pairs(labels) do
      if type(label) == "string" then
        for glyph in label:gmatch("[\194-\244][\128-\191]+") do
          if supported[glyph] == nil then
            -- Stock fonts measure a missing glyph at two pixels or less.
            supported[glyph] = (lcd.getTextSize(glyph) or 0) > 2
          end
          if not supported[glyph] then labels[key] = nil; break end
        end
      end
    end
    lcd.font(previousFont)
  end
  return labels
end

local function prepare(widget)
  local code = valid(widget.language)
  if widget._labelCode ~= code then
    widget._labelCode = code
    widget._labels = code == defaultCode and english or loadLabels(code)
  end
end

local function text(widget, key)
  local labels = widget and widget._labels or english
  local value = labels[key]
  if type(value) == "string" and value ~= "" then return value end
  return english[key] or key
end

return {
  codes = codes,
  default = function() return valid(defaultCode) end,
  systemDefault = systemDefault,
  valid = valid,
  prepare = prepare,
  text = text,
}
