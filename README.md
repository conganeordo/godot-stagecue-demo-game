# Godot StageCue Demo Game · 雾港小径

走到 NPC 面前，做一个选择，领一枚徽章，再回去走动。这是一个用 **Godot 4.8** 演示怎么把 StageCue 接进游戏的最小样例，不是另一个播放器，也不需要装编辑器插件。

## 试玩

1. 下载或克隆本仓库。用 Godot 4.8 项目管理器导入根目录的 `project.godot`。
2. 等资源导入结束，按 **F5**。Windows 已把 Godot 放在 PATH（或设置 `GODOT_BIN`）时，也可以双击 `Play-Harbor.cmd`。
3. 用 **WASD / 方向键**走到码头中央的守灯人身边，按 **E** 交谈。点击或按 **Enter** 继续，出现选项后任选一条。送灯得「渡口徽章」，送记录得「潮汛徽章」。**Esc** 在对白或选项时都能退出，不发奖励。两路可重播，但同一存档只领第一枚徽章，重开还在。

## 从哪里读代码

- [码头与交互](game/harbor_game.gd)：玩家移动、NPC 交互距离和游戏 HUD 都属于宿主。
- [剧情接入](game/keeper_conversation.gd) / [剧情原文](stories/keeper.stage)：宿主把文本交给 StageCue，处理完成、取消和启动失败。播放器负责对白与选择，不发奖励。
- [奖励与存档](game/reward_ledger.gd) / [回归测试](tests/smoke.gd)：把第一次完成的结局记成一张领取凭据，避免二刷重复发奖。

仓库内已包含原版 [StageCue v0.1.0](https://github.com/conganeordo/godot-stagecue/releases/tag/v0.1.0) 的 MIT addon，能离线运行，不依赖其他本地项目。[依赖来源与校验](THIRD_PARTY.md) · [MIT 许可](LICENSE)

> 若自行导出游戏，记得在 Godot 导出预设中把 `*.stage` 加入非资源文件。此仓库提供 Godot 工程，不附带可执行文件或玩家存档。
