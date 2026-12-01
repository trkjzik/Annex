# Changelog

## 0.8.2
(0.8.1 was not released separately; its changes are here.)
- Chat hint when OpenMap places the map itself again (an OpenMap update forgets
  `/openmap bisect windowplace`): the map then opens on the main monitor and Annex says how to fix it.
- Simpler settings: 3D world and HUD on the main monitor, login on one monitor, tooltips on their own
  monitor and the hidden raid manager part are always on now (no switches). Left: background,
  Monitor 2 button, Esc.
- Drag a window from the second monitor onto the main one and it stays there: it opens where you left it,
  on either monitor (settings show `1 - Main *`; the button sends it back to monitor 2).
- Journal: Annex notes which windows opened and closed, what closed them (Esc, an NPC, CloseAllWindows...),
  NPC windows, errors, login and logout. `/annex log` shows the last 20 lines, `/annex log clear` empties it;
  it is saved in `SavedVariables\Annex.lua`.
- One "Professions" row: in WoW Forever the profession button opens the crafting window, so the separate
  "Professions (book)" row did nothing (its monitor choice was ignored). The Open / close key can open it.
- Window sizes step in clean 5 % steps (no 0.6499999 in the saved settings); old unused settings are cleaned up.

## 0.8.0
- More windows from the bottom bar: Professions (book), Guild & Communities, Group Finder, Collections -
  each can go to monitor 1 or 2 with its own size (default: main monitor).
- "Key" column in settings: tick the windows the Open / close key opens.
- Logout goes back to one monitor again (0.7.0's /reload fix took some logouts for a reload);
  `/annex debug` shows how the game was last left.

## 0.7.0
- Esc never closes Annex windows (out of combat): it closes other windows (vendor, trainer, quest log...)
  through their own close buttons, else clears the target, else does nothing - Esc twice quickly opens
  the game menu. Combat, casting, popups, game menu and settings: Esc as usual. Can be turned off.
- Open / close key: one key (Game menu > Options > Keybindings > Annex, or macro `/click AnnexRestoreButton`)
  opens the windows Esc or a vendor closed - or closes them when they are open (map, character, bags, spellbook/talents, quest log),
  back where they were. It presses the game's own micro-menu
  buttons through a secure button - Annex still never opens or closes windows itself.
- Tooltips (and compare tooltips) of windows on the second monitor stay on that monitor,
  moved to the other side of the item rather than over it.
- The collapsed raid manager no longer shows on the other monitor.
- `/reload` no longer drops the game back to one monitor (it was taken for a logout), so
  Annex-Span.bat does not have to be run again after it.
- Esc check skips Blizzard's forbidden frames (the shop) - it stopped the Esc part with an error.
- `/annex restore`, `/annex strays`, `/annex click <window> <button>` for diagnosis.

## 0.6.6
- Annex-Span.bat can be started before the game: it waits for WoW and for entering the world,
  login and character select stay on one monitor.

## 0.6.5
- Chat info: version and Monitor 2 state at login, a hint which tool to run when the window
  is not stretched yet, and a short "second monitor ready" when it is (each once).

## 0.6.4
- Login screen and character select stay on the main monitor: Annex switches the game to
  Windowed (Fullscreen) when you log out and back to a window when you enter the world
  (then run Annex-Span.bat, or let AutoSpan do it). Option in settings, on by default.

## 0.6.3
- Safety net: if one part of Annex breaks (e.g. after a game patch), you get one short
  message, the part is listed in /annex, and the rest keeps working. `/annex debug` shows details.

## 0.6.2
- Tools: AutoSpan - optional hidden helper that starts with Windows and stretches the WoW
  window automatically (Annex-AutoSpan-On.bat / Off.bat).
- In-game status line says when to run Annex-Span.bat and where to find it.
- Window tools ship inside the addon folder (Annex\tools), the game ignores them.

## 0.6.1
- Monitor 2 on/off button in the character window (can be hidden in settings).

## 0.6.0
- Spellbook and talents: separate place and size for each tab of the shared window.
- Own addon icon.
- Project on GitHub, README, CurseForge packaging.

## 0.5.x
- Chat on the second monitor; stone backdrop; Monitor 2 on/off switch.
- Setup helper (monitor sizes from the window, portrait monitors).
- Bags draggable by the title bar; talents row; version shown in settings and addon list.
- Fonts with Czech/Slovak diacritics on buttons.

## 0.4.x
- Removed everything that opens/closes or re-registers Blizzard windows
  (it tainted the player frame under Midnight's secret-value rules).

## 0.3.x
- Monitor choice per window, window size, Edit Mode handles, Questie, bags, minimap.
- Settings entry in Esc > Options > AddOns; OpenMap support.

## 0.1-0.2
- First versions: 3D world and HUD on the main monitor, map/character/professions on the second.
