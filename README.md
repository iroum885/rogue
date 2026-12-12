# PC 端 2D 动作肉鸽

项目当前处于可玩原型阶段，计划通过 Steam 发售；初始工程采用 Godot 4.7.2，目标操作系统和具体 Steamworks 功能仍待项目负责人确认。

## 仓库规范入口

- Agent 开始工作：先读 [`AGENTS.md`](AGENTS.md)，根据任务路由读取 `docs/` 中对应的规范。
- 项目规则与待确认配置：[`docs/PROJECT_DECISIONS.md`](docs/PROJECT_DECISIONS.md)。
- 人类维护者可从 [`docs/engineering/REPOSITORY_STRUCTURE.md`](docs/engineering/REPOSITORY_STRUCTURE.md) 浏览仓库目录约定。
- 美术资源占位与后续替换请维护 [`docs/production/ART_ASSET_CATALOG.md`](docs/production/ART_ASSET_CATALOG.md)；界面与特效当前统一先用几何占位，角色外观已接入首版 AI 生成精灵表。
- 非占位资产的来源与授权登记在 [`docs/production/ASSET_LICENSE_LEDGER.md`](docs/production/ASSET_LICENSE_LEDGER.md)；生成服务的商用与再分发条款已由负责人于 2026-12-11 确认，署名与地区披露要求仍待发布前核对。
- 武器、装备、技能、敌人和输入模块设计从 [`docs/gameplay/README.md`](docs/gameplay/README.md) 进入，分别维护在对应设计文档中；角色动画规格见 [`docs/gameplay/ANIMATION.md`](docs/gameplay/ANIMATION.md)。
- 输入初版键鼠与 Xbox 手柄映射已配置在 Godot 4.7.2 InputMap，并有可运行的几何演示场景；实体手柄测试待做。规格见 [`docs/gameplay/INPUT_MODULE.md`](docs/gameplay/INPUT_MODULE.md)。

## 当前状态

- 游戏：已有 2D 横板动作肉鸽基础可玩切片，包含移动、二段跳、近战、闪避、敌人波次和生命 HUD；不代表完整内容、局外成长或随机房间生成已完成。
- 状态模块：已实现每角色一个的状态实例（行为状态打断/改变、技能状态施加/消除、属性状态百分比增减与三类查询），已挂接到玩家与敌人；规格见 [`docs/gameplay/STATE_MODULE.md`](docs/gameplay/STATE_MODULE.md)。
- 战斗设计：击中组件、命中属性快照、攻击状态机（前摇/生效/后摇与连段）、武器招式数据与角色组件装配已实现并接入玩家与敌人；规格见 [`docs/gameplay/HIT_AND_ATTACK.md`](docs/gameplay/HIT_AND_ATTACK.md)。
- 攻击可视化：玩家与敌人的攻击范围与当前阶段已可视化（前摇绿 / 生效红 / 后摇橙，角色头顶显示阶段与剩余时间），范围形状与招式判定框同源；规格见 [`docs/gameplay/HIT_AND_ATTACK.md`](docs/gameplay/HIT_AND_ATTACK.md)。
- 界面主题：全项目共用一套 Theme（面板、按钮、进度条与命名文字样式）。色板集中在 `scripts/ui/ui_palette.gd`，主题由 `tools/build_ui_theme.gd` 生成，属于**生成物**，改色板后重新生成而不是手工编辑 `.tres`。HUD 重做为「波次与生命条」面板（左上）与「携带」栏（右上），属性菜单改为高度随内容自适应的面板，每个物品行带一枚程序化矢量图标并有选中高亮；清单见 [`docs/production/ART_ASSET_CATALOG.md`](docs/production/ART_ASSET_CATALOG.md)。
- 打击感：命中时在受击位置浮出伤害数字并迸出火花，受击角色闪白；屏幕震动强度来自招式数据的 `shake_strength`（可用 `config/weapons.json` 调），敌人死亡时淡出消散而非瞬间消失。命中停顿沿用既有实现。
- 角色外观：玩家（双拳 / 持铁剑两套）与杂兵接入首版 AI 生成精灵表。源图走「洋红底 + 规则网格」约定，由 `tools/build_sprite_sheets.gd` 抠背景、切分、逐行对齐地面线并降采样成透明图集与 `SpriteFrames`；运行时由 `CharacterAnimator` 按行为状态与**攻击相位时钟**选帧，击打帧与命中框开启时刻对齐，前摇被属性压缩时自动跟随；拾取铁剑即切换持剑外观。规格见 [`docs/gameplay/ANIMATION.md`](docs/gameplay/ANIMATION.md)。
- 背包与拾取：槽位制背包（武器 1 + 被动装备 + 消耗品）、走近按键拾取、武器替换与掉落回双拳已实现，含占位物品数据与自动化测试；规格见 [`docs/gameplay/INVENTORY.md`](docs/gameplay/INVENTORY.md)。敌人掉落表与局外内容尚未实现。
- 战斗实验室：一张地图四个工位（输入序列台 / 攻击手感台 / 伤害标定台 / 战斗对练台），配训练木桩与白名单运行时调参命令，伤害分项由战斗侧提供；规格见 [`docs/engineering/TEST_SCENES.md`](docs/engineering/TEST_SCENES.md)。
- 战斗手感调参：武器与招式的属性（前摇/生效/后摇、伤害、攻击框、击退等）可用外部配置文件 `config/weapons.json` 覆盖，改完存盘即热重载（无需重启），删掉键即恢复数据文件默认值；规格见 [`docs/engineering/TEST_SCENES.md`](docs/engineering/TEST_SCENES.md) 第 7 节。
- 工程：Godot 4.7.2 初始工程与输入原型已建立；当前启动主场景为横板战斗骨架。
- Steam：计划发售平台（已确认）；发行日期、商店页、Steamworks 功能与交付流程：待规划。
- Godot：初版工程锁定 4.7.2；渲染器、分辨率、测试框架、CI、导出配置及目标操作系统仍待确认。
- 新增项目配置时，应同步更新本文件和决策记录；不要假定未定项已经批准。

