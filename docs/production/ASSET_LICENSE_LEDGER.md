# 资产来源与授权台账

> 本文件是 `ASSETS_AND_LICENSES.md` 第 3 节要求的**独立授权台账**，记录仓库内所有非占位美术/音频/字体/模型资产的来源、许可状态与修改情况。`ART_ASSET_CATALOG.md` 里的「来源/授权」列引用本文件的台账 ID。
>
> 字段定义见 [`ASSETS_AND_LICENSES.md`](ASSETS_AND_LICENSES.md) 第 3 节。**来源或许可不清的素材不得进入发布内容**——发布前请先核对第 4 节的未决项。

## 1. 台账条目

| 台账 ID | 资产路径 / 标识 | 类型 | 来源 / 作者 | 许可证 / 授权 | 用途 / 限制 | 修改情况 | 生成信息 |
|---|---|---|---|---|---|---|---|
| `AL-001` | `assets/sprites/characters/player/player_bare_fists.png` | 图片（AI 生成精灵表源图，1600×2656，6 列 × 10 行） | MCode Matrix 图片生成服务，AI 图像模型生成；仓库内无作者署名 | **已确认**（负责人 2026-12-11）：生成服务条款允许商业发行与再分发 | 玩家「双拳」外观原型素材 | 模型原始输出，未做像素修改；下游抠图/切分/降采样产物见 `AL-004`；按 Git LFS 入库 | 服务：Matrix 图片生成（`connector__matrix__generate_image`，text-to-image 接口 `image-generation-h3-generations`）；模型由运行时指定，工具参数未暴露具体模型名；生成日期 2026-12-11；node_id `472772822643650`；提示词见 [`sprite_source_requests/player_bare_fists_and_grunt.json`](sprite_source_requests/player_bare_fists_and_grunt.json) |
| `AL-002` | `assets/sprites/characters/player/player_iron_sword.png` | 图片（AI 生成精灵表源图，1600×2656，6 列 × 10 行） | 同 `AL-001` | **已确认**（负责人 2026-12-11） | 玩家「持铁剑」外观原型素材 | 模型原始输出，未做像素修改；按 Git LFS 入库 | 同 `AL-001`；生成日期 2026-12-11；node_id `472778682609736`；提示词见 [`sprite_source_requests/player_iron_sword.json`](sprite_source_requests/player_iron_sword.json) |
| `AL-003` | `assets/sprites/characters/enemies/grunt/grunt.png` | 图片（AI 生成精灵表源图，2048×2048，6 列 × 6 行） | 同 `AL-001` | **已确认**（负责人 2026-12-11） | 杂兵敌人外观原型素材 | 模型原始输出，未做像素修改；按 Git LFS 入库 | 同 `AL-001`；生成日期 2026-12-11；node_id `472772795986509`；提示词见 [`sprite_source_requests/player_bare_fists_and_grunt.json`](sprite_source_requests/player_bare_fists_and_grunt.json) |
| `AL-004` | `assets/sprites/characters/**/*_atlas.png`、`*_frames.tres`、`*_set.tres` | 图片（图集）+ Godot 资源（`SpriteFrames` / `CharacterAnimationSet`） | 项目内生成：工具 `tools/build_sprite_sheets.gd` | 继承源图 `AL-001`～`AL-003` 的授权，不另设独立许可 | 游戏运行期绘制角色 | 由源图抠除洋红背景与白色分隔线、按 uniform 网格切分、逐行地面线对齐、预乘 alpha 面积平均降采样；图集为**生成物**，不手工编辑 | Godot 4.7.2 无头模式 `--script res://tools/build_sprite_sheets.gd`；像素规则见 `tools/build_sprite_sheets.gd` 顶部常量 |
| `AL-005` | `assets/ui/theme/game_theme.tres` | Godot 资源（`Theme`） | 项目内生成：工具 `tools/build_ui_theme.gd` | 项目自有 | 全项目界面主题 | 由 `scripts/ui/ui_palette.gd` 色板生成，**生成物**，不手工编辑 | Godot 4.7.2 无头模式 `--script res://tools/build_ui_theme.gd` |

### 已弃用（不入库，仅留记录）

| 资产 | 说明 |
|---|---|
| `assets/sprites/characters/player/player_bare_fists_cutout.png` | AI 抠图结果。抠图在洋红底上留下 2–3 px 洋红光晕，会把角色边缘染粉，**已弃用并删除**。改用 `tools/build_sprite_sheets.gd` 按颜色规则自算二值蒙版。 |
| `assets/sprites/characters/enemies/grunt/grunt_cutout.png` | 同上。 |

## 2. 生成记录与复现

三张源精灵表的**完整提示词原文**保存在 [`sprite_source_requests/`](sprite_source_requests/) 下，与源 PNG 一一对应：

| 源文件 | 提示词文件 | 网格 | 生成参数 |
|---|---|---|---|
| `player_bare_fists.png` | [`player_bare_fists_and_grunt.json`](sprite_source_requests/player_bare_fists_and_grunt.json) | 6 列 × 10 行 | `aspect_ratio 3:5`、`area 2K`、`output_format png` |
| `grunt.png` | [`player_bare_fists_and_grunt.json`](sprite_source_requests/player_bare_fists_and_grunt.json) | 6 列 × 6 行 | `aspect_ratio 1:1`、`area 2K`、`output_format png` |
| `player_iron_sword.png` | [`player_iron_sword.json`](sprite_source_requests/player_iron_sword.json) | 6 列 × 10 行 | `aspect_ratio 3:5`、`area 2K`、`output_format png` |

复现步骤（与仓库内其它生成工具一致）：

1. 用图片生成服务按上面的提示词重新生成源图，保存到对应路径。
2. 重新导入：`godot --headless --path . --import`。
3. 重新切图：`godot --headless --path . --script res://tools/build_sprite_sheets.gd`。

> 铁剑版最初尝试用「参考图通道」把裸拳版作为角色造型基准，服务读取参考图 URL 失败（`reference_images[0].url could not be read or decoded`），改为**纯提示词**重新描述同一角色。因此铁剑版与裸拳版存在轻微造型漂移，属于已知取舍。

## 3. 已确认与未确认

**负责人已确认（2026-12-11）**

- 生成服务的用户协议允许将输出用于**商业发行与再分发**，负责人已确认该条款并授权这些素材入库与提交。
- 三张源图均由 AI 图像模型一次性生成，**不是**从第三方站点下载或抓取的图集，因此不涉及第三方美术作品的再授权问题。
- 仓库内不含任何外部字体、音乐、音效素材；当前全部美术为程序化几何绘制或上表条目。
- 派生资产（图集、`SpriteFrames`、外观资源）全部由项目内工具生成，工具代码与参数随仓库入库，可完全复现。
- 源图按 **Git LFS** 入库（规则见仓库根目录 `.gitattributes`），运行期图集保持普通 git 对象，克隆即可运行。

**仍需在发布前确认的事项**

1. 是否要求**署名**（"Made with AI" 之类标注）——负责人未就此表态；发布前若目标商店要求标注，按要求补上。
2. 目标发行地区对 **AI 生成内容**的披露要求是否适用于本项目。
3. 音频源格式与全局资源体积阈值仍待确认，见 [`../engineering/REPOSITORY_STRUCTURE.md`](../engineering/REPOSITORY_STRUCTURE.md) 第 4 节。

依据 `ASSETS_AND_LICENSES.md` 第 3 节与 [`../agent/WORKFLOW.md`](../agent/WORKFLOW.md) 第 9 节，素材进入发布构建前仍需按上表逐项核对；若上述条款在本仓库之外发生变化，本台账要同步更新。
