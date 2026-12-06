# Reset Timers & Reminders: Aurelia

When is the reset, what did I already do today, and on which alt? One small window with a live
countdown, a checklist per character, reminders, lockouts of all alts and holidays. Part of the
Aurelia family: plain, fast, no libraries.

## What it does

- **Countdown** to the daily and weekly reset (also in the minimap button tooltip).
- **Checklist**: daily or weekly items that untick themselves at the reset, tracked per
  character ("2 of 5 characters").
- **Reminders**: in N minutes, every day at 18:30, every Thursday at 20:00, at the daily or
  weekly reset, or at every login, for all characters or one. Raid-warning text plus a sound.
- **Lockouts**: saved raids and dungeons of every character, with progress and time to reset.
- **Holidays**: what starts in the next two weeks, from the in-game calendar.

## Commands

- `/resets` open the window (also the minimap button and the Retail addon compartment)
- `/resets when` time to the daily and weekly reset
- `/resets in 25 Take the bread out` quick reminder
- `/resets daily <text>`, `/resets weekly <text>` add to the checklist
- `/resets minimap` minimap button on/off

The weekly reset comes from the game on Retail and from your region elsewhere (Americas
Tuesday, Europe Wednesday, Asia Thursday). You can pick the day by hand in the window.

MIT licensed. Source: https://github.com/pvwvuow/aurelia-resets
