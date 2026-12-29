<img src="assets/ScreenPoint.png" width="96" height="96" alt="">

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

When the image includes padding, a sharing badge or a sheet over a parent window, append `--window-rect LEFT TOP WIDTH HEIGHT` to `show` or `preview`. Measure the target's outer edges including its title bar and excluding outside shadows. For a sheet use its own window ID. Check all four edges even if the image measures exactly twice the window size.

In this example the window occupies 1375 × 1354 pixels starting at (0, 46) inside a 1422 × 1400 image. Keep every mark in full image coordinates. The CLI subtracts the offset and scales once. Covering a target hides its mark and label. The status becomes `target-covered` when all targets are obscured.

```sh
screenpoint show '#1234' 1422 1400 60 --window-rect 0 46 1375 1354 <<'JSON'
[{"kind":"oval","rect":[1072,201,116,72],"label":"Import"}]
JSON
```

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

Colors include `gold`, `mint`, `blue`, `pink`, `red` and `white`. Each `show` replaces the current set of 1–40 marks. The duration defaults to 240 visible seconds (range 1–1800), with a separate wall-clock timeout. Click the arrow and target icon in the menu bar or run `screenpoint clear` to stop early.

To preview marks on gray, run `screenpoint preview KiCad 1882 1292 /tmp/marks.png < kicad.json` with a matching visible window and a new file path.

## Following a walkthrough

Ask the assistant to continue after each step. During an active turn, it can wait for a menu, dialog, window change or resize, then inspect the current UI before pointing again. ScreenPoint hides the previous marks after two matching observations of a change in the target process. A dismissed menu can also cause a change, so verify the result before advancing.

This example reuses the Import geometry above. Substitute the current ID and measurements.

```sh
step=$(screenpoint show '#1234' 1422 1400 60 --window-rect 0 46 1375 1354 --follow <<'JSON'
[{"kind":"oval","rect":[1072,201,116,72],"label":"Step 1 · Click Import"}]
JSON
)
id=$(printf '%s' "$step" | plutil -extract id raw -o - -)
screenpoint wait "$id" 10
```

- On `changed`, inspect the UI again. The `change` object gives the reason and, when available, the window ID, layer and screen frame in points. Check `windows` and target a popup by its explicit `'#ID'`. Use `--after "$id" --follow` on the next `show` and keep the new ID.
- On `timeout`, the step stays active. In-window menus, page changes and dialogs in another process may require a fresh observation by the assistant's authorized UI tool. The CLI cannot wake an assistant after its turn ends.
- On `stopped`, the step was replaced or ended. Stop following. Use `clear "$id"` to clear only that step. Only the current step and its change are kept until replacement or normal shutdown.

Run `./tests/live-follow.sh` after `./test.sh` with no guide active to test occlusion by a second process and the overlay above a real AppKit popup.

## Privacy and limits

- ScreenPoint reads window geometry, owner names, process IDs and stacking order. It does not capture screen pixels, control other apps, monitor input or send data over the network. Separate assistant tools have their own permissions.
- Labels and status are stored temporarily in `~/Library/Caches/local.screenpoint.guide`. Normal shutdown removes the current files. Avoid sensitive labels.
- One set is shared per user. The overlay clips around detected windows, floating panels and menus in front, including those from other apps. Custom window levels and full-screen Spaces may behave differently. `covered` and `window-hidden` pause display. `resized-recapture` means the window size changed. Re-measure after scrolling, navigating, resizing or changing the layout.

## Development

- `./test.sh` builds without installing and checks input validation, arrow geometry, examples, CLI usage and PNG rendering. Run in a logged-in macOS desktop session. No KiCad window is needed.
- `./demo.sh /tmp/switch.png` renders the example with the same drawing code as the live overlay. Choose a new file path.
- `./tests/live-kicad.sh` is optional. It replaces active marks and needs an installed CLI and a visible 941 × 646 point KiCad project manager.
- To uninstall, clear active marks, then remove the installed app and symlink listed above. If installed, remove the optional skill file too.

ScreenPoint is an independent AppKit implementation inspired by [Skydive](https://openai.com/index/meet-skydive/) and [community notes](https://github.com/ramitbuilds/OpenSkydive/blob/main/docs/REVERSE_ENGINEERING.md).
