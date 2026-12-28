# ScreenPoint

ScreenPoint draws click-through arrows, highlights and labels over live macOS windows. Use it from a shell, a script or a coding assistant.

按需运行的 macOS 窗口标注器，供助手讲解当前 Mac 窗口。用法见 SKILL.md。点击菜单栏的准星即可清除并退出。默认 4 分钟后退出，窗口被完全覆盖或隐藏时暂停计时，另有绝对超时。它不向网络发送内容，不读鼠标键盘，不启用开机登录项。

## Installation

需要 macOS 和 Xcode Command Line Tools（可运行 `xcode-select --install`）。在终端执行以下命令。

```sh
git clone https://github.com/aki4nvr/ScreenPoint.git
cd ScreenPoint
./build.sh
export PATH="$HOME/.local/bin:$PATH"
screenpoint --help
```

可选安装 [Codex Skill](SKILL.md)。

```sh
mkdir -p ~/.codex/skills/screenpoint
cp -n SKILL.md ~/.codex/skills/screenpoint/
```

## 构建与验证

运行 ./build.sh 编译本地 Swift 源码、临时签名并安装到 ~/Applications/ScreenPoint.app。命令位于 ~/.local/bin/screenpoint。将 SKILL.md 放进 ~/.codex/skills/screenpoint/ 可供助手发现。无需给标注器授权录屏或辅助功能。独立获取窗口内容的助手工具遵循其自身授权。

./test.sh 使用当前 KiCad 项目管理器 941 × 646 点窗口测试，会替换现有标注。kicad.json 按 1882 × 1292 截图制作。仅绘制标注的离线预览可用 screenpoint preview KiCad 1882 1292 /tmp/overlay.png < kicad.json，输出路径须不存在。

## 实现

Windows.swift 读取窗口列表、所属进程、前后顺序和几何信息。main.swift 以本地缓存中的短时 JSON 替换画面，NSPanel 不抢焦点并透传点击。Ink.swift 绘制线条和说明。缓存目录为 ~/Library/Caches/local.screenpoint.guide，正常退出时移除当次指令和状态。

只跟踪窗口外框。无法感知窗口内部滚动或标签页切换，布局改变需重新标注。遮挡裁剪基于普通窗口的外接矩形，浮动窗口与全屏桌面行为可能不同。一个时刻显示一组标记，多个调用方共用，新指令替换上一组。

参考 [OpenAI Skydive 介绍](https://openai.com/index/meet-skydive/) 和 [OpenSkydive 社区记录](https://github.com/ramitbuilds/OpenSkydive/blob/main/docs/REVERSE_ENGINEERING.md) 的交互行为。独立使用 AppKit 实现。

## License

[MIT](LICENSE)
