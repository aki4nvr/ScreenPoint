# ScreenPoint

[简体中文](README.zh-CN.md) · [Codex skill](SKILL.md) · [MIT](LICENSE)

Point to a button in a live macOS window and explain what it does. The user can click through the annotations, move the window and keep working. Drive ScreenPoint with JSON from a terminal, a script or a coding assistant.

![ScreenPoint draws a gold arrow at a switch and a mint circle around the LED it controls.](examples/switch.png)

## Installation

On a Mac with Xcode or Command Line Tools (`xcode-select --install`), run the following in Terminal.

```sh
git clone https://github.com/aki4nvr/ScreenPoint.git
cd ScreenPoint
./build.sh
export PATH="$HOME/.local/bin:$PATH"
./demo.sh
```

Click the highlighted switch to toggle the LED. Drag the title bar to see the marks follow. Close the demo window when done. The demo uses its own sample interface and replaces any active annotations.

The build script compiles Swift locally, ad-hoc signs the app in `~/Applications/ScreenPoint.app` and links `~/.local/bin/screenpoint`. The PATH change above lasts for the current shell. The app starts on demand via the CLI. No package manager or API key is required. Tested on Apple silicon with macOS 27.2 and Swift 6.4.2.

## Use with Codex

Install the optional [skill](SKILL.md) and start a new session. These commands preserve an existing skill file.

```sh
mkdir -p ~/.codex/skills/screenpoint
cp -n SKILL.md ~/.codex/skills/screenpoint/
```

Try asking **“Use ScreenPoint to show me where to create a project in KiCad.”** The assistant needs a separate tool with access to the window to identify the controls. ScreenPoint only draws the supplied marks.

## Use from a shell

```sh
screenpoint windows 'KiCad'
# For the KiCad project manager layout in this example only
screenpoint show 'KiCad' 1882 1292 60 < kicad.json
screenpoint status
screenpoint clear
```

`windows` lists visible windows in display points. Use the **full window** including its title bar as your coordinate space. Pass the width and height of your reference image, then measure all coordinates in that same image from the top left. A 941 × 646 point window can use a 1882 × 1292 pixel image. When several windows match, replace the app name with a quoted ID from `windows`, e.g. `'#1234'`.

```json
[
  {"kind":"box","rect":[127,171,116,62],"at":[80,58],"color":"gold","label":"Click the switch\\nClicks pass through the overlay."},
  {"kind":"oval","rect":[550,155,94,94],"color":"mint","label":"Watch the LED"}
]
```

| Mark | Fields |
| --- | --- |
| `box`, `oval` | `rect` is [left, top, width, height]. Optional `label` gets a leader arrow. Set `at` to position the label manually. |
| `text` | `label` and `at` [left, top]. A newline separates the heading and explanation. |
| `arrow` | `points` [startX, startY, tipX, tipY]. |
| `line`, `pen` | `points` [x1, y1, x2, y2, …]. |

Colors include `gold`, `mint`, `blue`, `pink`, `red` and `white`. Each `show` replaces the current set of 1–40 marks. The duration defaults to 240 visible seconds (range 1–1800), with a separate wall-clock timeout. Click the scope icon in the menu bar or run `screenpoint clear` to stop early.

To preview marks on gray, run `screenpoint preview KiCad 1882 1292 /tmp/marks.png < kicad.json` with a matching visible window and a new file path.

## Privacy and limits

- ScreenPoint reads window geometry, owner names, process IDs and stacking order. It does not capture screen pixels, control other apps, monitor input or send data over the network. Separate assistant tools have their own permissions.
- Labels and status are stored temporarily in `~/Library/Caches/local.screenpoint.guide`. Normal shutdown removes the current files. Avoid sensitive labels.
- One set is shared per user. The overlay clips around ordinary windows in front. Floating panels and full-screen Spaces may behave differently. `covered` and `window-hidden` pause display. `resized-recapture` means the window size changed. Re-measure after scrolling, navigating, resizing or changing the layout.

## Development

- `./test.sh` builds without installing and checks input validation, arrow geometry, examples, CLI usage and PNG rendering. Run in a logged-in macOS desktop session. No KiCad window is needed.
- `./demo.sh /tmp/switch.png` renders the example with the same drawing code as the live overlay. Choose a new file path.
- `./tests/live-kicad.sh` is optional. It replaces active marks and needs an installed CLI and a visible 941 × 646 point KiCad project manager.
- To uninstall, clear active marks, then remove the installed app and symlink listed above. If installed, remove the optional skill file too.

ScreenPoint is an independent AppKit implementation inspired by [Skydive](https://openai.com/index/meet-skydive/) and [community notes](https://github.com/ramitbuilds/OpenSkydive/blob/main/docs/REVERSE_ENGINEERING.md).
