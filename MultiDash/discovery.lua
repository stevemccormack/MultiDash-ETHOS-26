-- Setup only. No source enumeration or matching runs during dashboard updates.
local telemetry = ...
local call = telemetry.call
local roles = {
  {"batterySource", "Power source", "battery"},
  {"battery2Source", "Battery 2 Power Source", "battery", 2},
  {"totalBatterySource", "Total Pack Voltage Source", "total", 2},
  {"rssiSource", "LQ", "link"},
  {"currentSource", "Current", "current"},
  {"rpmSource", "RPM", "rpm"},
  {"consumedSource", "Consumed mAh", "consumed"},
  {"field4Source", "Batt/Fuel %", "fuel"},
  {"field1Source", "Tlm 1", "temperature", nil, "rssi24"},
  {"field2Source", "Tlm 2", "bec", nil, "rssi900"},
  {"field3Source", "Tlm 3", "altitude", nil, "vfr24"},
  {"telemetry4Source", "Tlm 4", "speed", nil, "vfr900"},
}
local ids = {
  [0x5FE1]="fuel",
  [0x0901]="bec", [0x0219]="bec", [0x5250]="consumed", [0x0B30]="consumed",
  [0xF010]="link", [0xF101]="link",
  [0xF103]="battery", [0xF104]="receiver",
  [0x1011]="battery", [0x1041]="battery", [0x1051]="battery", [0x1080]="battery",
  [0x1012]="current", [0x1042]="current", [0x104A]="current",
  [0x1013]="consumed", [0x1014]="fuel", [0x10C0]="rpm",
  [0x10A0]="temperature", [0x1047]="temperature", [0x10A3]="temperature",
  [0x1081]="bec", [0x1049]="bec", [0x10B2]="altitude",
}
local crsfBatteryUnits = {v="battery", mv="battery", a="current", ma="current", mah="consumed", ah="consumed", ["%"]="fuel"}
local telemetrySlots = {"field1Source", "field2Source", "field3Source", "telemetry4Source"}
local function finite(v)
  return type(v)=="number" and v==v and math.abs(v)<math.huge
end
local function lower(text)
  -- Case-fold ASCII only; a locale-dependent lower() can corrupt UTF-8 unit labels.
  return text:gsub("[A-Z]",string.lower)
end
local function percentage(unit, id)
  return unit=="%" or UNIT_PERCENT~=nil and id==UNIT_PERCENT
end
local function frskyLink(name, app)
  if name=="rxvfr" or name=="vfrrx" or name=="combinedvfr" or name=="vfrcombined" then
    return "rxvfr"
  end
  local metric
  if app==0xF101 or name:find("rssi",1,true) then metric="rssi"
  elseif app==0xF010 or name:find("vfr",1,true) then metric="vfr"
  else return nil end
  if name:find("900",1,true) or name:find("868",1,true) or name:find("915",1,true) then
    return metric.."900"
  elseif name:find("lora",1,true) then
    return metric.."lora"
  elseif name:find("24g",1,true) or name:find("2400",1,true) or name:find("fsk",1,true) then
    return metric.."24"
  elseif name==metric then
    return metric=="rssi" and app~=0xF101 and "rssigeneric" or metric.."24"
  end
