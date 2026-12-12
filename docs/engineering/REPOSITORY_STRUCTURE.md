# 仓库结构与命名规范

## 1. 目录布局

```text
.
├── project.godot
├── README.md
├── AGENTS.md                         # Agent 必读入口与规范路由
├── CHANGELOG.md
├── LICENSE
├── .gitignore
├── .gitattributes
├── docs/
│   ├── PROJECT_DECISIONS.md          # 待确认项目配置
│   ├── agent/WORKFLOW.md
│   ├── engineering/                 # 工程规范与项目级调试模块设计
│   ├── production/                  # 美术清单、音频、授权与管线
│   ├── gameplay/                    # 内容设计、输入模块与玩法规格
│   └── decisions/                   # ADR 决策记录
├── addons/                           # 第三方插件，保留原结构/许可证
├── assets/
│   ├── audio/{music,sfx,ui}/
│   ├── fonts/
│   ├── materials/
│   ├── sprites/{characters,enemies,weapons,items,environment,ui}/
│   │   └── characters/{player,enemies/}   # 角色精灵表；敌人按族群分目录
│   ├── tilesets/
│   ├── ui/theme/                   # 项目界面主题（生成物，见 tools/build_ui_theme.gd）
│   └── vfx/
├── config/                           # 开发期可热重载的外部配置文件
├── data/{characters,enemies,items,rooms,upgrades,weapons}/
├── scenes/
│   ├── boot/
│   ├── characters/{player,enemies}/
│   ├── combat/
│   ├── levels/{rooms,biomes}/
│   ├── ui/{hud,menus,components}/
│   └── world/
├── scripts/
│   ├── autoload/                     # 仅少量全局服务
│   ├── combat/
│   ├── components/
│   ├── core/
│   ├── economy/
│   ├── generation/
│   ├── input/
│   ├── save/
│   └── ui/
├── tests/
└── tools/
```

这是推荐骨架，不要求空目录全部预建。按领域/功能组织，不要按文件类型建无边界大目录。场景专属脚本/资源尽量靠近场景；跨场景复用内容再抽到公共目录。新增顶层目录或改变职责时说明原因并更新规范。

## 2. 目录职责

- `assets/`：原始、可编辑的美术/音频/字体/材质源资产。
- `data/`：可复用的静态内容定义，如武器、敌人、升级、房间资源。
- `config/`：开发期的外部配置，覆盖 `data/` 里的默认值，方便"边跑边调"。当前只有 `weapons.json`（武器与招式的全部属性），由 `scripts/combat/weapon/weapon_config.gd` 监听并热重载。它是 `data/` 的**覆盖层**，不是第二份数据；默认值仍在 `data/weapons/**/*.tres`，删掉配置项即回到默认。配置文件不进存档，导出后从 `res://` 只读。
- `scenes/`：Godot 场景组合文件。
- `scripts/`：跨场景逻辑、系统服务和复用组件。
- `addons/`：经过审批的第三方插件；保留许可证与来源。
- `tests/`：自动测试、固定种子测试场景和复现用例。
- `tools/`：可复用导入、校验、构建辅助工具；不存放个人临时脚本。当前有 `build_ui_theme.gd`（由色板生成界面主题）、`build_sprite_sheets.gd`（把 AI 生成的源精灵表切成透明图集与 `SpriteFrames`）与 `capture_screenshot.gd`（截取场景截图，用于检查界面外观）。
- `docs/`：规范、玩法规格、管线说明与决策记录。

同一内容维持单一权威来源，避免参数同时散落在场景、脚本常量和重复数据文件。

## 3. 命名规则

统一使用英文 ASCII 命名，避免空格、中文路径和含糊缩写；玩家可见文案不受此路径命名限制。

| 类型 | 规则 | 示例 |
|---|---|---|
| 目录 | `snake_case` | `elite_enemies/` |
| GDScript | `snake_case.gd` | `damage_receiver.gd` |
| 场景 | `snake_case.tscn` | `elite_archer.tscn` |
| 数据资源 | `snake_case.tres` | `iron_sword.tres` |
| 图片/音频源文件 | `snake_case`，按需加用途/序号 | `goblin_attack_01.png` |
| 类名 / `class_name` | `PascalCase` | `WeaponDefinition` |
| 函数、变量、信号 | `snake_case` | `apply_damage()`、`health_changed` |
| 常量 / 枚举成员 | `CONSTANT_CASE` | `MAX_ROOM_COUNT` |
| 节点 | 项目内统一采用 `PascalCase` 或语义化 `snake_case` | `Hurtbox`、`AnimationPlayer` |
| InputMap 动作 | `snake_case` | `move_left`、`primary_attack` |

文件名应体现主类/用途。避免 `manager.gd`、`utils.gd`、`new_scene2.tscn`、`final_final2`。资源变体使用稳定后缀如 `_small`、`_large`、`_01`。重命名通过 Godot 文件系统或同步修改引用，并验证受影响场景。

## 4. 忽略与入库

不得提交 `.godot/`、临时导出目录、编辑器个人布局、崩溃日志和本机缓存。Godot UID 元数据（例如 `.gd.uid`）和场景 UID 引用应按项目版本需求入库；不要宽泛忽略所有 `*.uid`。原始可编辑源资产和导入设置应入库。

资源体积大时先统一 Git LFS/资产管理方案和阈值；不可只在个人机器配置。

**当前入库策略（负责人 2026-12-11 确认）**

- **阈值**：单个文件 ≥ 2 MiB，或属于「可编辑原始素材」的文件，走 **Git LFS**。
- **源素材**：角色精灵表的源图（`assets/sprites/characters/**` 下三张 PNG，单张 5–6 MiB）按 LFS 入库，规则写在仓库根目录 `.gitattributes`；新增源素材时把路径补进该文件。
- **运行期资源**：切好的图集（`*_atlas.png`）只有几十 KB，保持普通 git 对象，保证克隆下来即可运行，不需要先拉 LFS。
- **本地环境**：参与协作的机器需安装 `git-lfs` 并执行 `git lfs install`；LFS 未安装时拉取会得到指针文件而非真实图片。
