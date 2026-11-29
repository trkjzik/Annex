# Changelog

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