end
local function read(src)
  if call(src,"category")~=CATEGORY_TELEMETRY_SENSOR or call(src,"options")~=0 then return nil end
  local member = call(src,"member")
  if not finite(member) then return nil end
  local name = call(src,"name")
  if type(name)~="string" or name=="" then return nil end
  local unit = call(src,"stringUnit") or ""
  if type(unit)~="string" then return nil end
  local unitId=call(src,"unit")
  local u=lower(unit)
  local app, sub, crsf = call(src,"appId"), call(src,"subId") or 0, call(src,"crsfId")
  if not finite(app) then app=nil end
  if not finite(sub) then sub=0 end
  if not finite(crsf) then crsf=nil end
  local kind, confirm, priority = ids[app], false, 2
  if app==0xF103 and (not crsf or crsf==0) then confirm=true end
  if app then
    if app>=0x0100 and app<=0x010F or app>=0x0820 and app<=0x082F then kind="altitude"
    elseif app>=0x0200 and app<=0x020F then kind="current"
    elseif app>=0x0400 and app<=0x041F then kind="temperature"
    elseif app>=0x0500 and app<=0x050F then kind="rpm"
    elseif app>=0x0600 and app<=0x060F then kind="fuel"
    elseif app>=0x0830 and app<=0x083F or app>=0x0A00 and app<=0x0A0F then kind="speed" end
  end
  if app and app>=0x0210 and app<=0x021F and app~=0x0219 then kind="battery" end
  if app and app>=0x0300 and app<=0x030F then kind="battery" end
  if app==0x0B50 then kind=(u=="v" or u=="mv") and "battery" or ((u=="a" or u=="ma") and "current" or nil) end
  if app==0x0B60 then kind=(u=="mah" or u=="ah") and "consumed" or "rpm" end
  if app==0x0B70 then kind="temperature" end
  if crsf and crsf>0 then
    kind=nil
    if crsf==0x14 then
      -- Some firmware aliases subId() to crsfId(); query the descriptor instead.
      if sub==crsf then
        local function matches(first,last)
          local ok,found=pcall(system.getSource,{category=CATEGORY_TELEMETRY_SENSOR,crsfId=crsf,subIdStart=first,subIdEnd=last})
          return ok and call(found,"member")==member
        end
        if matches(2,2)then sub=2 elseif matches(0,1)then sub=0 else sub=-1 end
      end
      kind=(sub==2 or sub==0 or sub==1) and "link" or "other"
      priority=sub==2 and 1 or 2
    elseif crsf==0x02 then
      kind=(u=="m" or u=="ft") and "altitude" or ((u=="km/h" or u=="m/h" or u=="mph" or u=="knots" or u=="kts") and "speed" or "other")
    elseif crsf==0x09 then kind=(u=="m" or u=="ft") and "altitude" or "other"
    elseif crsf==0x07 then kind="other"
    elseif crsf==0x0A then kind="speed"
    elseif crsf==0x0C then kind="rpm"
    elseif crsf==0x0D then kind="temperature" end
  end
  if crsf==0x08 then
    kind=crsfBatteryUnits[u]
    -- The native battery frame does not identify receiver supply versus flight pack.
    confirm=kind=="battery" or kind=="fuel"
  end
  local n = lower(name):gsub("[%s_%-%.]", "")
  local excludedLink = n=="tqly" or n=="trss" or n=="tsnr" or n=="rsnr"
    or n:find("txrssi",1,true) or n:find("downlink",1,true)
  local link
  if (not crsf or crsf==0) and not excludedLink and (not kind or kind=="link") then
    link=frskyLink(n,app)
    if link then kind="link" end
  end
  if n:find("bec",1,true) then kind=u:find("a",1,true) and "other" or "bec"
  elseif (n:find("rxbatt",1,true) or n:find("rxvolt",1,true) or n=="rx" or n=="rxbt" or n:find("railv",1,true))
    and not (crsf==0x08 and kind=="battery") then kind="receiver"
  elseif n:find("cell",1,true) and not (app and app>=0x0300 and app<=0x030F) then kind="cell"
  elseif n:find("total",1,true) and (unit=="V" or unit=="mV") then kind="total"
  elseif not kind then
    if n:find("vbat",1,true) or n:find("pack",1,true) or n:find("lipo",1,true) or n=="escvoltage" or n=="vfas" or n=="fasv" then kind="battery"
    elseif n=="adc2" or n=="volt" or n=="voltage" or n=="batt" or n=="battery"
      or n:match("^a[1-4]$") or n=="extv" then kind,confirm="battery",true
    elseif n=="vfr" or n=="lq" or n=="rxlq" or n=="rqly" or n=="rqlty" or n:find("rssi",1,true) or n=="1rss" or n=="2rss" or n=="rxrssi1" or n=="rxrssi2" or n:find("quality",1,true) then kind="link"
    elseif n:find("consum",1,true) or n=="used" or n=="mah" or n=="capa" or n=="rxcons" then kind="consumed"
    elseif n:find("curr",1,true) or n:find("amp",1,true) or n=="ibat" then kind="current"
    elseif n:find("rpm",1,true) or n:find("headspeed",1,true) or unitId==UNIT_RPM and UNIT_RPM~=nil
      or u=="rpm" or u=="r/m" or u=="r/min" then kind="rpm"
    elseif n:find("fuel",1,true) or n=="bat%" or n=="batt%" or n=="battery%" or n=="batteryremaining" then kind="fuel"
    elseif n:find("temp",1,true) or n:match("^tmp%d?$") then kind="temperature"
    elseif n:find("alt",1,true) then kind="altitude"
    elseif (n:find("speed",1,true) or n=="gspd" or n=="aspd" or n=="spd")
      and n~="vspeed" and not n:find("vertical",1,true) then kind="speed" end
  end
  if (not crsf or crsf==0) and excludedLink then kind="other" end
  if kind=="link" then
    local quality = percentage(u,unitId)
    if quality and crsf~=0x14 then priority=link=="rxvfr" and 0 or 1 end
    if not quality or link and link:sub(1,4)=="rssi" then confirm=true end
  elseif kind=="current" then
    if n:find("servo",1,true) or n:match("^srv%d") or n:match("^ch%d")
      or crsf~=0x08 and (n:match("^rx") or n:find("receiver",1,true)) then
      confirm=true
    end
  end
  if kind=="fuel" and (n=="bat%" or n=="batt%" or n=="battery%" or n=="batteryremaining") then confirm=true end
  local value, age = call(src,"value"), call(src,"age")
  return {source=src, id=CATEGORY_TELEMETRY_SENSOR..":"..member..":0", name=name,
    unit=unit, unitKey=u, unitId=unitId, kind=kind, app=app, sub=sub, crsf=crsf, value=value,
    phys=call(src,"physId"),band=call(src,"band"),link=link,confirm=confirm,priority=priority,
    fresh=finite(value) and finite(age) and age>=0 and age<=3000}
