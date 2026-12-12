# 精灵表生成请求记录

本目录保存角色精灵表**源图的原始生成请求**（提示词原文 + 生成参数），与仓库内的源 PNG 一一对应。

| 请求文件 | 对应源图 | 网格 | 生成参数 |
|---|---|---|---|
| [`player_bare_fists_and_grunt.json`](player_bare_fists_and_grunt.json) | `assets/sprites/characters/player/player_bare_fists.png` | 6 列 × 10 行 | `aspect_ratio 3:5`、`area 2K`、`output_format png` |
| [`player_bare_fists_and_grunt.json`](player_bare_fists_and_grunt.json) | `assets/sprites/characters/enemies/grunt/grunt.png` | 6 列 × 6 行 | `aspect_ratio 1:1`、`area 2K`、`output_format png` |
| [`player_iron_sword.json`](player_iron_sword.json) | `assets/sprites/characters/player/player_iron_sword.png` | 6 列 × 10 行 | `aspect_ratio 3:5`、`area 2K`、`output_format png` |

## 用途

- **复现**：源图丢失或需要重做时，按这里的提示词重新生成，不必凭记忆重写。
- **追溯**：源图的来源、授权状态与修改情况登记在 [`../ASSET_LICENSE_LEDGER.md`](../ASSET_LICENSE_LEDGER.md)。

这些 JSON 是**只读记录**，不是运行时配置：游戏不会读取它们，改动它们也不会影响游戏运行。提示词里的排版细节（例如「每行第几格是空帧」）决定了切图结果，请与 [`../../../tools/build_sprite_sheets.gd`](../../../tools/build_sprite_sheets.gd) 的 `SHEETS` 清单一起看。

## 约定

- 源图统一用**纯洋红底（#FF00FF）+ 规则网格 + 细白分隔线**，切图工具按颜色规则抠背景，不依赖生成图上的分隔线位置。
- 每个格子画**同一角色**、**同一尺寸**，脚底落在格子内同一条水平线上；切图工具会逐行重新对齐地面线。
- 空格子保持纯洋红底，工具按 uniform 网格切分后自动跳过。
- 角色配色请避免大面积高饱和洋红与中性钢灰大面积连片，否则会与背景规则/分隔线规则冲突。