## 常用命令

以下命令均从仓库根目录执行，使用相对路径；先将 `godot` 配置为本机 Godot 4.7.2 可执行文件（或按本机环境使用可执行文件名）。不要把个人安装目录写入仓库脚本或文档。

### 运行项目

```powershell
godot --path .
```

### 在编辑器中打开项目

```powershell
godot --editor --path .
```

### 无头导入/解析检查

```powershell
godot --headless --editor --path . --quit
```

### 无头启动主场景并短暂运行

```powershell
godot --headless --path . --quit-after 3
```

### 无头运行状态模块测试

```powershell
godot --headless --path . --script res://tests/state/state_module_tests.gd
```

该脚本以退出码 0 表示全部通过、1 表示存在失败用例；当前覆盖行为状态打断优先级、霸体免打断、圣洁与污垢互斥、属性百分比叠加与三类查询。

### 无头运行战斗测试

```powershell
godot --headless --path . --script res://tests/combat/combat_tests.gd
godot --headless --path . --script res://tests/combat/scene_combat_tests.gd
```

`combat_tests.gd` 覆盖攻击状态机的阶段推进、行为状态写入、打断退出、连段与输入缓冲、命中结算、去重与属性快照；`scene_combat_tests.gd` 加载真实玩家与敌人场景，验证 Area2D 检测路径下的实际命中、掉血与受击状态。两者同样以退出码 0/1 表示全部通过或存在失败。

### 无头运行背包与拾取测试

```powershell
godot --headless --path . --script res://tests/economy/inventory_tests.gd
godot --headless --path . --script res://tests/economy/scene_pickup_tests.gd
```

`inventory_tests.gd` 覆盖入库顺序、武器替换、被动装备修饰的施加与释放、堆叠与溢出、满槽替换最旧、消耗品使用与「满血不浪费」；`scene_pickup_tests.gd` 走真实 Area2D 检测路径，覆盖「靠近发现 → 拾取入包 → 攻击组件跟随 → 旧武器掉地 → 丢武器回落双拳」。两者同样以退出码 0/1 表示全部通过或存在失败。

### 无头运行攻击范围可视化测试

```powershell
godot --headless --path . --script res://tests/combat/attack_range_visualizer_tests.gd
```

覆盖攻击范围形状与招式判定框同源、前摇/生效/后摇三阶段配色与阶段文字、攻击结束或被打断后隐藏、朝向翻转时范围同步翻转，以及玩家与敌人场景的接入情况。

### 无头运行移动打断测试

```powershell
godot --headless --path . --script res://tests/combat/movement_cancel_tests.gd
```

走真实玩家场景与真实输入路径，覆盖移动打断攻击：前摇与后摇里按住方向键立即取消攻击且移动状态不被覆盖、生效期移动打不断攻击（优先级拒绝）且身体仍被独占、起手时已按住方向键则攻击当帧被取消、`LOCK` 策略仍然独占身体。

### 无头运行界面与打击感测试