end
local function accepts(kind, item)
  if item.kind~=kind and not (kind=="bec" and item.kind=="receiver") then return false end
  local u = item.unitKey
  local function units(...)
    for i=1,select("#",...) do
      local id=_G[select(i,...)]
      if id~=nil and item.unitId==id then return true end
    end
    return false
  end
  if kind=="battery" or kind=="total" or kind=="bec" then
    return item.value>0 and (units("UNIT_VOLT","UNIT_MILLIVOLT") or u=="v" or u=="mv")
  elseif kind=="current" then return units("UNIT_AMPERE","UNIT_MILLIAMPERE") or u=="a" or u=="ma"
  elseif kind=="consumed" then return item.value>=0 and (units("UNIT_MILLIAMPERE_HOUR","UNIT_AMPERE_HOUR") or u=="mah" or u=="ah")
  elseif kind=="fuel" then return item.value>=0 and item.value<=100 and (units("UNIT_PERCENT") or u=="%")
  elseif kind=="rpm" then return units("UNIT_RPM") or u=="rpm" or u=="r/m" or u=="r/min"
  elseif kind=="link" then
    if item.link and item.link:find("vfr",1,true) then return percentage(u,item.unitId) end
    return units("UNIT_PERCENT","UNIT_DB","UNIT_DBM") or u=="%" or u=="db" or u=="dbm"
  elseif kind=="temperature" then return units("UNIT_CELSIUS","UNIT_FAHRENHEIT") or u=="°c" or u=="°f" or u=="c" or u=="f"
  elseif kind=="altitude" then return units("UNIT_METER","UNIT_FOOT") or u=="m" or u=="ft"
  elseif kind=="speed" then return units("UNIT_KILOMETER_PER_HOUR","UNIT_METER_PER_SECOND","UNIT_MILE_PER_HOUR","UNIT_KNOT")
    or u=="km/h" or u=="m/s" or u=="mph" or u=="m/h" or u=="kts" or u=="kt" or u=="knots" end
  return false
end
local function slotPriority(slot, link)
  if slot==link then return 1 end
  if slot=="rssi24" and link=="rssigeneric" or slot=="rssi900" and link=="rssilora"
    or slot=="vfr900" and link=="vfrlora" then return 2 end
end
local function matches(row, item)
  return accepts(row.kind,item)
    or row.slot and slotPriority(row.slot,item.link) and accepts("link",item)
