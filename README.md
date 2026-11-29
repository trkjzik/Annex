<p align="center"><img src="docs/icon.png" width="128" alt="Annex icon"></p>

# Annex

**Second monitor workspace for World of Warcraft: Forever** (1.60.1, Interface 16001)

Play on your main monitor and keep the world map, character, bags, chat, Questie
tracker, professions, spellbook, talents, guild, group finder and collections open on
your second monitor.

*Slovenský popis je [nižšie](#slovensky).*

## Features

- **3D world and HUD stay on the main monitor** - action bars, unit frames and Edit Mode
  behave as if you had one screen.
- **Choose a monitor for every window** - `1 - Main` or `2 - Second`, plus its size (40-150 %).
  Map, character, Questie tracker, chat, professions (crafting window and book), bags, quest log,
  spellbook, talents, minimap, guild & communities, group finder, collections.
- **One key opens and closes your windows** - tick them in the *Key* column of the settings and bind
  *Open / close windows* (Esc > Options > Keybindings > Annex).
- **Esc never closes Annex windows** (out of combat) - it closes the other windows (vendor, trainer,
  quest log...), else clears your target. Esc twice quickly opens the game menu.
- **Tooltips stay on their own monitor** - item and compare tooltips no longer run over the seam.
- **Spellbook and talents** get their own place and size, even though they share one window.
- **Drag windows by their title bar**; in Edit Mode every window gets an orange handle.
- **Stone backdrop** on the empty parts of the second monitor (or black).
- **Monitor 2 on/off switch** - in settings or as a button in the character window; off puts the game back on the main monitor, like without the addon.
- **Login and character select on the main monitor** - the split happens when you enter the world;
  `/reload` keeps the window stretched.
- **Setup helper** - suggests both monitor sizes from the game window, portrait monitors included.
- **Works with Questie and OpenMap.**
- English, čeština, slovenčina.

## Safe by design

Annex only **moves and scales** windows. Its own code never opens, closes or re-registers
Blizzard windows, never automates anything and never touches protected frames in combat.
The Open / close key and Esc only work on **your** key press: a secure button then clicks the
game's own buttons (the bottom bar, a window's close button), so the game opens and closes its
windows itself. WoW Forever uses Midnight's "secret value" rules - code an addon has touched
may not read secrets - so Annex stays out of Blizzard's own code paths.
If the game window is not stretched over both monitors, Annex does nothing.

## Install

1. Download the latest [release](https://github.com/trkjzik/Annex/releases) and unpack the
   `Annex` folder to `World of Warcraft\_forever_\Interface\AddOns\`.
   The window tools are inside it: `AddOns\Annex\tools\` (the game ignores that folder).
   The folder must be called exactly `Annex` - check that you have
   `AddOns\Annex\Annex.toc`, not `AddOns\Annex-0.6.3\...` or `AddOns\Annex\Annex\...`
   (Windows "Extract All" adds a folder named after the zip).
2. Set the game's **Display Mode** to **Windowed** or **Windowed (Fullscreen)** - not
   *Fullscreen* (Esc > Options > Graphics > Display Mode). Annex switches between those two
   by itself: one monitor at login and character select, a normal window in the world.
3. Stretch the game window over both monitors - pick one:
   - **Manual:** run `AddOns\Annex\tools\Annex-Span.bat` - before or after starting the game.
     It waits for WoW and for you to enter the world (the screen blinks once - Annex switching
     the game to a window), then stretches it. When it says `WoW window: ...` you can close it.
     Run it again after a logout or after *Monitor 2: ON*.
   - **Automatic:** run `tools\Annex-AutoSpan-On.bat` once. A small hidden script then starts
     with Windows and does the same every time. `Annex-AutoSpan-Off.bat` turns it off.
   - **Without the tool:** PowerToys FancyZones (one zone across both monitors) or drag and
     resize the window by hand.

   The tool is a short PowerShell script you can read in Notepad. It only moves and resizes
   the WoW window through the Windows API; it never reads game memory, files or the network.
   `Annex-Span.bat -Restore` gives you a normal window back.
4. In game: `/annex` (or Esc > Options > AddOns > Annex). The status line turns green when
   the window matches. "Suggest from window" fills in the monitor sizes for you.

## Commands

| Command | |
|---|---|
| `/annex` | settings |
| `/annex unlock` | show monitor outlines and window handles |
| `/annex reset` | default window positions |
| `/annex off` / `/annex on` | monitor 2 off / on |
| `/annex debug` | version, window size, how the game was last left, and any errors (paste it into a bug report) |
| `/annex restore` | which bar buttons the Open / close key uses, and whether Esc is taken over |
| `/annex strays` | windows that stick out of the main monitor onto the second one |
| `/annex help` | help |

## OpenMap

OpenMap places the map itself. To put the map on monitor 2, type
`/openmap bisect windowplace` and `/reload` (after every OpenMap update again).
`/openmap bisect none` undoes it.

## Known limits

- Monitors side by side only (not stacked).
- The window tool is Windows only; the addon itself has no OS limit.
- Blizzard allows about 3 UI panels open at once (map, character, spellbook, guild...) - on the
  second monitor too. Opening one more closes another; a vendor closes the map. Bags, chat and
  Questie do not count. The Open / close key brings them back.
- Esc with nothing else to close opens the game menu only on a second press; in combat Esc is the
  game's own.
- The shop, the game menu and Legacy stay on the main monitor.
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
2. V hre nastav **Display Mode** na **Windowed** alebo **Windowed (Fullscreen)** - nie *Fullscreen*
   (Esc > Options > Graphics > Display Mode). Medzi týmito dvoma Annex prepína sám: pri prihlásení
   a výbere postavy jeden monitor, vo svete okno cez oba.
3. Roztiahni okno hry cez oba monitory:
   - **Ručne:** spusti `AddOns\Annex\tools\Annex-Span.bat` - pred štartom hry alebo po ňom. Počká na hru
     aj na vstup do sveta (obrazovka raz blikne) a okno roztiahne. Keď vypíše `WoW window: ...`,
     môžeš ho zavrieť. Znova ho spusti po odhlásení alebo po *Monitor 2: ZAP*.
   - **Automaticky:** raz spusti `tools\Annex-AutoSpan-On.bat` - skrytý skript sa spúšťa s Windowsom
     a robí to sám zakaždým. Vypneš ho cez `Annex-AutoSpan-Off.bat`.
4. V hre `/annex`: pri každom okne zvolíš monitor (1 - Hlavný / 2 - Druhý) a veľkosť.
   Okná ťaháš za hornú lištu, v Edit Mode za oranžový úchyt.
   V stĺpci **Kláves** zaškrtni okná, ktoré má otvárať kláves *Otvoriť / zatvoriť okná*
   (Esc > Options > Keybindings > Annex). Ten istý kláves ich aj zatvorí.
   Esc okná Annexu mimo boja nezatvára: zatvorí iné okná (obchodník, tréner...) alebo zruší cieľ.
   Dvakrát rýchlo Esc otvorí herné menu.
5. `Monitor 2: VYP` vráti hru na hlavný monitor, ako bez addonu.

Annex okná iba presúva a mení ich veľkosť, v boji nič nemení. Otváranie a zatváranie klávesom
a Esc robí hra sama: Annex na tvoje stlačenie klikne na jej vlastné tlačidlá.
Jazyk prepneš v nastaveniach (EN / CZ / SK).
