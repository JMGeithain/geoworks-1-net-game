NET-GAME 1.4 - puzzle game for GeoWorks 1 (Ensemble 1.2 / GeoWorks 1.28)
=========================================================================

Game idea: "Net" from Simon Tatham's Portable Puzzle Collection.
Own implementation in 8086 assembler. German edition: NET.GEO ("Net").

FILE
  NETGAME.GEO   the game (program name "NET-Game", own icon)

INSTALLATION
  1. Quit GeoWorks.
  2. Copy NETGAME.GEO into a folder of the GeoWorks directory,
     e.g. WORLD.
  3. Start GeoWorks and double-click the "NET-Game" icon in GeoManager.

RULES
  - The server (blue box) sits in the middle, the computers (small
    boxes) sit at the cable ends.
  - All tiles are rotated. Turn them so that every tile is connected
    to the server.
  - Connected cables are cyan, the others black.
  - The solution has no loops and no loose ends.

CONTROLS
  Left mouse button      rotate tile anticlockwise
  Right mouse button     rotate tile clockwise
  Arrow keys             show and move the red frame
  Space or D             rotate tile clockwise
  A                      rotate tile anticlockwise
  L                      lock / unlock tile (grey = locked)
  N                      new game

MENUS
  Game    New Game, Show Solution, Unlock All,
          About NET-Game (OK, Esc or Enter close it), Exit (F3)
  Size    5 x 5, 7 x 7, 9 x 9, 11 x 11, 13 x 13
  Help    NET-Game Help (help window with scroll bar)

WINDOW
  The window can be maximized; the board grows with it and
  fills the screen. Restoring brings back the small view.

TIPS
  - Start at the edges and corners, there are few choices there.
    Lock tiles you are sure about with L.
  - Two computers must never be joined directly.

LICENCE
  Apache License 2.0, (c) 2026 Johannes Moeller
