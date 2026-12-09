# 宠物素材目录

把宠物图片放在这里（打包时会复制进 .app；但更方便的是放到：

```
~/Library/Application Support/DesktopPet/Assets/ganyu/
```

运行期热插拔，改完重启应用即可生效，无需重新编译）。

## 支持的文件形式（优先级从高到低）

1. `idle.gif`（或目录中任意 `*.gif`）
2. `idle_001.png`、`idle_002.png` …（PNG 序列帧，按文件名数字自然排序）
3. `static.png` 或 `idle.png`（单张静态图）
4. 目录为空 → 程序生成的占位精灵

## 可选的动作素材

| 动作 | 文件名 |
|---|---|
| 走两步 | `walk.gif` 或 `walk_001.png…` |
| 伸懒腰 | `stretch.gif` 或 `stretch_001.png…` |

有素材时优先播放素材，没有时用程序化动画兜底。
用 AI 生成绿幕视频后，可用 `Tools/make_sprites.swift` 一键转换成序列帧
（规范和提示词见 `Tools/AI_ANIMATION_PROMPTS.md`）。

## 建议

- 透明背景的 PNG / GIF
- 单帧边长 ≤ 512px（过大会自动降采样）
- 序列帧可配 `<名称>_durations.json` 指定每帧时长；不配则 0.12 秒/帧

> 使用第三方角色形象（如《原神》角色）时，请仅限个人本地使用，不要随应用对外分发。
