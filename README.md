# DesktopPet

[![build](https://github.com/linyidingxx/desktop-pet/actions/workflows/build.yml/badge.svg)](https://github.com/linyidingxx/desktop-pet/actions/workflows/build.yml)
[![release](https://img.shields.io/github/v/release/linyidingxx/desktop-pet)](https://github.com/linyidingxx/desktop-pet/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-lightgrey)

[English](README.en.md) | 中文

macOS 桌面宠物（形象可自定义）。

![演示：右键唤出动作菜单、播放动作、弹出喝水提醒](docs/demo.gif)

> 演示使用《原神》角色「甘雨」的立绘，版权归 © HoYoverse 所有，仅用于展示本项目的非商业效果；源码仓库不含游戏素材文件，换成自己的立绘见「放置你的宠物素材」。

核心功能：

- 宠物悬浮在桌面（无 Dock 图标、跨 Spaces、盖在全屏应用上方）
- **健康提醒**：定时弹甘雨主题气泡提醒喝水 / 起身活动，支持「稍后提醒」
  - 提醒时间持久化：重启或睡眠唤醒后会接着上次的进度，不会重新计时
  - 喝水打卡：气泡里点「我喝啦」或菜单栏「喝一杯水」，记录今日杯数 / 每日目标 / 本周统计
  - 提醒时会轻轻跳一下、播放提示音，气泡至少停留 12 秒
  - **按时段和天气变化文案**：清晨 / 上午 / 中午 / 下午 / 傍晚 / 夜里，以及晴 / 雨 / 雪 / 雾 / 炎热 / 寒冷，都会换成契合甘雨语气的提醒
- **点击互动**：单击宠物说一句随机台词；不定期也会主动说台词
- **右键动作菜单**：右键宠物，在她右侧弹出一条冰蓝竖排菜单，按钮只显示图标（悬停可看名称：跳一跳 / 走两步 / 伸懒腰 / 哭一下）；右边放不下时自动换到左侧
  - 点选项即播放；点空白处、再次右键、切到别的应用或超过 20 秒都会自动收起
  - 哭一下：有哭泣序列帧时整段播放并停在最后一帧持续哭泣，8 秒后自动恢复；没有素材时用泪光兜底
  - 跳一跳：有跳跃序列帧时整段播放，同时窗口做一次「微蹲 → 跃起 → 浮空 → 下落」的弧线；没有素材时用轻功跳跃兜底
  - 走两步 / 伸个懒腰：可用 AI 生成的序列帧素材替换（见下文），没有素材时用程序化动画兜底
- **情绪系统**：长时间（默认 30 分钟）不理她，会变成哭泣表情；再次互动后恢复
- 台词气泡采用甘雨主题：霜白 → 冰蓝渐变卡片、冰蓝外框 + 金色内线、祥云暗纹、柔和投影、右上角小冰晶
- 立绘背后自带一圈冰蓝色背光（顺着人物轮廓的柔光）
- 静态立绘自动带「呼吸浮动」动画
- 拖动宠物到任意位置，重启后位置保留；正在显示的气泡会跟着宠物一起移动
- 菜单栏：今日喝水进度、下次喝水提醒时间、当前天气，可快捷打卡 / 触发提醒 / 刷新天气；显示隐藏、暂停提醒、设置、退出

## 快速开始

不想自己编译：到 [Releases](https://github.com/linyidingxx/desktop-pet/releases/latest) 下载 `DesktopPet-macOS.zip`，
解压后首次打开需右键 → 打开（未公证的 ad-hoc 签名应用）。

```bash
swift run DesktopPet           # 开发模式运行
./build.sh                     # 打包成 dist/DesktopPet.app
open -n dist/DesktopPet.app    # 运行打包版
```

## 放置你的宠物素材

把图片放进这个目录（运行期热插拔，无需重新编译）：

```
~/Library/Application Support/DesktopPet/Assets/ganyu/
```

支持三种形式：

| 形式 | 文件名约定 |
|---|---|
| GIF 动画（推荐） | `idle.gif` 或任意 `*.gif` |
| PNG 序列帧 | `idle_001.png`、`idle_002.png`…（按数字自然排序） |
| 单张静态图 | `static.png` 或 `idle.png` |

**可选的表情素材**（有则优先切换整张图；没有时用程序效果兜底）：

| 表情 / 动作 | 文件名 | 无素材时的兜底效果 |
|---|---|---|
| 哭泣 | `cry.png` / `cry.gif` / `cry_*.png` | 泪光在眼睛里闪烁：眼部湿润高光 + 脉动泪花 |
| 开心 | `happy.png` / `happy.gif` / `happy_*.png` | 弹跳 + 金色星星特效 |
| 跳一跳 | `jump.gif` 或 `jump_*.png` | 程序化轻功跳跃（窗口上抛 + 缓动） |
| 走两步 | `walk.gif` 或 `walk_*.png` | 程序化原地踏步（上下起伏 + 轻微摆动） |
| 伸懒腰 | `stretch.gif` 或 `stretch_*.png` | 程序化拉伸 + 轻微侧倾 |

cry / happy / jump 等有序列帧时会整段按帧时长播放；哭完停在最后一帧，
等 8 秒自动恢复（或用户再次互动）后回到待机。

序列帧可以配一个 `<名称>_durations.json`（每帧秒数数组），
`Tools/make_sprites.swift` 会自动生成；不配则按 0.12 秒/帧播放。

序列帧画质不理想（内部半透明透底、边缘白/紫描边、背景残留、画布宽度不一致）时，
可以用 `Tools/polish_sprites.swift` 统一画布并清理，输出到临时目录检查后再覆盖原素材：

```bash
swift Tools/polish_sprites.swift ~/Library/Application\ Support/DesktopPet/Assets/ganyu /tmp/ganyu-polished
```

表情/动作图建议与基础图同尺寸、同构图、透明背景，这样切换时不跳位。
点击 / 情绪台词取自《原神》甘雨官方角色语音；提醒文案是按她的人设撰写的。

## 用 AI 视频做专属动画（生成链）

参考 dsh-pet 的「AI 视频 → 透明动画」思路，本仓库提供了后半段工具：

1. 用可灵 / 即梦 / Runway / Pika 等生成**绿幕视频**（规范与提示词见
   [`Tools/AI_ANIMATION_PROMPTS.md`](Tools/AI_ANIMATION_PROMPTS.md)）
2. 用 `Tools/make_sprites.swift` 转换成透明 PNG 序列帧：

```bash
swift Tools/make_sprites.swift ~/Downloads/ganyu-walk.mp4 \
  ~/Library/Application\ Support/DesktopPet/Assets/ganyu walk --fps 12

# 素材不是绿幕、已经有背景时，用系统主体识别去背景：
swift Tools/make_sprites.swift ~/Downloads/walk.gif \
  ~/Library/Application\ Support/DesktopPet/Assets/ganyu walk --bg vision --clean-warm
```

3. 重启应用，右键宠物打开动作菜单、点「走两步」就会播放你的 AI 动画。
   `idle.*` 素材会直接替换默认待机图。

> 自动哭脸的取色/眼部坐标是按当前甘雨立绘校准的（`CryFaceFactory.swift` 顶部常量）。
> 更换基础立绘后，如眼睛覆盖位置不准，调整这两个常量即可。

## 版权与免责声明

- 本项目是非商业的同人作品，与 HoYoverse / miHoYo 无任何关联。
- 顶部演示 GIF 中出现的《原神》角色「甘雨」立绘版权归 © HoYoverse 所有，仅用于展示软件的实际效果，不作商业用途。
- 源码仓库不包含游戏素材文件；运行所需的立绘请自行准备并放在本机素材目录（见「放置你的宠物素材」）。
- 自备素材也请仅限个人本地使用，不要随应用对外分发。
- MIT 许可证只覆盖项目源代码，不覆盖演示中的角色形象。
- 如版权方认为存在不妥使用，请通过 issue 联系，会立即移除相关图片。

## 时间与天气提醒

- 提醒文案会读取本地时间，分成清晨 / 上午 / 中午 / 下午 / 傍晚 / 夜里六种语气
- 开启天气后，会按设置里的城市（留空则用 IP 粗略定位）向 `wttr.in` 查询当前天气，
  每 30 分钟、唤醒时自动刷新一次；菜单栏会显示当前天气
- 天气只用于选择提醒文案，不保存历史；查询失败或没网时自动回落到「只看时间」的提醒
- 可在设置 →「提醒个性化」里关闭，或指定城市（例如 `北京`）

> 隐私提示：开启天气会向 `wttr.in` 发送查询（留空城市时还会向 `ipwho.is` 发送 IP 用于粗略定位）。
> 应用不会上传其他数据。

配置保存在 `~/Library/Application Support/DesktopPet/config.json`（权限 0600，已被 gitignore）。

## 开发提示

- 快速测试提醒：`DESKTOP_PET_FAST_REMINDERS=1 swift run DesktopPet`（喝水 8 秒 / 久坐 20 秒）
- 打日志：`swift run DesktopPet 2>&1 | tee /tmp/dp.log`，或 `log show --last 2m --info --predicate 'subsystem == "com.bayashi.desktop-pet"'`
- 测试钩子（环境变量）：`DESKTOP_PET_OPEN_SETTINGS=1` 自动开设置；`DESKTOP_PET_TEST_SPEECH=1` 自动弹一句台词；
  `DESKTOP_PET_TEST_RING=1` 自动打开动作菜单；
  `DESKTOP_PET_TEST_ACTION=cry|jump|walk|stretch` 触发对应动作；
  `DESKTOP_PET_ASSETS_DIR=<目录>` 临时指定素材目录（演示/测试用，不会读到本机自备素材）；
  `DESKTOP_PET_TEST_DEMO=1` 自动播放演示序列（菜单 → 走两步 → 伸懒腰 → 跳一跳 → 喝水提醒）；
  `DESKTOP_PET_TEST_DEMO=2` 为宣传视频序列（先喝水提醒，再播放动作），配合上面的素材目录可录制演示素材
- 退出：`pkill -f DesktopPet`
- 打包：`./build.sh` → `dist/DesktopPet.app`（已 ad-hoc 签名，可直接双击）