```powershell
godot --headless --path . --script res://tests/ui/ui_theme_tests.gd
godot --headless --path . --script res://tests/combat/hit_feedback_tests.gd
```

`ui_theme_tests.gd` 校验主题确实来自色板且已接入运行中的工程（手工改 `.tres` 会失败）、HUD 的生命条与图标随角色状态更新、属性菜单的物品行有图标与选中高亮；`hit_feedback_tests.gd` 校验震动强度从招式数据一路传到命中结果、受击生成伤害数字而无效命中不生成、屏幕震动会衰减并让摄像机归位、敌人死亡后先淡出再移除。两者同样以退出码 0/1 表示全部通过或存在失败。

### 无头运行角色动画测试

```powershell
godot --headless --path . --script res://tests/combat/character_animator_tests.gd
```

校验图集动画名与帧数、背景已抠净、行为状态到动画的映射、攻击相位帧（击打帧必须落在生效期，前摇被压缩 90% 后仍指向同一帧）以及武器换装回落到兜底外观。退出码 0/1 表示全部通过或存在失败。

### 重新生成界面主题

```powershell
godot --headless --path . --script res://tools/build_ui_theme.gd
```

界面主题是生成物：`scripts/ui/ui_palette.gd` 是色板的唯一真源。改色板后运行上面的命令重新生成 `assets/ui/theme/game_theme.tres`，**不要手工编辑 `.tres`**——`tests/ui/ui_theme_tests.gd` 会比对生成物与色板，手改会失败。

### 重新生成角色精灵表

```powershell
godot --headless --path . --import
godot --headless --path . --script res://tools/build_sprite_sheets.gd
```

源精灵表放在 `assets/sprites/characters/**`（洋红底 + 规则网格 + 细白分隔线），工具按颜色规则抠掉背景与分隔线，按 uniform 网格切分，逐行对齐地面线，再按**预乘 alpha 的面积平均**降采样到游戏实际尺寸（玩家 48 px、杂兵 40 px），输出 `*_atlas.png` 与 `*_frames.tres`。这些产物都是**生成物**，不要手工编辑。

第一步的 `--import` 不能省：`SpriteFrames` 引用的是导入后的纹理，先导入再切图。图集字节稳定，重复运行不会破坏 `.import`。源图的原始生成提示词保存在 [`docs/production/sprite_source_requests/`](docs/production/sprite_source_requests/)，来源与授权见 [`docs/production/ASSET_LICENSE_LEDGER.md`](docs/production/ASSET_LICENSE_LEDGER.md)。

### 截取界面截图

```powershell
godot --path . --script res://tools/capture_screenshot.gd -- res://scenes/combat/side_scroller_demo.tscn out.png --frames 120
```

用于在没有人工操作的情况下检查界面外观。`--frames` 控制截图前运行的帧数，`--open` 指定截图前打开的面板路径，`--press` 模拟按键（逗号分隔，可带按住帧数，例如 `move_right:45,pickup:1`），`--settle` 指定按键之后再等多少帧再截图（用来抓攻击生效帧这类还在播放中的画面）。该命令需要显示器，不能加 `--headless`，因为无头渲染器不绘制画面。

### 运行战斗实验室

```powershell
godot --path . res://tests/scenes/combat_lab.tscn
godot --path . res://tests/scenes/combat_lab.tscn -- --lab-station=damage
```

实验室是一张四个工位的测试地图：输入序列台、攻击手感台、伤害标定台、战斗对练台。走到工位即进入，走出即重置；调试栏（**F9**）里输入 `lab help` 查看白名单调参命令（`goto` / `reset` / `weapon` / `policy` / `buffer` / `hitconfirm` / `def` / `hp` / `armor` / `seed` / `config`）。输入序列台记录最近 10 条按键与它们之间的间隔，整个队列逐条列在左上角，右侧侧栏同步显示；`Backspace` 或 `lab input clear` 一键清除。规格见 [`docs/engineering/TEST_SCENES.md`](docs/engineering/TEST_SCENES.md)。

### 武器属性热重载配置

`config/weapons.json` 用武器 id 或招式 id 覆盖属性，字段名与 `WeaponDefinition` / `AttackMoveDefinition` 的属性同名，单位为秒，只写要改的字段：

```json
{
	"weapons": {
		"weapon.sword.iron": { "base_damage": 2.4 }
	},
	"moves": {
		"move.sword.slash_1": {
			"windup_sec": 0.2,
			"hitbox_size": { "x": 66.0, "y": 52.0 }
		}
	}
}
```

