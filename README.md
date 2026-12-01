# Virelune

![Virelune prototype](docs/assets/images/virelune-prototype.png)

**Virelune** is a local two-player cooperative dungeon crawler built in **Godot 4** and
controlled with **custom Arduino-compatible controllers**.

Two heroes, the **Mage** and the **Knight**, descend into **The Sealed Sanctum** to break
its ancient seals, survive the undead, and destroy **Ossuarch Veyl's Soul Phylactery**.
Each player has a different controller layout and a different role in the dungeon.

This is Emily Young's Computer Science senior project at **Hanover College**
(CS 461, 2026-2027).

> **Project status:** Playable prototype in active development. Keyboard and mouse controls
> are fully playable; the Arduino controllers are implemented and being refined.

## Project site and documentation

The `docs/` folder is a Jekyll site deployed to GitHub Pages.

| Resource | Link |
|---|---|
| Project home | [hanover-cs461.github.io/senior-project-2026-2027-Emily-Young](https://hanover-cs461.github.io/senior-project-2026-2027-Emily-Young/) |
| Browser demo (keyboard and mouse only) | [Play Virelune](https://hanover-cs461.github.io/senior-project-2026-2027-Emily-Young/game/) |
| Latest desktop build | [GitHub Releases](https://github.com/Hanover-CS461/senior-project-2026-2027-Emily-Young/releases) |
| Game proposal | [docs/proposal/virelune.md](docs/proposal/virelune.md) |
| Annotated bibliography | [docs/proposal/bibliography.md](docs/proposal/bibliography.md) |
| Arduino-to-Godot tutorial | [docs/tutorial/index.md](docs/tutorial/index.md) |
| Presentation slides | [docs/slides/presentation.md](docs/slides/presentation.md) |

## Features

- Local split-screen co-op for two players on one computer.
- Keyboard and mouse controls, plus support for two custom serial controllers.
- **Mage (Player 1):** fire, ice, and healing spells; spell selection with a rotary
  encoder; spell charge with a slider.
- **Knight (Player 2):** melee attacks, sprinting, dodging, shielding, and physical
  interactions.
- **The Sealed Sanctum** dungeon: a minion den, the Ancient Seal puzzle, the Rogue's
  Gallery, an upgrade altar, and a final boss with a soul phylactery.
- Quest board with unlockable difficulty tiers (Normal, Hard, Nightmare) and saved clears.
- Checkpoints, game-over/revival flow, health HUD, pause menu, and victory screen.

## Repository layout

```text
.
├── arduino/
│   ├── MageController/       Player 1 controller firmware
│   └── KnightController/     Player 2 controller firmware
├── godot/                    Godot 4 project
│   ├── project.godot         Project settings and autoloads
│   ├── title_screen/         Main menu and options
│   ├── playable_character/   Mage and Knight controllers, abilities, and scenes
│   ├── enemies/              Skeleton enemies, boss, and victory screen
│   ├── screens/              The Sealed Sanctum, puzzles, gates, and altar
│   ├── effects/              Status effects and healing zone
│   ├── input/                Shared PlayerInput layer
│   ├── lobby/                Lobby NPC interaction
│   ├── ui/                   HUD, Quest Master UI, and portrait
│   ├── audio/                Audio manager, music, ambience, and SFX
│   ├── tests/                Headless unit and scene tests
│   ├── addons/gdserial/      Serial-port GDExtension used to read the Arduinos
│   └── models/               Dungeon and environment assets
├── docs/                     Jekyll site: proposal, tutorial, slides, web demo
└── .github/workflows/        CI, Pages deployment, and desktop release workflows
```

## Running the game (no hardware required)

1. Install **Godot 4.7 or newer**. The GdSerial addon requires Godot 4.4+.
2. Open `godot/project.godot` in the Godot editor.
3. Press **F5** (or the Play button). The project starts on the title screen.
4. Choose **Play**, open the **Quest Master** board in the lobby, select
   **The Sealed Sanctum**, and choose a difficulty.

The browser demo in `docs/game/` is rebuilt from source and deployed on every push to
`main`. It is keyboard-and-mouse only; serial controllers require the desktop build.

## Building and exporting

Install the Godot **4.7** editor and its matching export templates. The project expects
the 4.7 stable templates because CI builds with `4.7-stable`.

Build the web demo:

```bash
cd godot
godot --headless --export-release "Web" ../docs/game/index.html
```

Build the Windows desktop version:

```bash
cd godot
godot --headless --export-release "Windows Desktop" ../build/windows/Virelune.exe
```

The Windows export includes `gdserial.dll`, which is required for the Arduino
controllers. Zip the contents of `build/windows/` to distribute it.

CI runs the formatting check, headless tests, a scene smoke test, and the Web export
before deploying the site. Tagging a commit with `v*` builds and publishes the Windows
release through `.github/workflows/release.yml`.

## Keyboard controls

### Mage — Player 1

| Action | Key |
|---|---|
| Move | `W` `A` `S` `D` |
| Look | Mouse |
| Jump | `Space` |
| Sprint | `Shift` |
| Interact | `F` |
| Previous / next spell | `Q` / `E` |
| Cast spell | `Left Ctrl` |
| Pause | `Esc` |

### Knight — Player 2

| Action | Key |
|---|---|
| Move | Arrow keys |
| Look | `I` `J` `K` `L` |
| Jump | `Enter` |
| Sprint | `Right Shift` |
| Attack | `Right Ctrl` |
| Interact | `/` |
| Dodge | `\` |
| Shield | `Right Alt` |
| Pause | `Esc` |

Both players can also navigate the title screen and quest board with their movement,
look, and interact inputs.

## Using the Arduino controllers

Each controller is an Arduino-compatible board that reads joysticks and buttons and sends
text messages to Godot over USB serial at **9600 baud**.

### Hardware requirements

- Two Arduino-compatible boards with USB serial support.
- Two analog joysticks per controller.
- Momentary push buttons wired to ground, using the Arduino's internal pull-up resistors.
- A potentiometer (Mage) and a rotary encoder (Mage).
- USB cables and a breadboard or soldered controller build.

### Mage controller — Player 1

| Input | Pin | Action |
|---|---|---|
| Left joystick | `A0` / `A1` | Movement |
| Right joystick | `A2` / `A3` | Camera look |
| Slider | `A4` | Spell charge |
| Encoder `DT` | `D2` | Spell selection |
| Encoder button | `D3` | Interact |
| Encoder `CLK` | `D4` | Spell selection |
| Jump button | `D6` | Jump |
| Sprint button | `D7` | Sprint |

The firmware is `arduino/MageController/MageController.ino`.

### Knight controller — Player 2

| Input | Pin | Action |
|---|---|---|
| Left joystick | `A0` / `A1` | Movement |
| Right joystick | `A2` / `A3` | Camera look |
| Sprint button | `D2` | Sprint |
| Shield button | `D3` | Shield |
| Attack button | `D4` | Attack |
| Jump button | `D5` | Jump |
| Interact button | `D6` | Interact |
| Dodge button | `D7` | Dodge |

The firmware is `arduino/KnightController/KnightController.ino`.

### Setup steps

1. Open the matching `.ino` sketch in the Arduino IDE, select your board and port, and
   upload it. Repeat for the second board.
2. Close the Arduino IDE **Serial Monitor**. Only one program can hold a serial port at a
   time, so the port must be free before Godot starts.
3. Set the port names in the game to match your computer:
   - Mage: `godot/playable_character/Mage/ArduinoMage.gd`
   - Knight: `godot/playable_character/Knight/ArduinoKnight.gd`

   The defaults are `COM5` (Mage) and `COM6` (Knight). On Linux they will look like
   `/dev/ttyACM0` or `/dev/ttyUSB0`; on macOS they look like `/dev/tty.usbmodemXXXX`.
4. Run the project. The output panel prints `Arduino Mage connected!` and
   `Knight Arduino connected!` when the ports open successfully.

Keyboard input still works when a controller is missing, so you can play with one
controller, two controllers, or no hardware at all. On Linux, make sure your user has
permission to access serial devices (usually membership in the `dialout` group).

### Serial protocol

The Mage sends one comma-separated line per update and separate event lines:

```text
leftX,leftY,rightX,rightY,slider
JUMP
INTERACT
SPRINT
SPRINT_RELEASE
ENCODER_LEFT
ENCODER_RIGHT
```

The Knight sends a state line plus event lines:

```text
MOVE:x,y|LOOK:x,y|SPRINT:0|SHIELD:0
JUMP
INTERACT
ATTACK:1
DODGE
```

Godot reads these with `GdSerialManager` in line-buffered mode, so each newline-delimited
message is delivered as a complete line.

## Building the documentation

Requires Ruby and Bundler.

```bash
cd docs
bundle install
bundle exec jekyll serve
```

Jekyll prints the local preview URL. Pushes to `main` automatically run the formatting
and test checks, rebuild the Web export, and deploy the site through
`.github/workflows/deploy.yml`.

## Development notes

- The main scene is `res://title_screen/title_screen.tscn`.
- Key autoloads: `ArduinoMage`, `ArduinoKnight`, `PlayerInput`, `GameManager`, and
  `DungeonProgress`.
- The game uses Godot's **Jolt Physics** and the **Forward+** renderer.
- Run the headless tests with:

  ```bash
  godot --headless --path godot --import
  godot --headless --path godot -s res://tests/run_tests.gd
  ```

  The suite covers core logic, scene startup, player damage/death/revive, enemy
  damage/death, puzzle progression, boss damage, spell effects, and health-bar tracking.

- Check GDScript formatting with:

  ```bash
  python3 -m pip install gdtoolkit==4.5.0
  gdformat --check godot/
  ```

  The `gdformatrc` file excludes vendored addons and sets the project line length.

## Credits

- Design and development: **Emily Young**
- Hanover College Computer Science senior project, 2026-2027
- Built with [Godot Engine](https://godotengine.org/) and Arduino-compatible hardware
- Serial communication uses [GdSerial](https://github.com/SujithChristopher/gdserial)
  by Sujith Christopher (MIT license)
- Placeholder music, ambience, and sound effects were synthesized for the project
- Thanks to Hanover College faculty, classmates, and playtesters
