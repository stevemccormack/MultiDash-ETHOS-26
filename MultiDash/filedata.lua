local base = "SCRIPTS:/MultiDash/models/"
local serial = 0
local function checksum(text)
  -- Double arithmetic keeps four-byte batches exact on radios with 32-bit integers.
  local hash, length = 5381.0, #text
  local tail = length - length % 4
  for i = 1, tail, 4 do
    local a, b, c, d = text:byte(i, i + 3)
    hash = ((((hash * 33 + a) * 33 + b) * 33 + c) * 33 + d) % 16777213
  end
  for i = tail + 1, length do hash = (hash * 33 + text:byte(i)) % 16777213 end
  return string.format("%06x", math.floor(hash))
end
local function fingerprint(text)
  -- Hash whole words to stay inside the radio's callback budget.
  local hash, length = -2128831035, #text
  local tail = length - length % 4
  for i = 1, tail, 4 do
    local word = string.unpack("<i4", text, i)
    hash = ((hash ~ word) * 16777619) & 0xffffffff
  end
  for i = tail + 1, length do hash = ((hash ~ text:byte(i)) * 16777619) & 0xffffffff end
  return string.format("%08x", ((hash ~ length) * 16777619) & 0xffffffff)
end
local function contents(path)
  local file = io.open(path, "r")
  if not file then return nil end
  local ok, data = pcall(file.read, file, 16385)
  local closed, result, reason = pcall(file.close, file)
  if not ok or not closed or result == false or reason then return nil end
  data = data or ""
  if #data > 16384 then return nil end
  return data
end
local function checkedBody(data)
  if not data then return nil end
  local body, sum = data:match("^(.*)checksum32=(%x+)\n$")
  if body then
    if fingerprint(body) ~= sum then return nil end
  else
    body, sum = data:match("^(.*)checksum=(%x+)\n$")
    if not body or checksum(body) ~= sum then return nil end
  end
  return body
end
local function decode(path)
  local data = contents(path)
  local body = checkedBody(data)
  if not body then return nil end
  local values = {}
  for key, value in body:gmatch("([%w]+)=([^\n]*)\n") do
    values[key] = value:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
  end
  return values, data
end
local function read(id)
  if type(id) ~= "string" or #id > 24 or not id:match("^%x+$") then return nil end
  local path = base .. "data_" .. id .. ".cfg"
  return decode(path) or decode(path .. ".bak") or decode(path .. ".tmp")
end
local function exists(path)
  local file = io.open(path, "r")
  if not file then return false end
  file:close(); return true
end
local function write(w, values)
  local owner = tostring(model.path and model.path() or model.name())
  if not w._cfgId or w._cfgOwner ~= owner then
    local available = false
    for _ = 1, 32 do
      serial = serial + 1
      local id = checksum(owner .. tostring(os.date("%Y%m%d%H%M%S")) .. tostring(os.clock()) .. serial)
      local path = base .. "data_" .. id .. ".cfg"
      if not exists(path) and not exists(path .. ".bak") and not exists(path .. ".tmp") then
        w._cfgId, available = id, true
        break
      end
    end
    if not available then return false, "Cannot allocate settings filename" end
    w._cfgOwner = owner
  end
  local keys, lines = {}, {}
  for key in pairs(values) do keys[#keys + 1] = key end
  table.sort(keys)
  for _, key in ipairs(keys) do
    local value = tostring(values[key]):gsub("[%%\r\n]", function(c) return string.format("%%%02X", c:byte()) end)
    lines[#lines + 1] = key .. "=" .. value .. "\n"
  end
  local body = table.concat(lines)
  if #body > 16300 then return false, "Settings file too large" end
  local path = base .. "data_" .. w._cfgId .. ".cfg"
  local tmp, backup = path .. ".tmp", path .. ".bak"
  local data = body .. "checksum32=" .. fingerprint(body) .. "\n"
  local primary = contents(path)
  if data == primary then return true end
  if not os.rename or not os.remove then return false, "Settings require file rename support" end
  -- Preserve a sole recovered temporary copy before opening it for writing.
  local validPrimary = checkedBody(primary) ~= nil
  if not validPrimary and checkedBody(contents(tmp)) and not checkedBody(contents(backup)) then
    if exists(path) then
      os.remove(path)
      if exists(path) then return false, "Cannot replace damaged settings" end
    end
    if not os.rename(tmp, path) then return false, "Cannot preserve recovered settings" end
    validPrimary = true
  end
  local file = io.open(tmp, "w")
  if not file then return false, "Cannot open settings temporary file" end
  local ok, err = pcall(function()
    local result, reason = file:write(data)
    if result == false or reason then error(reason or "Settings write failed") end
  end)
  local closed, closeResult, closeReason = pcall(file.close, file)
  if not ok or not closed or closeResult == false or closeReason or contents(tmp) ~= data then return false, tostring(err or closeReason or "Settings verification failed") end
  if validPrimary then
    if exists(backup) then
      os.remove(backup)
      if exists(backup) then return false, "Cannot rotate settings backup" end
    end
    if not os.rename(path, backup) then return false, "Cannot back up settings" end
  elseif exists(path) then
    -- Keep the recovery copy when the primary was unreadable or corrupt.
    os.remove(path)
    if exists(path) then return false, "Cannot replace damaged settings" end
  end
  if not os.rename(tmp, path) then
    if validPrimary then os.rename(backup, path) end
    return false, "Cannot promote settings temporary file"
  end
  return true
end
return {read = read, write = write}
