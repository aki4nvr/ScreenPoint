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

助手需要通过另一个有相应权限的工具观察窗口。ScreenPoint 只负责在指定位置画标记。点击菜单栏里的准星，随时可以清除标注并退出。

## 在终端里调用

```sh
screenpoint windows 'KiCad'
# 仅适用于示例对应的 KiCad 项目管理器布局
screenpoint show 'KiCad' 1882 1292 60 < kicad.json
screenpoint status
screenpoint clear
```

`windows` 列出窗口的编号、尺寸和位置。同一个应用有多个窗口时，可以把名字换成带引号的窗口编号，例如 `'#1234'`。尺寸和坐标都以**包含标题栏的整张窗口截图**为准，从左上角开始量。比如窗口是 941 × 646 点，截图是 1882 × 1292 像素，就传入 1882 和 1292，并按截图像素写坐标。

参考 [开关示例](examples/switch.json) 和 [KiCad 中文示例](kicad.json)。每次提交 1 到 40 个标记，整组替换。

- `box` 画框，`oval` 画圈。`rect` 依次填左边距、上边距、宽和高。加上 `label` 会自动安排说明和箭头，也可以用 `at` 指定说明位置。
- `text` 用 `at` 指定左上角坐标，`label` 填文字，用换行分隔标题和说明。
- `arrow` 的 `points` 填起点和箭头尖端坐标。`line` 和 `pen` 可连续填写多组坐标。
- `color` 可选 `gold`、`mint`、`blue`、`pink`、`red`、`white`。

## 隐私与限制

标注程序读取窗口几何信息、所属进程和前后顺序，不截屏、不监听输入、不联网。标注文字和状态暂存在 `~/Library/Caches/local.screenpoint.guide`，正常退出时清理。请避免在标注里写敏感信息。

每个用户同时显示一组标注，默认显示 240 秒，可设为 1 到 1800 秒。窗口被完全挡住或隐藏时会暂停，另有总时限。普通窗口遮挡区域按矩形裁剪，浮窗和全屏桌面的效果可能不同。调整大小后会隐藏标记。滚动、切换页面或改变布局后，需要重新观察并标注。

## 测试与卸载

在已登录桌面的 Mac 上运行 `./test.sh` 即可编译并测试，无需安装应用。运行 `./demo.sh /tmp/switch.png` 可生成示例图，输出文件需事先不存在。可选的 `./tests/live-kicad.sh` 需要安装命令行工具，并打开 941 × 646 点的 KiCad 项目管理器，会替换当前标注。

卸载时先运行 `screenpoint clear`，再移除上面列出的应用和快捷命令。如果安装了 Skill，一并移除 `~/.codex/skills/screenpoint/SKILL.md`。
