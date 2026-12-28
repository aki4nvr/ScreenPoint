---
name: screenpoint
description: 在这台 Mac 上给用户指着界面讲解。用户说“直接在屏幕上画”“指给我看”“圈出来”“带我看这个界面”“像 Skydive 一样”或想知道当前窗口哪里点、按钮有什么用时，按需用 ScreenPoint 在真实窗口上叠加可穿透的箭头、圈和中文说明。Use for live on-screen pointers and guided UI walkthroughs, including KiCad.
---

# ScreenPoint

Use the local annotation renderer on this Mac when an explanation benefits from a live pointer. Handle the targeting and drawing yourself. The user can keep working through the marks.

1. Observe the target using the applicable UI tool, e.g. Computer Use for a native Mac app. Read the current full window screenshot including the title bar. Never guess screen positions. Follow UI tool completion rules before switching tools. Do not use this renderer to operate apps, capture data, or bypass a blocked site.
2. Run `~/.local/bin/screenpoint windows 'KiCad'` using the actual macOS window owner name. Match the window to the screenshot. If multiple match, identify it using size, current focus and context, then use the quoted window ID e.g. `'#3889'`. Do not use an old ID. If the window is hidden or the position is ambiguous, recheck before marking.
3. Pass the **full screenshot width and height in pixels** and positions measured from its top left. The tool converts to display points automatically. For a normalized 0..1000 frame, first convert each axis separately. Use 1–3 short labels in the user's language, avoid covering unrelated content, explain function in plain words. Replace the whole set on each step.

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
- Check returned JSON. `shown` and `passthrough:true` mean the overlay was submitted. Other windows can occlude it. `covered` or `window-hidden` means waiting for visibility. `resized-recapture` requires a new screenshot. If needed, inspect the live overlay window using Computer Use with bundle ID `local.screenpoint.guide`. Transparent pixels can appear white in isolated screenshots.
- `~/.local/bin/screenpoint status` checks the current set. `~/.local/bin/screenpoint clear` removes all marks and exits. Clear when asked, before unrelated actions, and when a guide no longer applies. Leave requested pointers up for the reader. Users can also click the scope icon in the menu bar. Default duration is 240 seconds of visible window time. Scrolling, changing pages and moving inner panels require new measurements.
- Avoid private text in labels. The renderer uses local temporary files and window geometry. It neither reads the target's pixels nor controls it. For installation help, see [ScreenPoint on GitHub](https://github.com/aki4nvr/ScreenPoint#installation).
