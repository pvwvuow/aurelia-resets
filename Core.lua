local ADDON, ns = ...
local K = ns.K
ns.title = "Reset Timers"

local DEFAULTS = {
  v = 1,
  chars = {},
  tasks = {},
  reminders = {},
  nextId = 1,
  ui = { pos = {} },
  opt = { sound = true, weeklyDay = 0, loginSummary = true, minimap = { angle = 250, hide = false } },
}

local db, cur
ns.DAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

-- resets -------------------------------------------------------------------------------------
local function ValidDaily(s)
  s = tonumber(s)
  if s and s > 0 and s <= 86400 then return s end
end

-- Seconds to the daily reset. Right after login GetQuestResetTime can answer with a timestamp
-- instead of a countdown; that is never used. The last good answer is kept (as the time of the
-- reset) so a client that answers late still shows the right countdown.
function ns.SecsDaily()
  local now = time()
  local s
  if C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset then
    local ok, v = pcall(C_DateAndTime.GetSecondsUntilDailyReset)
    s = ok and ValidDaily(v)
  end
  if not s and GetQuestResetTime then
    local ok, v = pcall(GetQuestResetTime)
    s = ok and ValidDaily(v)
  end
  if s then
    if db then db.dailyAt = now + s end
    return s
  end
  local at = db and tonumber(db.dailyAt)
  if at then
    while at <= now do at = at + 86400 end
    return at - now
  end
  return 86400
end

-- os.date wday: 1 = Sunday. Americas Tuesday, Europe Wednesday, Asia Thursday.
-- The weekday is the one on the region's own clock: Korea and Taiwan reset on Thursday morning
-- there, which is still Wednesday in UTC. Offsets are those regions' clocks against UTC.
local REGION_DAY = { [1] = 3, [2] = 5, [3] = 4, [4] = 5, [5] = 5 }
local REGION_OFFSET = { [2] = 9 * 3600, [4] = 8 * 3600, [5] = 8 * 3600 }
local function Region()
  return GetCurrentRegion and GetCurrentRegion() or 1
end

function ns.WeeklyDay()
  local d = (db and db.opt.weeklyDay) or 0
  if d >= 1 and d <= 7 then return d end
  return REGION_DAY[Region()] or 3
end

-- true when the weekly countdown is worked out here (no weekly API, or a reset day was chosen)
function ns.WeeklyEstimated()
  if ((db and db.opt.weeklyDay) or 0) ~= 0 then return false end
  return not (C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset)
end

function ns.SecsWeekly()
  if ((db and db.opt.weeklyDay) or 0) == 0 and C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset then
    local ok, v = pcall(C_DateAndTime.GetSecondsUntilWeeklyReset)
    local s = ok and tonumber(v)
    if s and s > 0 and s <= 7 * 86400 then return s end
  end
  local now = time()
  local at = now + ns.SecsDaily()
  local want = ns.WeeklyDay()
  local off = REGION_OFFSET[Region()] or 0
  for k = 0, 6 do
    local t = at + k * 86400
    if date("!*t", t + off).wday == want then return t - now end
  end
  return ns.SecsDaily()
end

function ns.LastReset(kind)
  local now = time()
  if kind == "weekly" then return now + ns.SecsWeekly() - 7 * 86400 end
  return now + ns.SecsDaily() - 86400
end

