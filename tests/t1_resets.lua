-- Reset Timers: resets, checklist, reminders, lockouts and holidays.
local ns = W.ns
local db = AureliaResetsDB
W.ok(type(db) == "table", "saved variables exist")
W.eq(ns.SecsDaily(), W.daily, "daily reset from the game")
if W.retail then
  W.eq(ns.SecsWeekly(), W.weekly, "weekly reset from the game")
else
  local s = ns.SecsWeekly()
  W.ok(s >= W.daily and s < W.daily + 7 * 86400, "weekly reset computed from the region")
  W.eq(date("!*t", W.now + s).wday, 4, "Europe resets on Wednesday")
end

-- checklist
local id = ns.AddTask("Dailies in Winterspring", "daily")
W.ok(id, "task added")
W.eq(ns.AddTask("   ", "daily"), nil, "empty tasks are refused")
local task = db.tasks[1]
W.ok(not ns.TaskDone(task), "not done yet")
ns.ToggleTask(task)
W.ok(ns.TaskDone(task), "done after ticking")
-- the server resets: the clock passes the reset, the next one is a day away
W.now = W.now + W.daily + 10
W.daily = 86400 - 10
W.ok(not ns.TaskDone(task), "unticked by itself after the daily reset")
ns.ToggleTask(task)
W.ok(ns.TaskDone(task), "ticked again for the new day")

-- a timer reminder fires once
local warnings = #W.warnings
ns.AddReminder({ kind = "timer", at = time() + 600, text = "Bread is ready" })
ns.CheckReminders(false)
W.eq(#W.warnings, warnings, "not yet")
W.now = W.now + 601
ns.CheckReminders(false)
W.eq(#W.warnings, warnings + 1, "fired")
W.ok(W.warnings[#W.warnings]:find("Bread is ready", 1, true), "with its text")
ns.CheckReminders(false)
W.eq(#W.warnings, warnings + 1, "only once")

-- a daily reminder does not fire for a time that passed before it was made
W.now = W.now - (W.now % 60) + 30
local t = date("*t", W.now)
ns.AddReminder({ kind = "daily", hour = t.hour, min = t.min, text = "Daily call" })
ns.CheckReminders(false)
W.eq(#W.warnings, warnings + 1, "no instant fire for the past")
W.now = W.now + 86400
ns.CheckReminders(false)
W.eq(#W.warnings, warnings + 2, "fires the next day")
ns.CheckReminders(false)
W.eq(#W.warnings, warnings + 2, "and only once that day")

W.eq(select(1, ns.ParseTime("18:30")), 18, "time parsing")
W.eq(select(1, ns.ParseTime("7")), 7, "hour only")
W.eq(ns.ParseTime("25:00"), nil, "bad time refused")

-- lockouts
W.fire("UPDATE_INSTANCE_INFO")
W.eq(#ns.Lockouts(), 2, "two lockouts")

-- slash
W.slash("/resets in 5 Check the auction")
W.eq(db.reminders[#db.reminders].text, "Check the auction", "quick reminder")
W.slash("/resets weekly Raid")
W.eq(db.tasks[#db.tasks].kind, "weekly", "weekly task")
W.slash("/resets")
W.ok(W.findText("Dailies in Winterspring"), "the checklist is shown")
W.ok(#ns.Holidays() >= 1, "holidays from the calendar")
