# Changelog

## 1.0.3

- The minimap button and the addon list now show the new Aurelia icon: the A with a big sun inside our own
  gold ring (1.0.2 still carried the old picture).

## 1.0.2

- Fixed: right after login on Classic clients the daily countdown could be wrong (the game answers
  with a date at first). That answer is never used now and the last good one is kept.
- Holidays: the calendar is asked again after loading, so the list no longer stays empty.
- The Aurelia minimap button has its own gold ring and no longer raises an error while you drag it.

## 1.0.1

- One round Aurelia button on the minimap (the A with the sun) for all your Aurelia addons. Hover it to see
  every addon at a glance (with the time to the daily and weekly reset), click to open one, drag to move it.
  Showing, hiding and moving it is shared.
- `/aurelia test` checks every installed Aurelia addon in your own game and gives a report to copy.
- `/aurelia minimap` shows or hides the button. The addon list shows the Aurelia icon.

## 1.0.0

- First release: live countdown to the daily and weekly reset.
- Checklist per character that unticks itself at the reset (daily or weekly), with how many alts did it.
- Reminders: in N minutes, every day at a time, every week, at the daily or weekly reset, every login.
  Missed while offline? You get it at your next login.
- Raid and dungeon lockouts of all your characters, with time to reset.
- Holidays of the next two weeks from the in-game calendar.
