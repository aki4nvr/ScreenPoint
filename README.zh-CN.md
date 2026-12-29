<img src="assets/ScreenPoint.png" width="96" height="96" alt="">

# ScreenPoint

[English](README.md) · [Codex Skill](SKILL.md) · [MIT 许可证](LICENSE)

让助手直接在你的 Mac 窗口上圈出按钮、画箭头、写说明。你可以隔着标注点击，拖动窗口时标注会跟着走。

![示例窗口中，黄色箭头指向开关，绿色圆圈标出它控制的小灯。](examples/switch.png)

## 安装和体验

需要 macOS 和 Xcode 或命令行工具。还没安装编译工具的话，在终端运行 `xcode-select --install`，装好后继续。

```sh
git clone https://github.com/aki4nvr/ScreenPoint.git
cd ScreenPoint
./build.sh
export PATH="$HOME/.local/bin:$PATH"
./demo.sh
```

点一下黄框里的开关，看看绿色小灯的变化。再拖动标题栏，看看标注怎么跟着走。演示会替换现有标注，体验完关掉窗口即可。示例自带界面，无需安装 KiCad。

脚本会在本机编译 Swift 源码、做本地签名，把应用安装到 `~/Applications/ScreenPoint.app`，并创建 `~/.local/bin/screenpoint` 快捷命令。上面的 PATH 设置只在当前终端会话有效。应用由命令按需启动。已在 Apple 芯片的 Mac 上用 macOS 27.2 和 Swift 6.4.2 测试。

## 让 Codex 指给你看

在仓库目录运行以下命令安装 [Skill](SKILL.md)。已有同名文件会保留。

```sh
mkdir -p ~/.codex/skills/screenpoint
cp -n SKILL.md ~/.codex/skills/screenpoint/
```

新建一个会话，打开 KiCad，然后试着说 **“用 ScreenPoint 指给我看，哪个按钮是新建项目？顺便讲一下原理图编辑器是干啥的。”**

助手需要通过另一个有相应权限的工具观察窗口。ScreenPoint 只负责在指定位置画标记。点击菜单栏里箭头指向圆心的图标，随时可以清除标注并退出。

## 在终端里调用

```sh
screenpoint windows 'KiCad'
# 仅适用于示例对应的 KiCad 项目管理器布局
screenpoint show 'KiCad' 1882 1292 60 < kicad.json
screenpoint status
screenpoint clear
```

`windows` 列出窗口的编号、尺寸和位置。同一个应用有多个窗口时，可以把名字换成带引号的窗口编号，例如 `'#1234'`。尺寸和坐标都以**包含标题栏的整张窗口截图**为准，从左上角开始量。比如窗口是 941 × 646 点，截图是 1882 × 1292 像素，就传入 1882 和 1292，并按截图像素写坐标。

截图有留白、共享提示或同时包含父窗口与对话框时，在命令末尾加 `--window-rect 左 上 宽 高`，指定目标窗口在整张图里的矩形。保留标题栏，排除窗口外的阴影和空白。对话框请选它自己的窗口编号。即使截图尺寸恰好是窗口的两倍，也要检查四条边。

例如，1422 × 1400 的截图里，窗口左上角在 (0, 46)，宽 1375、高 1354。标记仍用整张截图中的坐标，程序自动扣除偏移并缩放。`preview` 同样支持该参数。若目标中心被其他窗口盖住，该标记和说明会隐藏，所有目标被挡住时状态为 `target-covered`。

```sh
screenpoint show '#1234' 1422 1400 60 --window-rect 0 46 1375 1354 <<'JSON'
[{"kind":"oval","rect":[1072,201,116,72],"label":"Import"}]
JSON
```

参考 [开关示例](examples/switch.json) 和 [KiCad 中文示例](kicad.json)。每次提交 1 到 40 个标记，整组替换。

- `box` 画框，`oval` 画圈。`rect` 依次填左边距、上边距、宽和高。加上 `label` 会自动安排说明和箭头，也可以用 `at` 指定说明位置。
- `text` 用 `at` 指定左上角坐标，`label` 填文字，用换行分隔标题和说明。
- `arrow` 的 `points` 填起点和箭头尖端坐标。`line` 和 `pen` 可连续填写多组坐标。
- `color` 可选 `gold`、`mint`、`blue`、`pink`、`red`、`white`。

## 自动跟进下一步

向助手说“带我一步步操作，点开菜单后接着圈下一步”。助手在当前会话中等待你的操作。ScreenPoint 检测到同一进程前方出现菜单、对话框或新窗口，或者目标消失、尺寸变化、前方窗口移开时，会在连续两次采样一致后隐藏旧标记。助手再观察当前界面，核实进度，标出下一项。一次变化可能只是取消了菜单，不能据此认定某一步已完成。

以下示例沿用上面 Import 的坐标，请替换为实际窗口编号和测量值。

```sh
step=$(screenpoint show '#1234' 1422 1400 60 --window-rect 0 46 1375 1354 --follow <<'JSON'
[{"kind":"oval","rect":[1072,201,116,72],"label":"第 1 步 · 点 Import"}]
JSON
)
id=$(printf '%s' "$step" | plutil -extract id raw -o - -)
screenpoint wait "$id" 10
```

- `changed` 表示需要重新观察。`change` 包含原因，以及可用的窗口编号、层级和屏幕矩形（单位为点）。菜单请用 `windows` 复核，并用菜单自己的 `'#编号'` 标注。新一轮 `show` 加 `--after "$id" --follow`，保存返回的新编号。
- `timeout` 只结束这次等待。应用内部绘制的菜单、网页切换和其他进程的弹窗可能没有对应的窗口事件。助手可在等待超时后用已获授权的界面工具复查。单独运行命令不会唤醒助手。
- `stopped` 表示步骤已被替换或结束，停止跟进。`clear "$id"` 只清理对应步骤。只保留当前步骤和本次变化，替换或正常退出后不保留操作历史。

运行 `./test.sh` 后，可在没有其他标注时运行 `./tests/live-follow.sh`，用另一个进程的浮窗验证遮挡与恢复，再用原生菜单验证跟进流程。

## 隐私与限制

标注程序读取窗口几何信息、所属进程和前后顺序，不截屏、不监听输入、不联网。标注文字和状态暂存在 `~/Library/Caches/local.screenpoint.guide`，正常退出时清理。请避免在标注里写敏感信息。

每个用户同时显示一组标注，默认显示 240 秒，可设为 1 到 1800 秒。窗口被完全挡住或隐藏时会暂停，另有总时限。标注会避开检测到的前方窗口、浮窗和菜单，包括其他应用的窗口。自定义窗口层级和全屏桌面的效果可能不同。调整大小后会隐藏标记。滚动、切换页面或改变布局后，需要重新观察并标注。

## 测试与卸载

在已登录桌面的 Mac 上运行 `./test.sh` 即可编译并测试，无需安装应用。运行 `./demo.sh /tmp/switch.png` 可生成示例图，输出文件需事先不存在。可选的 `./tests/live-kicad.sh` 需要安装命令行工具，并打开 941 × 646 点的 KiCad 项目管理器，会替换当前标注。

卸载时先运行 `screenpoint clear`，再移除上面列出的应用和快捷命令。如果安装了 Skill，一并移除 `~/.codex/skills/screenpoint/SKILL.md`。