end
local function packCells(source, chemistry)
  local item=read(source)
  if not item or not item.fresh or not accepts("battery",item) then return nil end
  local millivolts=item.unitKey=="mv" or UNIT_MILLIVOLT~=nil and item.unitId==UNIT_MILLIVOLT
  local volts=millivolts and item.value/1000 or item.value
  if OPTION_CELLS_COUNT and item.app and item.app>=0x0300 and item.app<=0x030F then
    local count=call(source,"value",{options=OPTION_CELLS_COUNT})
    if finite(count) and count>=1 and count<=12 and count==math.floor(count)
      and volts/count>=2.5 and volts/count<=4.55 then return count,"reported" end
  end
  if chemistry~=1 then return nil end
  local fewest=math.max(1,math.ceil(volts/4.25))
  if fewest>12 then return nil end
  local most=math.floor(volts/3.0)
  if fewest==most then return fewest,"estimated" end
  -- A charged pack can resemble a higher-cell pack that is partly discharged.
  if fewest<most and volts/fewest>=4.10 then return fewest,"charged" end
end
local function proposedCells(w, first, second)
  if w.cellCount~=0 or w.powerProfile==4 then return nil end
  local count, confidence=packCells(first,w.batteryType)
  if count and w.powerProfile==2 then
    local other, quality=packCells(second,w.batteryType)
    if other~=count then return nil end
    if quality=="charged" then confidence=quality
    elseif confidence=="reported" then confidence=quality end
  end
  return count,confidence
end
local function available(w, api)
  if not w.armSwitch or type(w.armSwitch)=="string" then
    return false, "Assign arm switch before detecting sensors"
  end
  if w._armed or w.flightActive then return false, "Disarm before detecting sensors" end
  local value = call(w.armSwitch,"value")
  if type(value)=="boolean" then value=value and 1 or 0 end
  if not finite(value) then return false, "Cannot read Arm; check its source" end
  local ok, armed = pcall(api.armed, w)
  if not ok or armed~=false or value>0 then return false, "Disarm before detecting sensors" end
  if system.isSensorDiscoverActive then
    local ok,active=pcall(system.isSensorDiscoverActive)
    if not ok or active then return false, "Stop ETHOS telemetry discovery first" end
  end
  local event = _G.SYSTEM_EVENT_TELEMETRY_ACTIVE or _G.TELEMETRY_ACTIVE
  if event then
    local ok, src = pcall(system.getSource, {category=CATEGORY_SYSTEM_EVENT, member=event})
    if ok and call(src,"state")==false then return false, "Connect telemetry before detecting sensors" end
  end
  return true
end
local function scan(w, api)
  if not system.getSources or not form.openWaitDialog then
    return nil, "Sensor detection needs ETHOS 26.1 or later"
  end
  local ok, reason = available(w, api)
  if not ok then return nil, reason end
  local success, sources = pcall(system.getSources, CATEGORY_TELEMETRY_SENSOR)
  if not success or type(sources)~="table" then return nil, "Cannot read telemetry sensors" end
  if #sources>256 then return nil, "Too many sensors; use manual source selection" end
  return {model=model.path(), profile=w.powerProfile, cells=w.cellCount, chemistry=w.batteryType,
    items={}, rows={}, sources=sources, tr=api.tr,
    seen={}, names={}, index=1, roleIndex=1, itemIndex=1}
