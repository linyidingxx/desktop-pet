# 用 AI 视频给甘雨做动画（素材生成链）

参考 dsh-pet 的思路：**AI 生成绿幕视频 → 一键转成透明序列帧 → 宠物直接播放**。
AI 视频这一步需要外部工具（可灵、即梦、Runway、Pika、Sora 等任选），
本仓库提供后半段：`Tools/make_sprites.swift`。

## 一、给 AI 视频工具的要求

- **参考图**：把 `static.png` 作为首帧或角色参考图，保证长相、服装、配色一致
- **画幅**：与基础立绘同比例（当前甘雨立绘约 370:512 ≈ 0.72，可用 720×996 / 1080×1494）
- **机位**：固定、正对角色、全身入画，角色大小和位置与参考图一致
- **背景**：纯绿色 `#00FF00`，不要阴影、地面、道具、文字
- **时长**：3～5 秒，首尾姿态一致，方便无缝循环
- **帧率**：24 或 30 fps，避免过强运动模糊

## 二、可直接改用的提示词

### 待机（替换默认静态呼吸）

> 以参考图中的蓝发少女（《原神》甘雨，全身站立）为主体，严格保持五官、发型、服装、配色与参考图一致。纯绿色背景（#00FF00），无阴影、无地面、无文字。固定机位，全身入画。3 秒无缝循环：轻微呼吸起伏，发丝和衣摆自然轻摆，表情安静。摄像机静止，角色不位移。

### 走两步

> 同上角色与画幅。原地轻快走两步的循环动作：双臂自然摆动、身体轻微上下起伏、裙摆跟随摆动，脚步幅度小；首尾姿态一致，可无缝循环。绿幕背景，固定机位，全身入画。

### 伸个懒腰

> 同上角色与画幅。一个慵懒地伸懒腰的动作：双臂缓缓上举伸展，身体微微拉长，然后放松回位；首尾姿态一致，可循环。绿幕背景，固定机位，全身入画。

### 开心 / 打招呼（以后扩展用）

> 同上角色与画幅。抬手挥手打招呼，面带微笑，动作轻快，2 秒循环，首尾一致。绿幕背景，固定机位，全身入画。

## 三、转成宠物素材

```bash
# 走两步（输出 walk_001.png… + walk_durations.json）
swift Tools/make_sprites.swift ~/Downloads/ganyu-walk.mp4 \
  ~/Library/Application\ Support/DesktopPet/Assets/ganyu walk --fps 12

# 伸懒腰
swift Tools/make_sprites.swift ~/Downloads/ganyu-stretch.mp4 \
  ~/Library/Application\ Support/DesktopPet/Assets/ganyu stretch --fps 12

# 待机（会优先于 static.png 使用）
swift Tools/make_sprites.swift ~/Downloads/ganyu-idle.mp4 \
  ~/Library/Application\ Support/DesktopPet/Assets/ganyu idle --fps 12
```

参数：

| 参数 | 说明 |
|---|---|
| 名称位置参数 | `walk` / `stretch` / `idle`，决定输出文件名前缀 |
| `--fps` | 从视频抽帧的帧率，默认 12；想更顺滑可用 16/20 |
| `--max` | 输出最长边，默认 512（应用也会自动降采样） |
| `--key` | 绿幕颜色，默认 `00FF00`；视频本身带 alpha（如 ProRes 4444）时写 `--key none` |
| `--tolerance` | 抠色容差，默认 0.12；背景没抠干净就调大，角色被抠出洞就调小 |

> 目前支持 `.mp4` / `.mov` / `.m4v` / `.gif`。`.webm`（dsh-pet 用的 VP9-alpha 格式）
> macOS 原生解码不支持，先用工具转成 mp4 再处理。

### 素材本来就有背景（不是绿幕）

没有绿幕、只有现成 GIF / 视频时，可以让系统自动识别主体去背景：

```bash
swift Tools/make_sprites.swift ~/Downloads/walk.gif \
  ~/Library/Application\ Support/DesktopPet/Assets/ganyu walk --bg vision --clean-warm
```

| 参数 | 说明 |
|---|---|
| `--bg vision` | 用 Vision 自动抠出人物主体（适合任意背景） |
| `--clean-warm` | 额外清理画面边缘/上方的暖色小物件（灯笼、灯光等），建议配合 `--bg vision` |

> 自动抠图对纯色或简单背景效果最好；夜景、灯笼、发光道具这类背景可能留下细小残点，
> 原理是启发式清理，做不到 100% 干净。追求完美效果还是建议用绿幕生成。
> GIF 会沿用文件自带的逐帧时长，不用写 `--fps`。

## 四、应用如何播放

- 右键甘雨 →「走两步」：有 `walk.*` 素材就播放序列帧，没有则用程序化走路动画兜底
- 右键甘雨 →「伸个懒腰」：同上，有 `stretch.*` 就播素材
- `idle.gif` / `idle_*.png` 会替换默认静态立绘（呼吸浮动仍会叠加）
- 每帧时长读取自 `*_durations.json`，所以动作速度与导出 fps 一致

## 五、版权

《原神》角色形象仅限个人本地使用，不要随应用对外分发。AI 生成素材也请遵守相应工具的使用条款。
