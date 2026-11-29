Annex-tools  (https://github.com/trkjzik/Annex)
===========
The game must be in "Windowed" display mode (Esc > Options > Graphics).

AUTOMATIC (recommended)
  Annex-AutoSpan-On.bat   - run once. From then on a small hidden script starts with
                            Windows and stretches the WoW window over both monitors
                            every time the game opens in a normal window, and again
                            after "Monitor 2: ON" in game. "Monitor 2: OFF" is left alone.
                            Do not move this folder afterwards (or run On again).
  Annex-AutoSpan-Off.bat  - turns that off and stops it.

BY HAND
  Annex-Span.bat          - start it before or after the game. It waits for WoW, leaves
                            login and character select alone, and stretches the window
                            once you are in the world (the screen blinks once there) and
                            also prints the values to enter in /annex.
  Annex-Span.bat -Restore - normal 1280x720 window with border.

Note: it acts on every World of Warcraft window ("Wow*"), also other WoW versions
running in a normal window.

The script only moves and resizes the WoW window through the Windows API. It does
not read game memory, game files or the network. Open Annex-SpanWindow.ps1 in
Notepad to see everything it does.