-- checklist ----------------------------------------------------------------------------------
function ns.AddTask(text, kind)
  text = strtrim(text or "")
  if text == "" then return nil end
  local id = db.nextId
  db.nextId = id + 1
  db.tasks[#db.tasks + 1] = { id = id, text = text, kind = (kind == "weekly") and "weekly" or "daily" }
  return id
end

function ns.TaskDone(task, key)
  local c = db.chars[key or ns.me]
  local t = c and c.checks and c.checks[task.id]
  return t ~= nil and t > ns.LastReset(task.kind)
end

function ns.ToggleTask(task)
  if ns.TaskDone(task) then cur.checks[task.id] = nil else cur.checks[task.id] = time() end
end

function ns.DoneCount(task)
  local done, total = 0, 0
  for key in pairs(db.chars) do
    total = total + 1
    if ns.TaskDone(task, key) then done = done + 1 end
  end
  return done, total
end

function ns.DeleteTask(id)
  for i = #db.tasks, 1, -1 do
    if db.tasks[i].id == id then table.remove(db.tasks, i) end
  end
  for _, c in pairs(db.chars) do
    if c.checks then c.checks[id] = nil end
  end
end

-- reminders ----------------------------------------------------------------------------------
-- kind: timer (once, r.at), daily (r.hour, r.min), weekly (r.wday, r.hour, r.min),
-- dailyreset, weeklyreset, login. r.char = only on that character.
function ns.AddReminder(r)
  r.text = strtrim(r.text or "")
  if r.text == "" then return nil end
  r.id = db.nextId
  db.nextId = r.id + 1
  r.created = time()
  r.last = 0
  r.on = true
  db.reminders[#db.reminders + 1] = r
  return r.id
end

function ns.DeleteReminder(id)
  for i = #db.reminders, 1, -1 do
    if db.reminders[i].id == id then table.remove(db.reminders, i) end
  end
end

-- Clock reminders work on calendar days, not on 86400 seconds, so a daylight saving change
-- never moves them by an hour.
local function AtClock(base, dayShift, r)
  local t = date("*t", base)
  t.day = t.day + dayShift
  t.hour, t.min, t.sec, t.isdst = r.hour or 0, r.min or 0, 0, nil
  return time(t)
end

function ns.LastOccurrence(r, now)
  if r.kind == "timer" then return (r.at and r.at <= now) and r.at or nil end
  if r.kind == "dailyreset" then return ns.LastReset("daily") end
  if r.kind == "weeklyreset" then return ns.LastReset("weekly") end
  if r.kind == "daily" then
    local occ = AtClock(now, 0, r)
    if occ > now then occ = AtClock(now, -1, r) end
    return occ
  end
  if r.kind == "weekly" then
    local back = (date("*t", now).wday - (r.wday or 1)) % 7
    local occ = AtClock(now, -back, r)
    if occ > now then occ = AtClock(now, -back - 7, r) end
    return occ
  end
  return nil
end

function ns.NextIn(r)
  local now = time()
  if r.kind == "timer" then return r.at and (r.at - now) end
  if r.kind == "dailyreset" then return ns.SecsDaily() end
  if r.kind == "weeklyreset" then return ns.SecsWeekly() end
  local occ = ns.LastOccurrence(r, now)
  if not occ then return nil end
  return AtClock(occ, (r.kind == "weekly") and 7 or 1, r) - now
end

function ns.Describe(r)
  local s
  if r.kind == "timer" then
    s = "once at " .. date("%H:%M", r.at or 0)
  elseif r.kind == "daily" then
    s = format("every day at %02d:%02d", r.hour or 0, r.min or 0)
  elseif r.kind == "weekly" then
    s = format("every %s at %02d:%02d", ns.DAYS[r.wday or 1] or "?", r.hour or 0, r.min or 0)
  elseif r.kind == "dailyreset" then
    s = "at the daily reset"
  elseif r.kind == "weeklyreset" then
    s = "at the weekly reset"
  else
    s = "every login"
  end
  if r.char then s = s .. ", " .. (r.char:match("^[^-]+") or r.char) .. " only" end
  return s
end

function ns.Fire(r, missedAt)
  local text = r.text
  if missedAt then text = text .. "  (" .. date("%H:%M", missedAt) .. ")" end
  if RaidNotice_AddMessage and RaidWarningFrame then
    local info = (ChatTypeInfo and ChatTypeInfo.RAID_WARNING) or { r = 1, g = 0.82, b = 0.3 }
    RaidNotice_AddMessage(RaidWarningFrame, text, info)
  end
  K.Print("|cffffd24aReminder:|r " .. text)
  if db.opt.sound and PlaySound then PlaySound((SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master") end
end

function ns.CheckReminders(isLogin)
  if not db then return end
  local now = time()
  for _, r in ipairs(db.reminders) do
    if r.on ~= false and (not r.char or r.char == ns.me) then
      if r.kind == "login" then
        if isLogin then ns.Fire(r) end
      else
        local occ = ns.LastOccurrence(r, now)
        if occ and occ > (r.last or 0) and occ >= (r.created or 0) then
          r.last = now
          ns.Fire(r, (now - occ > 120) and occ or nil)
          if r.kind == "timer" then r.on = false end
        end
      end
    end
  end
end

function ns.ParseTime(s)
  s = strtrim(s or "")
  local h, m = s:match("^(%d%d?)[:%.](%d%d)$")
  if not h then
    h = s:match("^(%d%d?)$")
    m = "0"
  end
  h, m = tonumber(h), tonumber(m)
  if not h or h > 23 or m > 59 then return nil end
  return h, m
end

-- lockouts and holidays ----------------------------------------------------------------------
function ns.ScanLockouts()
  if not cur or not GetNumSavedInstances then return end
  local t, now = {}, time()
  for i = 1, GetNumSavedInstances() or 0 do
    local name, _, reset, _, locked, extended, _, isRaid, _, diffName, total, done = GetSavedInstanceInfo(i)
    if name and (locked or extended) and type(reset) == "number" and reset > 0 then
      t[#t + 1] = { name = name, diff = diffName, resetAt = now + reset, total = total, done = done, raid = isRaid }
    end
  end
  cur.lockouts = t
  cur.lockoutsSeen = now
end

function ns.Lockouts()
  local out, now = {}, time()
  for key, c in pairs(db.chars) do
    for _, l in ipairs(c.lockouts or {}) do
      if (l.resetAt or 0) > now then out[#out + 1] = { key = key, c = c, l = l } end
    end
  end
  table.sort(out, function(a, b)
    if a.key ~= b.key then return a.key < b.key end
    return a.l.name < b.l.name
  end)
  return out
end

-- Asks for the calendar. A request made while the game is still loading can be dropped, so it is
-- asked a moment after login, again later, and whenever the holidays are looked at.
function ns.RequestCalendar()
  if C_Calendar and C_Calendar.OpenCalendar then pcall(C_Calendar.OpenCalendar) end
end

function ns.HasCalendar()
  return (C_Calendar and C_Calendar.GetNumDayEvents and C_Calendar.GetDayEvent and C_DateAndTime
    and C_DateAndTime.GetCurrentCalendarTime) and true or false
end

function ns.Holidays()
  local out = {}
  if not ns.HasCalendar() then return out end
  pcall(function()
    local now = C_DateAndTime.GetCurrentCalendarTime()
    if C_Calendar.SetAbsMonth and not (CalendarFrame and CalendarFrame:IsShown()) then
      C_Calendar.SetAbsMonth(now.month, now.year)
    end
    local info = C_Calendar.GetMonthInfo and C_Calendar.GetMonthInfo(0)
    local days = (info and info.numDays) or 31
    local seen = {}
    for k = 0, 13 do
      local day, off = now.monthDay + k, 0
      if day > days then
        day = day - days
        off = 1
      end
      for i = 1, C_Calendar.GetNumDayEvents(off, day) or 0 do
        local e = C_Calendar.GetDayEvent(off, day, i)
        if type(e) == "table" and e.calendarType == "HOLIDAY" and type(e.title) == "string" and not seen[e.title] then
          seen[e.title] = true
          out[#out + 1] = { title = e.title, inDays = k, finish = e.endTime }
        end
      end
    end
  end)
  return out
end

local function Summary()
  local text = format("daily reset in %s, weekly reset in %s.", K.Duration(ns.SecsDaily()), K.Duration(ns.SecsWeekly()))
  if #db.tasks > 0 then
    local done = 0
    for _, t in ipairs(db.tasks) do
      if ns.TaskDone(t) then done = done + 1 end
    end
    text = text .. format(" Checklist: %d of %d done on this character.", done, #db.tasks)
  end
  K.Print(text)
end

-- events -------------------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(self, ev, a1)
  if ev == "ADDON_LOADED" then
    if a1 ~= ADDON then return end
    AureliaResetsDB = K.Defaults(AureliaResetsDB, DEFAULTS)
    db = AureliaResetsDB
    ns.db = db
    self:UnregisterEvent("ADDON_LOADED")
  elseif ev == "PLAYER_LOGIN" then
    ns.me = K.CharKey()
    db.chars[ns.me] = K.Defaults(db.chars[ns.me], { checks = {}, lockouts = {} })
    cur = db.chars[ns.me]
    ns.cur = cur
    cur.name = UnitName("player")
    cur.realm = GetRealmName()
    local _, class = UnitClass("player")
    cur.class = class
    cur.seen = time()
    K.On(self, "UPDATE_INSTANCE_INFO", "CALENDAR_UPDATE_EVENT_LIST", "QUEST_LOG_UPDATE")
    if ns.CreateMinimap then ns.CreateMinimap() end
    if RequestRaidInfo then RequestRaidInfo() end
    C_Timer.After(3, ns.RequestCalendar)
    C_Timer.After(30, ns.RequestCalendar)
    C_Timer.After(6, function()
      ns.CheckReminders(true)
      if db.opt.loginSummary then Summary() end
    end)
    C_Timer.NewTicker(15, function() ns.CheckReminders(false) end)
  elseif ev == "UPDATE_INSTANCE_INFO" then
    ns.ScanLockouts()
    if ns.Refresh then ns.Refresh() end
  elseif ev == "CALENDAR_UPDATE_EVENT_LIST" then
    if ns.Refresh then ns.Refresh() end
  elseif ev == "QUEST_LOG_UPDATE" then
    -- the daily countdown becomes valid with the first quest log update on older clients
    if not db.dailyAt then ns.SecsDaily() end
  end
end)
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")

SLASH_AURELIARESETS1 = "/resets"
SLASH_AURELIARESETS2 = "/areset"
SlashCmdList.AURELIARESETS = function(msg)
  if not db then return end
  msg = strtrim(msg or "")
  local cmd, rest = msg:match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  if cmd == "" then
    ns.Toggle()
  elseif cmd == "in" then
    local mins, text = rest:match("^(%d+)%s+(.+)$")
    mins = tonumber(mins)
    if mins and mins > 0 then
      ns.AddReminder({ kind = "timer", at = time() + mins * 60, text = text })
      K.Print(format("reminder in %d minutes: %s", mins, text))
      if ns.Refresh then ns.Refresh() end
    else
      K.Print("/resets in <minutes> <text>")
    end
  elseif cmd == "task" or cmd == "daily" or cmd == "weekly" then
    if ns.AddTask(rest, cmd == "weekly" and "weekly" or "daily") then
      K.Print("added to the checklist: " .. rest)
      if ns.Refresh then ns.Refresh() end
    else
      K.Print("/resets daily <text>  or  /resets weekly <text>")
    end
  elseif cmd == "when" then
    Summary()
  elseif cmd == "minimap" then
    db.opt.minimap.hide = not db.opt.minimap.hide
    if ns.UpdateMinimap then ns.UpdateMinimap() end
  else
    K.Print("/resets  open the window")
    K.Print("/resets when  time to the daily and weekly reset")
    K.Print("/resets in <minutes> <text>  a quick reminder")
    K.Print("/resets daily <text>  /resets weekly <text>  add to the checklist")
    K.Print("/resets minimap  minimap button on/off")
  end
end

function AureliaResets_OnAddonCompartmentClick()
  if ns.Toggle then ns.Toggle() end
end
