---
name: screenpoint
description: 在这台 Mac 上给用户指着界面讲解。用户说“直接在屏幕上画”“指给我看”“圈出来”“带我看这个界面”“像 Skydive 一样”或想知道当前窗口哪里点、按钮有什么用时，按需用 ScreenPoint 在真实窗口上叠加可穿透的箭头、圈和中文说明。Use for live on-screen pointers and guided UI walkthroughs, including KiCad.
---

# ScreenPoint

Use the local annotation renderer on this Mac when an explanation benefits from a live pointer. Handle the targeting and drawing yourself. The user can keep working through the marks.

1. Observe the target using the applicable UI tool, e.g. Computer Use for a native Mac app. Read the current full window screenshot including the title bar. Never guess screen positions. Follow UI tool completion rules before switching tools. Do not use this renderer to operate apps, capture data, or bypass a blocked site.
2. Run `~/.local/bin/screenpoint windows 'KiCad'` using the actual macOS window owner name. Match the window to the screenshot. If multiple match, identify it using size, current focus and context, then use the quoted window ID e.g. `'#3889'`. Do not use an old ID. If the window is hidden or the position is ambiguous, recheck before marking.
3. Inspect **all four edges** of the target in the image. A sharing badge above the title bar, blank strips on the right or bottom, shadows or a sheet over its parent can shrink and shift the window inside the screenshot. Even an exact 2× image size or matching aspect ratio does **not** prove the window fills it. Identify the straight outer edges, including the title bar and excluding decorations outside the window. For a sheet, match its own ID and edges. If you cannot see the full target window, re-observe before marking.
4. Use one pixel grid for everything. Pass the full image width and height. For any inset or composite image append `--window-rect LEFT TOP WIDTH HEIGHT` after the duration or preview path. Measure the target window rectangle and every mark from the **image** top left. ScreenPoint subtracts the origin and scales once. Do not subtract offsets yourself. If the target fills the image, omit the flag. For a normalized 0..1000 grid, first convert each axis separately. Use 1–3 short labels in the user's language and replace the whole set on each step.
5. Verify the projected center against the intended control, especially near corners. A `shown` receipt confirms display only. If the dialog, window or scale has changed, clear and remeasure. Never reuse a window rectangle across captures without checking the edges again.

## Follow a multi-step guide

For a walkthrough, keep the turn active while the user operates the UI. For a single pointer, use ordinary `show`. Check that the CLI help lists `--follow` before using these options.

1. Keep the user's goal, current step number and expected result in conversation context. Mark one action with a concise label such as “第 1 步 · 点导入”. Append `--follow` to `show`, retain its JSON `id`, and tell the user what to do. Immediately run `screenpoint wait "$id" 10` in this turn. Never click for the user during a guided walkthrough.
2. On `changed`, the previous marks are hidden. Re-observe the target with the authorized UI tool without taking focus or dismissing the menu. Verify the expected result. A popup, resize or dismissal can all trigger a change. If the user backed out or opened a different menu, guide them from the actual state. Never advance based on the event alone.
3. Re-check `windows`. For a native popup, verify `change.window` and use the popup's own quoted ID. Its reported frame can include transparent insets. Map the entire reported frame to the image using known screen coordinates and scale, or use a full popup image with those bounds. Never stretch the visible menu rows to fill a larger frame. Use a box without a label if the menu is too small. If the tool cannot see the target, pause and explain the limitation.
4. On `timeout` the step is still active. For inline menus, page transitions or cross-process dialogs use a shorter wait (e.g. 4 seconds) and re-observe the relevant UI on timeout. If unchanged, continue waiting within the step duration. Avoid repeated messages or needless observations. On `stopped`, user cancellation, expiration or an ID mismatch, stop immediately and leave any replacement guide alone.
5. When the next control is verified, measure fresh coordinates and use `show ... --after "$id" --follow` to replace the step. Keep the new ID and repeat until the requested goal is reached. On completion use `clear "$id"`. If the turn must end, explain where the guide paused. The CLI cannot resume the assistant on its own.

## Coordinate examples

For example, an image of 1422 × 1400 with the actual 711 × 700 pt window spanning x=0…1375 and y=46…1400 needs `show '#ID' 1422 1400 240 --window-rect 0 46 1375 1354`. Its image point (1130,237) maps to (584,99) window points. These numbers are specific to that example.

Example only for a matching 1882 × 1292 KiCad 10 project manager layout

```sh
~/.local/bin/screenpoint show 'KiCad' 1882 1292 240 <<'JSON'
[
 {"kind":"box","rect":[592,66,456,116],"at":[1174,70],"color":"gold","label":"原理图编辑器\n画出零件之间的连接。"},
 {"kind":"oval","rect":[5,60,61,70],"color":"blue","label":"新建项目"}
]
JSON
```

- `rect` is [left,top,width,height]. Label placement `at` is optional for box/oval and defines its top-left. A leader arrow is automatic. A second line after a JSON newline gives supporting text.
- Standalone `{"kind":"text","at":[100,80],"label":"这里"}`, `{"kind":"arrow","points":[300,140,200,80]}` (start → tip), `{"kind":"pen","points":[30,40,44,52,80,50]}` or `line` with a flat polyline. Colors are gold, mint, pink, blue, red, white.
- Check returned JSON. `shown` and `passthrough:true` mean the overlay was submitted. Other windows can occlude it. `covered`, `target-covered` or `window-hidden` means waiting for visibility. `resized-recapture` requires a new screenshot. If needed, inspect the live overlay window using Computer Use with bundle ID `local.screenpoint.guide`. Transparent pixels can appear white in isolated screenshots.
- `~/.local/bin/screenpoint status` checks the current set. `~/.local/bin/screenpoint clear` removes all marks and exits. Clear when asked, before unrelated actions, and when a guide no longer applies. Leave requested pointers up for the reader. Users can also click the arrow and target icon in the menu bar. Default duration is 240 seconds of visible window time. Scrolling, changing pages and moving inner panels require new measurements.
- Avoid private text in labels. The renderer uses local temporary files and window geometry. It neither reads the target's pixels nor controls it. For installation help, see [ScreenPoint on GitHub](https://github.com/aki4nvr/ScreenPoint#installation).
