# 角线 · Angleline

《角线》是一款 Godot 制作的 Windows 第一人称游戏。可在靶场离线练习，也可在 D/01「折廊」与同一局域网的另一名玩家进行抢五回合赛。

## 运行

从 [GitHub Releases](https://github.com/dsk66625/angleline/releases/latest) 下载最新版 Windows x64 压缩包，解压后运行 `Angleline.exe`。从 v0.5.1 开始，游戏从公开的 GitHub 发行页检查并下载更新。「游戏更新」在 Esc 设置菜单内。

使用 Godot 4.6.1 打开仓库根目录的 `project.godot`，按 F6 可运行打开的场景，按 F5 可启动完整游戏。Windows 导出使用仓库内的「Windows Desktop」预设和对应版本的 Godot 导出模板。

操作、准星设置与手感校准记录见[试玩说明](./试玩说明.txt)。

双人游玩时，两台电脑运行相同版本。房主在设置的「双人对战」页开房，另一人输入房主页显示的局域网地址和相同端口，加入后自动开赛。默认端口为 UDP 27428。

美术与地图入口、碰撞约定、开发分工和回归命令见[项目交接说明](./AGENTS.md)。

## 许可证

《角线》的原创代码和项目文件采用 [MIT 许可证](./LICENSE)。Godot 引擎和所含第三方组件适用各自的许可证，具体见 Windows 发行包中的 `Godot-LICENSES.txt`。