游戏运行中改这个文件并保存，半秒内自动生效，不需要重启。实验室 HUD 左上角常驻显示当前生效的数值，被配置覆盖的条目前面带 `*`；调试事件栏会记录 `配置已应用：N 把武器 / M 段招式`。删掉某个键即可让该条目恢复 `data/weapons/**/*.tres` 里的默认值。向量写成 `{"x": 26, "y": -8}`，枚举写成名字（如 `"lock"` / `"cancel"` / `"knockback"`）。配置文件只覆盖武器数据，不参与存档，导出后从 `res://` 只读。

### 无头运行战斗实验室测试

```powershell
godot --headless --path . --script res://tests/lab/combat_lab_tests.gd
godot --headless --path . --script res://tests/lab/input_station_tests.gd
```

覆盖四个工位的存在与切换、玩家站位对齐、`lab` 命令白名单分发、伤害分项（基础 × 攻击 × 暴击 × 目标防御）与暴击倍率只作用一次、离开工位重置、走出对练台清场、玩家倒下后工位仍可继续使用，以及武器配置的覆盖生效、类型转换、字段缺省不动、保存即热重载、删键恢复默认、坏文件拒绝且保留已生效值。输入序列台另有一组测试：按键/鼠标键/扳机入记录、间隔测量、最多 10 条、一键清除。

### 无头运行武器配置测试

```powershell
godot --headless --path . --script res://tests/combat/weapon_config_tests.gd
```

覆盖武器级与招式级字段的覆盖、字符串/向量/枚举/布尔/数字的类型转换、未知 id 与不可覆盖字段的告警、删键恢复数据文件默认值、坏文件保留已生效值、存盘即热重载与重置。

## 当前原型操作

- **键鼠**：A/D 移动，Space 跳跃/二段跳，J 或鼠标左键攻击，Shift 闪避，E 拾取地面物品，1/2/3 使用消耗品，Esc 暂停。
- **Xbox 手柄**：左摇杆移动，A 跳跃/二段跳，RT 攻击，RB 闪避，Y 拾取，Menu 暂停。
- 攻击为三段连段（铁剑）：在后摇期间再次按下攻击可接续下一段，最后一段后摇结束后回到待机。
- 玩家开局空手（双拳），地面放有可拾取的铁剑；拾取后立即装备，替换下来的武器掉在原地可再捡回，丢武器则回到双拳。
- 清空当前波次后会自动进入下一波；生命耗尽后按 E（键鼠）或 A（手柄）重新开始。

## 调试工具

项目级调试模块规格与当前接入状态见 [`docs/engineering/DEBUG_MODULE.md`](docs/engineering/DEBUG_MODULE.md)，通用工具规则见 [`docs/engineering/DEBUG_TOOLS.md`](docs/engineering/DEBUG_TOOLS.md)。主程序使用同一个窗口：左侧渲染游戏画面，右侧是 DebugModule 终端调试侧栏，按 **F9** 折叠/展开右侧栏（避开 Harness 的 F3 快捷键冲突）；游戏区域保持 16:9 并随窗口等比缩放，侧栏收起时游戏区域铺满整个窗口。实时事件日志、输入/战斗诊断分别显示，命令行仅接受 `help`、`clear`、`status`、`input`、`combat`、`close` 白名单命令，不执行脚本、shell 或玩法修改。启动时可用以下命令默认打开调试栏：

```powershell
godot --path . -- --debug
```

`--` 后的 `--debug` 是传给游戏的用户参数，可在启动时默认显示调试栏；`--input-debug` 仍兼容。按 F9 可折叠/展开右侧栏。命令示例：`help` 查看命令、`status` 查看模块状态、`input` / `combat` 查看快照、`clear` 清空本次运行日志、`close` 折叠调试栏。PowerShell 可从仓库根目录执行；个人 Godot 安装路径不得写入仓库文档或脚本。

调试模块本身不认识具体玩法：场景可以调用 `register_section()` 注册自己的诊断分区、调用 `register_command()` 注册自己的命令，模块只负责渲染与转发。战斗实验室据此注册了 `lab` 分区与 `lab` 命令，见 [`docs/engineering/TEST_SCENES.md`](docs/engineering/TEST_SCENES.md)。

## 开始开发前

1. 确认并记录 `docs/PROJECT_DECISIONS.md` 中的关键选项。
2. 使用锁定版本 Godot 打开 `project.godot`。
3. 按规范新增最小可运行启动场景和验证流程。
4. 通过任务/PR 管理变更，并提供测试证据。
