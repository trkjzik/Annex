<p align="center"><img src="docs/icon.png" width="128" alt="Annex icon"></p>

# Annex

**Second monitor workspace for World of Warcraft: Forever** (1.60.1, Interface 16001)

Play on your main monitor and keep the world map, character, bags, chat, Questie
tracker, professions, spellbook and talents open on your second monitor.

*Slovenský a český popis je [nižšie](#slovensky).*

## Features

- **3D world and HUD stay on the main monitor** - action bars, unit frames and Edit Mode
  behave as if you had one screen.
- **Choose a monitor for every window** - `1 - Main` or `2 - Second`, plus its size (40-150 %).
  Map, character, Questie tracker, chat, professions, bags, quest log, spellbook, talents, minimap.
- **Spellbook and talents** get their own place and size, even though they share one window.
- **Drag windows by their title bar**; in Edit Mode every window gets an orange handle.
- **Stone backdrop** on the empty parts of the second monitor (or black).
- **Monitor 2 on/off switch** - in settings or as a button in the character window; off puts the game back on the main monitor, like without the addon.
- **Login and character select on the main monitor** - the split happens when you enter the world.
- **Setup helper** - suggests both monitor sizes from the game window, portrait monitors included.
- **Works with Questie and OpenMap.**
- English, čeština, slovenčina.

## Safe by design

Annex only **moves and scales** windows. It never opens, closes or re-registers Blizzard
windows, never presses keys, never automates anything and never touches protected frames
in combat. WoW Forever uses Midnight's "secret value" rules - code an addon has touched
may not read secrets - so Annex stays out of Blizzard's own code paths.
If the game window is not stretched over both monitors, Annex does nothing.

## Install

1. Download the latest [release](https://github.com/trkjzik/Annex/releases) and unpack the
   `Annex` folder to `World of Warcraft\_forever_\Interface\AddOns\`.
   The window tools are inside it: `AddOns\Annex\tools\` (the game ignores that folder).
   The folder must be called exactly `Annex` - check that you have
   `AddOns\Annex\Annex.toc`, not `AddOns\Annex-0.6.3\...` or `AddOns\Annex\Annex\...`
   (Windows "Extract All" adds a folder named after the zip).
2. Set the game to **Windowed** mode (Esc > Options > Graphics > Display Mode).
3. Stretch the game window over both monitors - pick one:
   - **`Annex\tools\Annex-Span.bat`** (Windows) - a short PowerShell script you can read in Notepad.
     It only moves and resizes the WoW window through the Windows API; it never reads game
     memory, files or the network. `Annex-Span.bat -Restore` gives you a normal window back.
     It also prints the values to enter in Annex.
   - **PowerToys FancyZones** - one zone across both monitors, snap WoW into it.
   - **By hand** - drag and resize the window across both monitors.
   **Automatic (optional):** run `tools\Annex-AutoSpan-On.bat` once - a small hidden script then starts
   with Windows and stretches WoW every time it opens in a normal window (and after
   *Monitor 2: ON*). `Annex-AutoSpan-Off.bat` turns it off.
   **By hand:** run `Annex-Span.bat` before or after starting the game - it waits for WoW and
   for you to enter the world (the screen blinks once - Annex switching the game to a window),
   then stretches it. Run it again after *Monitor 2: ON*.
   Login and character select stay on the main monitor (option in settings).
4. In game: `/annex` (or Esc > Options > AddOns > Annex). The status line turns green when
   the window matches. "Suggest from window" fills in the monitor sizes for you.

## Commands

| Command | |
|---|---|
| `/annex` | settings |
| `/annex unlock` | show monitor outlines and window handles |
| `/annex reset` | default window positions |
| `/annex off` / `/annex on` | monitor 2 off / on |
| `/annex debug` | version, window size and any errors (paste it into a bug report) |
| `/annex help` | help |

## OpenMap

OpenMap places the map itself. To put the map on monitor 2, type
`/openmap bisect windowplace` and `/reload` (after every OpenMap update again).
`/openmap bisect none` undoes it.

## Known limits

- Monitors side by side only (not stacked).
- The window tool is Windows only; the addon itself has no OS limit.
- Blizzard allows 3 UI panels open at once (map, character, professions...). Bags,
  chat and Questie do not count.
- Chat font size: right-click the chat tab > Font Size.

## Feedback

Bug reports and ideas: [GitHub issues](https://github.com/trkjzik/Annex/issues).
Please paste the output of `/annex debug` and the full Lua error (`/console scriptErrors 1`).

## License

MIT - see [LICENSE](LICENSE).

---

## Slovensky

**Annex** - pracovná plocha na druhom monitore pre WoW Forever. Hra beží na hlavnom
monitore, mapa, postava, batohy, chat, Questie, profesie, kniha kúziel a talenty môžu byť
otvorené vedľa.

1. Stiahni [release](https://github.com/trkjzik/Annex/releases) a priečinok `Annex` rozbaľ do
   `World of Warcraft\_forever_\Interface\AddOns\`. Nástroje sú v ňom: `AddOns\Annex\tools\`.
   Priečinok sa musí volať presne `Annex` (`AddOns\Annex\Annex.toc`). Windows pri „Extrahovať všetko“
   pridá priečinok s názvom ZIPu - ten treba premenovať alebo z neho `Annex` vytiahnuť.
2. Hru prepni do režimu **Windowed** a spusti `Annex\tools\Annex-Span.bat` - roztiahne okno cez oba monitory.
   Ručne: pred štartom hry alebo po ňom - počká na hru aj na vstup do sveta (obrazovka raz blikne,
   Annex prepne hru do okna) a až potom okno roztiahne. Znova ho spusti po *Monitor 2: ZAP*. Prihlásenie a výber postavy ostávajú na hlavnom monitore.
   Automaticky: raz spusti `tools/Annex-AutoSpan-On.bat` - malý skript sa potom spúšťa s Windowsom
   a okno roztiahne sám pri každom štarte hry aj po *Monitor 2: ZAP*. Vypneš ho cez
   `Annex-AutoSpan-Off.bat`.
3. V hre `/annex`: pri každom okne zvolíš monitor (1 - Hlavný / 2 - Druhý) a veľkosť.
   Okná ťaháš za hornú lištu, v Edit Mode za oranžový úchyt.
4. `Monitor 2: VYP` vráti hru na hlavný monitor, ako bez addonu.

Annex okná iba presúva a mení ich veľkosť - nič neotvára, nič nestláča, v boji nič nemení.
Jazyk prepneš v nastaveniach (EN / CZ / SK).
