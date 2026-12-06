local ADDON, ns = ...
local K = ns.K
local C = K.C

local win, tabs, clock, ticker
local page = 1
local pages = {}
local taskList, taskInput, taskKind = nil, nil, "daily"
local remList, remText, remValue, remDay, remHint
local form = { kind = "timer", wday = 3, charOnly = false }
local lockList, holList, lockEmpty, holEmpty

local KINDS = {
  { value = "timer", text = "In minutes" },
  { value = "daily", text = "Every day at" },
  { value = "weekly", text = "Every week on" },
  { value = "dailyreset", text = "At daily reset" },
  { value = "weeklyreset", text = "At weekly reset" },
  { value = "login", text = "Every login" },
}

local function Box(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(14, 14)
  K.Fill(b, C.panel)
  K.Border(b, C.line)
  b.mark = K.Tex(b, "ARTWORK", C.gold)
  b.mark:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
  b.mark:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
  return b
end

local function CharName(c, key)
  return K.Colored(c.name or (key:match("^[^-]+") or key), K.ClassHex(c.class))
end

-- checklist rows
local function MakeTaskRow(parent)
  local r = K.Row(parent)
  r.box = Box(r)
  r.box:SetPoint("LEFT", r, "LEFT", 6, 0)
  r.text = K.Text(r, 12)
  r.text:SetPoint("LEFT", r, "LEFT", 28, 0)
  r.text:SetWidth(300)
  r.kind = K.Text(r, 11, C.dim)
  r.kind:SetPoint("LEFT", r, "LEFT", 334, 0)
  r.kind:SetWidth(60)
  r.alts = K.Text(r, 11, C.dim)
  r.alts:SetPoint("LEFT", r, "LEFT", 398, 0)
  r.alts:SetWidth(110)
  r.del = K.Button(r, "x", 18, 16)
  r.del:SetPoint("RIGHT", r, "RIGHT", -2, 0)
  r:SetScript("OnEnter", function(self)
    local t = self.task
    if not t then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(t.text)
    for key, c in pairs(ns.db.chars) do
      GameTooltip:AddDoubleLine(CharName(c, key), ns.TaskDone(t, key) and "|cff80d080done|r" or "|cff999999not yet|r")
    end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return r
end

local function UpdateTaskRow(r, t)
  r.task = t
  local done = ns.TaskDone(t)
  r.box.mark:SetShown(done)
  local c = done and C.dim or C.text
  r.text:SetTextColor(c[1], c[2], c[3], 1)
  r.text:SetText(t.text)
  r.kind:SetText(t.kind)
  local d, n = ns.DoneCount(t)
  r.alts:SetText(format("%d of %d characters", d, n))
  r.box:SetScript("OnClick", function()
    ns.ToggleTask(t)
    ns.Refresh()
  end)
  r.del:SetScript("OnClick", function()
    K.Confirm("Remove \"" .. t.text .. "\" from the checklist?", function()
      ns.DeleteTask(t.id)
      ns.Refresh()
    end)
  end)
end

-- reminder rows
local function MakeRemRow(parent)
  local r = K.Row(parent)
  r.box = Box(r)
  r.box:SetPoint("LEFT", r, "LEFT", 6, 0)
  r.text = K.Text(r, 12)
  r.text:SetPoint("LEFT", r, "LEFT", 28, 0)
  r.text:SetWidth(200)
  r.desc = K.Text(r, 11, C.dim)
  r.desc:SetPoint("LEFT", r, "LEFT", 234, 0)
  r.desc:SetWidth(200)
  r.next = K.Text(r, 11, C.gold, "RIGHT")
  r.next:SetPoint("LEFT", r, "LEFT", 438, 0)
  r.next:SetWidth(84)
  r.del = K.Button(r, "x", 18, 16)
  r.del:SetPoint("RIGHT", r, "RIGHT", -2, 0)
  return r
end

local function UpdateRemRow(r, rem)
  r.box.mark:SetShown(rem.on ~= false)
  r.text:SetText(rem.text)
  r.desc:SetText(ns.Describe(rem))
  local n = ns.NextIn(rem)
  if rem.on == false then
    r.next:SetText(rem.kind == "timer" and "done" or "off")
  elseif n then
    r.next:SetText("in " .. K.Duration(n))
  else
    r.next:SetText("")
  end
  r.box:SetScript("OnClick", function()
    rem.on = rem.on == false
    if rem.on and rem.kind == "timer" and (rem.at or 0) <= time() then rem.on = false end
    ns.Refresh()
  end)
  r.del:SetScript("OnClick", function()
    ns.DeleteReminder(rem.id)
    ns.Refresh()
  end)
end

local function MakeLockRow(parent)
  local r = K.Row(parent)
  r.char = K.Text(r, 12)
  r.char:SetPoint("LEFT", r, "LEFT", 6, 0)
  r.char:SetWidth(140)
  r.inst = K.Text(r, 12)
  r.inst:SetPoint("LEFT", r, "LEFT", 150, 0)
  r.inst:SetWidth(230)
  r.prog = K.Text(r, 12, C.dim, "RIGHT")
  r.prog:SetPoint("LEFT", r, "LEFT", 384, 0)
  r.prog:SetWidth(50)
  r.reset = K.Text(r, 11, C.gold, "RIGHT")
  r.reset:SetPoint("LEFT", r, "LEFT", 440, 0)
  r.reset:SetWidth(96)
  return r
end

local function UpdateLockRow(r, item)
  local l = item.l
  r.char:SetText(CharName(item.c, item.key))
  r.inst:SetText(l.name .. ((l.diff and l.diff ~= "") and ("  |cff999999" .. l.diff .. "|r") or ""))
  r.prog:SetText((l.total and l.total > 0) and format("%d/%d", l.done or 0, l.total) or "")
  r.reset:SetText("in " .. K.Duration((l.resetAt or 0) - time()))
end

local function MakeHolRow(parent)
  local r = K.Row(parent)
  r.title = K.Text(r, 12)
  r.title:SetPoint("LEFT", r, "LEFT", 6, 0)
  r.title:SetWidth(320)
  r.when = K.Text(r, 11, C.gold)
  r.when:SetPoint("LEFT", r, "LEFT", 330, 0)
  r.when:SetWidth(200)
  return r
end

local function UpdateHolRow(r, h)
  r.title:SetText(h.title)
  if h.inDays == 0 then
    r.when:SetText("now")
  elseif h.inDays == 1 then
    r.when:SetText("tomorrow")
  else
    r.when:SetText(format("in %d days", h.inDays))
  end
end

local function UpdateClock()
  if clock then
    clock:SetText(format("Daily  |cffffffff%s|r     Weekly  |cffffffff%s|r", K.Duration(ns.SecsDaily()), K.Duration(ns.SecsWeekly())))
  end
end

local function UpdateForm()
  local k = form.kind
  remValue:SetShown(k == "timer" or k == "daily" or k == "weekly")
  remDay:SetShown(k == "weekly")
  if k == "timer" then
    remValue.ph:SetText("minutes")
    remHint:SetText("Fires once, that many minutes from now.")
  elseif k == "daily" or k == "weekly" then
    remValue.ph:SetText("18:30")
    remHint:SetText("Time of day on your computer's clock, 24h. Missed while offline: you get it at your next login.")
  elseif k == "login" then
    remHint:SetText("Shown a few seconds after every login.")
  else
    remHint:SetText("Fires when the server resets, or at your next login after it.")
  end
end

local function AddReminderFromForm()
  local r = { kind = form.kind, text = remText:GetText() }
  if form.charOnly then r.char = ns.me end
  if r.kind == "timer" then
    local mins = tonumber(remValue:GetText())
    if not mins or mins <= 0 then
      K.Print("type how many minutes")
      return
    end
    r.at = time() + math.floor(mins * 60)
  elseif r.kind == "daily" or r.kind == "weekly" then
    local h, m = ns.ParseTime(remValue:GetText())
    if not h then
      K.Print("type a time like 18:30")
      return
    end
    r.hour, r.min = h, m
    if r.kind == "weekly" then r.wday = form.wday end
  end
  if not ns.AddReminder(r) then
    K.Print("type what to remind you of")
    return
  end
  remText:SetText("")
  remValue:SetText("")
  remText:ClearFocus()
  remValue:ClearFocus()
  ns.Refresh()
end

local function ShowPage(p)
  for i, set in ipairs(pages) do
    for _, w in ipairs(set) do w:SetShown(i == p) end
  end
end

function ns.Refresh()
  if not win or not win:IsShown() then return end
  UpdateClock()
  ShowPage(page)
  if page == 1 then
    taskList.SetData(ns.db.tasks)
  elseif page == 2 then
    remList.SetData(ns.db.reminders)
    UpdateForm()
  elseif page == 3 then
    local l = ns.Lockouts()
    lockList.SetData(l)
    lockEmpty:SetShown(#l == 0)
  else
    local h = ns.Holidays()
    holList.SetData(h)
    holEmpty:SetShown(#h == 0)
  end
end

local function Build()
  local o = ns.db.opt
  win = K.Window("AureliaResetsWindow", "Aurelia  |cff999999Reset Timers|r", 600, 480, ns.db.ui.pos)
  clock = K.Text(win, 12, C.gold, "RIGHT")
  clock:SetPoint("TOPRIGHT", win, "TOPRIGHT", -16, -48)

  -- checklist
  taskInput = K.Input(win, 300, "Something to do every day or week", nil)
  taskInput:SetPoint("TOPLEFT", win, "TOPLEFT", 16, -76)
  local kindSel = K.Select(win, 90, function()
    return { { value = "daily", text = "Daily" }, { value = "weekly", text = "Weekly" } }
  end, function() return taskKind end, function(v) taskKind = v end)
  kindSel:SetPoint("LEFT", taskInput, "RIGHT", 10, 0)
  local addTask = K.Button(win, "Add", 60, 22, function()
    if ns.AddTask(taskInput:GetText(), taskKind) then
      taskInput:SetText("")
      taskInput:ClearFocus()
      ns.Refresh()
    end
  end)
  addTask:SetPoint("LEFT", kindSel, "RIGHT", 8, 0)
  taskInput:SetScript("OnEnterPressed", function() addTask:Click() end)
  taskList = K.List(win, 22, MakeTaskRow, UpdateTaskRow)
  taskList:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -106)
  taskList:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 44)
  local taskHint = K.Text(win, 11, C.dim)
  taskHint:SetPoint("BOTTOMLEFT", taskList, "TOPLEFT", 4, 34)

  -- reminders
  remText = K.Input(win, 180, "Remind me to...", nil)
  remText:SetPoint("TOPLEFT", win, "TOPLEFT", 16, -76)
  local kindRem = K.Select(win, 130, function() return KINDS end, function() return form.kind end, function(v)
    form.kind = v
    UpdateForm()
  end)
  kindRem:SetPoint("LEFT", remText, "RIGHT", 8, 0)
  remValue = K.Input(win, 60, "minutes", nil)
  remValue:SetPoint("LEFT", kindRem, "RIGHT", 8, 0)
  remDay = K.Select(win, 100, function()
    local t = {}
    for i, d in ipairs(ns.DAYS) do t[#t + 1] = { value = i, text = d } end
    return t
  end, function() return form.wday end, function(v) form.wday = v end)
  remDay:SetPoint("LEFT", remValue, "RIGHT", 8, 0)
  local addRem = K.Button(win, "Add", 50, 22, AddReminderFromForm)
  addRem:SetPoint("TOPRIGHT", win, "TOPRIGHT", -16, -74)
  remText:SetScript("OnEnterPressed", AddReminderFromForm)
  remValue:SetScript("OnEnterPressed", AddReminderFromForm)
  local only = K.Check(win, "This character only", function() return form.charOnly end, function(v) form.charOnly = v end)
  only:SetPoint("TOPLEFT", win, "TOPLEFT", 16, -106)
  remHint = K.Text(win, 11, C.dim)
  remHint:SetPoint("LEFT", only.label, "RIGHT", 16, 0)
  remHint:SetPoint("RIGHT", win, "RIGHT", -16, 0)
  remList = K.List(win, 22, MakeRemRow, UpdateRemRow)
  remList:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -128)
  remList:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 44)

  -- lockouts and holidays
  lockList = K.List(win, 22, MakeLockRow, UpdateLockRow)
  lockList:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -76)
  lockList:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 44)
  lockEmpty = K.Text(win, 12, C.dim, "CENTER")
  lockEmpty:SetPoint("CENTER", win, "CENTER", 0, 0)
  lockEmpty:SetText("No saved instances. Characters are added when you log in on them.")
  holList = K.List(win, 22, MakeHolRow, UpdateHolRow)
  holList:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -76)
  holList:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 44)
  holEmpty = K.Text(win, 12, C.dim, "CENTER")
  holEmpty:SetPoint("CENTER", win, "CENTER", 0, 0)
  holEmpty:SetText("No holidays in the next two weeks (or the calendar is still loading).")

  -- options
  local snd = K.Check(win, "Sound", function() return o.sound end, function(v) o.sound = v end)
  snd:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 16, 16)
  local sum = K.Check(win, "Login summary", function() return o.loginSummary end, function(v) o.loginSummary = v end,
    "One chat line at login: time to the resets and how much of the checklist is done.")
  sum:SetPoint("LEFT", snd.label, "RIGHT", 16, 0)
  local mm = K.Check(win, "Minimap button", function() return not o.minimap.hide end, function(v)
    o.minimap.hide = not v
    ns.UpdateMinimap()
  end)
  mm:SetPoint("LEFT", sum.label, "RIGHT", 16, 0)
  local day = K.Select(win, 170, function()
    local t = { { value = 0, text = "Weekly reset: auto" } }
    for i, d in ipairs(ns.DAYS) do t[#t + 1] = { value = i, text = "Weekly reset: " .. d } end
    return t
  end, function() return o.weeklyDay end, function(v)
    o.weeklyDay = v
    ns.Refresh()
  end)
  day:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -16, 12)
  K.Tip(day, "Weekly reset day", "Auto uses the game (Retail) or your region. Pick a day if your server resets on another one.")

  pages[1] = { taskInput, kindSel, addTask, taskList, taskHint }
  pages[2] = { remText, kindRem, remValue, remDay, addRem, only, remHint, remList }
  pages[3] = { lockList }
  pages[4] = { holList }
  tabs = K.Tabs(win, { "Checklist", "Reminders", "Lockouts", "Holidays" }, function(i)
    page = i
    lockEmpty:Hide()
    holEmpty:Hide()
    ns.Refresh()
  end)
  win:SetScript("OnShow", function()
    if not ticker then
      ticker = C_Timer.NewTicker(1, function()
        UpdateClock()
        if page == 2 or page == 3 then ns.Refresh() end
      end)
    end
    ns.Refresh()
  end)
  win:SetScript("OnHide", function()
    if ticker then
      ticker:Cancel()
      ticker = nil
    end
  end)
  taskList.Layout()
  remList.Layout()
  lockList.Layout()
  holList.Layout()
  tabs.Select(1)
end

function ns.Show(p)
  if not ns.db then return end
  if not win then Build() end
  win:Show()
  tabs.Select(p or tabs.current or 1)
end

function ns.Toggle()
  if win and win:IsShown() then win:Hide() else ns.Show() end
end

function ns.CreateMinimap()
  ns.mm = K.MinimapButton("Interface\\Icons\\INV_Misc_PocketWatch_01", ns.db.opt.minimap, function() ns.Toggle() end,
    "Aurelia: Reset Timers", function()
      return format("Daily reset in %s\nWeekly reset in %s\n\nClick to open. Drag to move.", K.Duration(ns.SecsDaily()), K.Duration(ns.SecsWeekly()))
    end)
end

function ns.UpdateMinimap()
  if ns.mm then ns.mm:SetShown(not ns.db.opt.minimap.hide) end
end