end
local function step(w, plan)
  if plan.ready then return true end
  if plan.rowsReady then
    local row=plan.rows[plan.choiceRow]
    if not row then plan.ready=true;return true end
    if not row.values then
      local current=row.original and (call(row.original,"name") or tostring(row.original))
      local empty=#row.candidates>1 and "Choose source" or "Not assigned"
      row.values={{current and (plan.tr(w,"Keep")..": "..current) or plan.tr(w,empty),0}}
    end
    local i,item=plan.choiceItem,row.candidates[plan.choiceItem]
    if not item then plan.choiceRow,plan.choiceItem=plan.choiceRow+1,1;return false end
    local name=item.name
    if plan.names[name]>1 then name=name.." #"..tostring(call(item.source,"member"))end
    local decimals=call(item.source,"decimals") or 0
    decimals=finite(decimals) and math.max(0,math.min(3,math.floor(decimals))) or 0
    row.values[#row.values+1]={name.." / "..string.format("%."..decimals.."f",item.value)..item.unit,i}
    plan.choiceItem=plan.choiceItem+1
    return false
  end
  if plan.sources then
    local src=plan.sources[plan.index]
    if not src then
      plan.sources=nil
      table.sort(plan.items,function(a,b)return a.id<b.id end)
      return false
    end
    local item = read(src)
    if item and not plan.seen[item.id] then
      plan.items[#plan.items+1], plan.seen[item.id] = item, true
      plan.names[item.name]=(plan.names[item.name] or 0)+1
      if item.fresh and item.link and item.link~="rssigeneric" and accepts("link",item) then plan.frsky=true end
    end
    plan.index=plan.index+1
    return false
  end
  local role=roles[plan.roleIndex]
  if not role then plan.seen=nil;plan.rowsReady=true;plan.choiceRow,plan.choiceItem=1,1;return false end
  if not plan.row then
    if (not role[4] or role[4]==w.powerProfile)
      and not (w.powerProfile==2 and role[3]=="fuel")
      and not (w.powerProfile==4 and (role[3]=="battery" or role[3]=="consumed")) then
      plan.row={key=role[1],label=role[2],kind=role[3],slot=plan.frsky and role[5],
        original=w[role[1]],candidates={},selected=0}
    else plan.roleIndex=plan.roleIndex+1;return false end
  end
  local row,item=plan.row,plan.items[plan.itemIndex]
  if item then
    if item.fresh and matches(row,item) then row.candidates[#row.candidates+1]=item end
    plan.itemIndex=plan.itemIndex+1
    return false
  end
  -- Pack position cannot be inferred from matching units or sensor order.
  if row.original==nil and not (w.powerProfile==2 and row.kind=="battery") then
    local best,priority,matches=nil,math.huge,0
    for i,item in ipairs(row.candidates)do
      local rank
      if row.slot then
        rank=slotPriority(row.slot,item.link)
      elseif not item.confirm and not (row.kind=="fuel" and w.powerProfile~=4) then
        rank=item.priority
      end
      if rank then
        if rank<priority then best,priority,matches=i,rank,1
        elseif rank==priority then matches=matches+1 end
      end
    end
    if matches==1 then row.selected=best end
  end
  plan.rows[#plan.rows+1]=row
  plan.row,plan.roleIndex,plan.itemIndex=nil,plan.roleIndex+1,1
  return false
end
local function apply(w, api, plan)
  local ok, reason = available(w, api)
  if not ok then return false, reason end
  if not plan or not plan.ready then return false,"Wait for sensor detection to finish" end
  if plan.model~=model.path() or plan.profile~=w.powerProfile then return false, "Model or profile changed; detect again" end
  if plan.cells~=w.cellCount or plan.chemistry~=w.batteryType then return false,"Battery setup changed; detect again" end
  local picks, power = {}, {}
  for _, row in ipairs(plan.rows) do
    if w[row.key]~=row.original then return false, "Assignments changed; detect again" end
    if row.selected~=0 then
      if not finite(row.selected) or row.selected~=math.floor(row.selected) then return false,"Invalid selection; detect again" end
      local old = row.candidates[row.selected]
      if not old then return false, "Invalid selection; detect again" end
      local source = telemetry.settings.resolve(old.id)
      local item = read(source)
      if not item or not item.fresh or item.id~=old.id or item.name~=old.name or item.unit~=old.unit or item.unitId~=old.unitId
        or item.app~=old.app or item.sub~=old.sub or item.crsf~=old.crsf
        or item.phys~=old.phys or item.band~=old.band or not matches(row,item) then
        return false, "A selected sensor changed or stopped; detect again"
      end
      picks[row.key] = source
    end
    if row.kind=="battery" or row.kind=="total" then
      local source = picks[row.key] or row.original
      if source then
        local ok,id=pcall(telemetry.settings.specification,source)
        if not ok or type(id)~="string" or id=="" then return false,"A source is unavailable; select it again" end
        if power[id] then return false, "Choose different sensors for each pack and total" end
        power[id]=true
      end
    end
  end
  local cells, confidence=proposedCells(w,picks.batterySource or w.batterySource,picks.battery2Source or w.battery2Source)
  local selectedCells=plan.cellChoice
  if selectedCells and selectedCells~=0 and (selectedCells~=cells or confidence~=plan.cellConfidence) then
    return false,"Pack or cell count changed; detect again"
  end
  if selectedCells==nil and confidence~="charged" then selectedCells=cells end
  for i,key in ipairs(telemetrySlots) do
    local flightKey="inFlight"..i.."Source"
    if not w[flightKey] then
      local existing=not picks[key] and read(w[key])
      picks[flightKey]=picks[key] or (existing and existing.fresh and existing.source or nil)
    end
  end
  local count=0
  if selectedCells and selectedCells~=0 then
    w.cellCount,count=selectedCells,1
  end
  for key, src in pairs(picks) do if w[key]~=src then
    w[key]=src;count=count+1
    if key=="rssiSource" then w.linkMin,w.linkMinSource,w.linkSeenAt=nil,nil,nil end
  end end
  if count>0 then api.changed() end
  return true, count
end
local function message(w,api,reason)
  form.openDialog({title=api.tr(w,"Detect sensors"),message=api.tr(w,reason),buttons={{label="OK",action=function()return true end}}})
end
local function detect(w,api,done)
  local plan,reason=scan(w,api)
  if not plan then message(w,api,reason);return end
  local usage=system.getInstructionsUsage
  local dialog,finished
  local function finish(result,reason)
    finished=true;plan=nil;done(result);dialog:close()
    if reason then message(w,api,reason)end
  end
  dialog=form.openWaitDialog({title=api.tr(w,"Detect sensors"),message=api.tr(w,"Reading sensors for review"),progress=false,
    wakeup=function()
      if not plan then return end
      local ok,reason=available(w,api)
      if plan.model~=model.path() or plan.profile~=w.powerProfile then ok,reason=false,"Model or profile changed; detect again" end
      if not ok then finish(nil,reason);return end
      local memory=system.getMemoryUsage and system.getMemoryUsage()
      if memory and (memory.luaRamAvailable or math.huge)<256*1024 then
        finish(nil,"Low Lua memory; restart to edit setup");return
      end
      local batch=plan.sources and 4 or 24
      for _=1,batch do
        if usage and usage()>=70 then break end
        if step(w,plan)then
          finish(plan);break
        end
      end
    end,
    close=function()
      if not finished then done(nil)end
      plan=nil
    end})
end
local function review(w,api,plan,back)
  local ok,reason=available(w,api)
  if not ok then message(w,api,reason);return end
  if not plan or not plan.ready then message(w,api,"Detect sensors first");return end
  if plan.model~=model.path() or plan.profile~=w.powerProfile then message(w,api,"Model or profile changed; detect again");return end
  local function text(key) return api.tr(w,key) end
  form.clear()
  if not api.setupMemoryAvailable()then return end
  form.addLine(text("Review detected sensors"))
  form.addLine(text("Check pack voltage and LQ"))
  if w.powerProfile==2 then form.addLine(text("Choose Pack 1 and Pack 2"))end
  local first, second, cellField
  local function selectedSource(row)
    local item=row and row.candidates[row.selected]
    return item and item.source or (row and row.original)
  end
  local function cellOptions()
    local cells, confidence=proposedCells(w,selectedSource(first),selectedSource(second))
    plan.cellChoice,plan.cellConfidence=0,confidence
    local values={{text("Keep unset"),0}}
    if cells then
      local label=cells.."S "..(confidence=="charged" and text("if fully charged") or "("..text(confidence)..")")
      values[2]={label,cells}
      if confidence~="charged" then plan.cellChoice=cells end
    end
    return values
  end
  for _,row in ipairs(plan.rows)do
    if row.key=="batterySource" then first=row
    elseif row.key=="battery2Source" then second=row end
    local label=text(row.label)
    if #row.candidates>1 then label=label.." ("..#row.candidates..")" end
    form.addChoiceField(form.addLine(label),nil,row.values,
      function()return row.selected end,function(value)
        row.selected=value
        if cellField and (row==first or row==second) then cellField:values(cellOptions()) end
      end)
    if w.cellCount==0 and (row==first and w.powerProfile~=2 or row==second) then
      cellField=form.addChoiceField(form.addLine(text("LiPo cells")),nil,cellOptions(),
        function()return plan.cellChoice end,function(value)plan.cellChoice=value end)
    end
  end
  local function close()
    for _,row in ipairs(plan.rows)do row.candidates,row.values,row.original=nil,nil,nil end
    plan=nil;form.clear();if api.setupMemoryAvailable()then back()end
  end
  form.addButton(form.addLine(""),nil,{text=text("Apply"),press=function()
    local ok,err=apply(w,api,plan)
    if ok then close()else message(w,api,err)end
  end})
  form.addButton(form.addLine(""),nil,{text=text("Cancel"),press=close})
  if #plan.items==0 then form.addLine(text("Discover in Model > Telemetry"))end
end
return {scan=scan,step=step,apply=apply,detect=detect,review=review}
