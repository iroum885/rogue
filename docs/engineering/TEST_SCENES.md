# 战斗测试场景（战斗实验室）规格

> 状态：**已实现**。一张横向地图上放三个工位：攻击手感台、伤害标定台、战斗对练台。工位代码位于 `tests/scenes/`，调试面板保持场景无关，实验室自己注册 `lab` 分区与 `lab` 命令。

## 1. 目标与边界

### 目标

- 给战斗手感、伤害公式和整场对局各提供一张可反复走进去的"工位"，让设计者能改一个数、立刻看到结果。
- 工位只读战斗系统的既有数据，不复制伤害公式，也不改写战斗规则。
- 运行时调参通过白名单开发命令完成，命令与普通玩法输入分离，且默认不打开。
- 场景可重复进入且状态可复现：固定随机种子，走出工位即重置。

### 非目标

- 不是正式关卡，不参与局外成长、房间生成或存档。
- 不在实验室里写新的战斗规则；所有数值仍来自 `data/` 与战斗组件。
- 不做通用作弊控制台：命令是封闭白名单，不接受脚本、表达式或任意参数。
- 不替代自动化测试：实验室是给人用的，自动化断言由 `tests/lab/combat_lab_tests.gd` 承担。

## 2. 结构

```text
tests/scenes/
├── lab_dummy.{gd,tres,tscn}      # 训练木桩：只受击不还手
├── lab_station.gd                 # 工位基类
├── stations/
│   ├── attack_station.{gd,tscn}   # 攻击手感台
│   ├── damage_station.{gd,tscn}   # 伤害标定台
│   └── duel_station.{gd,tscn}     # 战斗对练台
└── combat_lab.{gd,tscn}           # 地图：玩家、相机、HUD、命令分发
```

代码放在 `tests/` 下，是因为 `docs/engineering/REPOSITORY_STRUCTURE.md` 把 `tests/` 定义为"自动测试、固定种子测试场景和复现用例"。实验室属于固定种子的测试场景。

地图布局（一条走廊，三个工位）：

| 工位 | 中心 x | 目标 | 负责回答的问题 |
|---|---|---|---|
| 攻击手感台 `attack` | 420 | 木桩（不还手） | 招式前摇/生效/后摇多长、按键到命中多久、连段是否接得上 |
| 伤害标定台 `damage` | 980 | 木桩（可调防御/生命/霸体） | 这一击为什么是这个伤害：基础 × 攻击 × 暴击 × 目标防御 |
| 战斗对练台 `duel` | 1540 | 敌人（会还手） | 整场对局：互相打断、击退、谁先倒下 |

玩家走到工位范围（中心 ±230）即进入，工位会把玩家对齐到工位站位；走出所有工位范围即离开，离开时工位重置，下次进入回到同样的起点。

## 3. 工位职责

### 3.1 攻击手感台

记录最近一次攻击：招式 id、前摇/生效/后摇时长（直接读招式定义，不复制一份）、按键到命中的秒数、攻击次数与命中次数。相位时长与剩余时间由 `AttackComponent` 提供，头顶的相位文字来自攻击范围可视化组件。

### 3.2 伤害标定台

记录最近一次命中的**伤害分项**。分项由战斗侧在 `HitComponent.receive_hit()` 里填好，随 `HitOutcome.damage_breakdown` 一起返回，实验室只负责显示：

```text
基础 2.00 × 攻击 0.90 × 暴击 1.00 × 目标 1.00 = 1.80 → 2
```

实验室不反算、不四舍五入、不补算，因此屏幕上的分项与游戏实际结算的是同一组数。

### 3.3 战斗对练台

生成一个会还手的敌人，观察完整对局：对手生命、玩家命中次数、玩家受击次数与最近承受伤害。对手只在本工位存在，走出即清场。

### 3.4 训练木桩

新建的 `LabDummy`，不复用带 AI 的 `GruntEnemy`：只受击、不还手、不移动。防御、生命上限、霸体都是运行时值：

- 防御通过属性百分比状态施加，遵循 `AttributesComponent` 的 `1/(1+防御)` 曲线；
- 生命上限走 `HealthComponent.max_health_override`；
- 霸体走状态模块的 `SUPER_ARMOR`，受击时拒绝一切行为打断。

## 4. 命令白名单

命令在调试面板输入（**F9** 打开），以 `lab` 开头。命令只影响当前会话，不写盘、不影响存档。

| 命令 | 作用 |
|---|---|
| `lab goto <attack\|damage\|duel>` | 切换工位并把玩家对齐到站位 |
| `lab reset [all]` | 重置当前工位；`all` 连同全部工位与玩家生命一起重置 |
| `lab weapon <fists\|sword\|claw>` | 切换武器，走背包的正常路径 |
| `lab policy <lock\|cancel>` | 招式移动策略：锁定身体 / 可被移动取消 |
| `lab buffer <秒>` | 攻击输入缓冲时长 |
| `lab hitconfirm <on\|off>` | 连段是否需要命中才续接 |
| `lab def <百分比>` | 目标防御（`lab def 25` ＝ +25%） |
| `lab hp <生命值>` | 目标生命上限（并回满） |
| `lab armor <on\|off>` | 目标霸体 |
| `lab seed <整数>` | 固定随机种子，暴击判定随之固定 |
| `lab config <show\|reload\|reset>` | 武器属性配置：查看生效值 / 重新读取文件 / 丢弃配置恢复默认 |
| `lab stations` | 列出工位 |
| `lab help` | 打印上面这张表 |

未知命令返回 `[error]`，不执行任何东西。

调试模块本身不认识 `lab`：它只提供"注册分区"和"注册命令"两个通用能力，实验室自己去注册，命令原文整行转交实验室处理。这样调试模块保持场景无关，新增别的调试场景不需要改它。

### 4.1 武器属性为什么不用命令直接设值

前摇/生效/后摇、伤害、攻击框这些数值的运行时调参**不提供"直接设值"命令**，只有 `show` / `reload` / `reset` 三个控制命令。原因是同一份数值可能同时来自三处：数据文件、运行中的临时改动、配置文件。如果命令能直接设值，就会出现"命令行设的值和配置文件谁覆盖谁"的解释负担，调参时也难以判断屏幕上那个数字到底是哪来的。

配置文件的规则是明确的单向覆盖：

```text
配置 > 运行时临时值 > data/weapons/**/*.tres 默认值
```

配置文件是唯一事实源，命令只负责观察与控制它的加载，不负责绕过它写值。

## 5. 启动方式

```powershell
# 直接运行实验室
godot --path . res://tests/scenes/combat_lab.tscn

# 启动即进入某个工位
godot --path . res://tests/scenes/combat_lab.tscn -- --lab-station=damage

# 启动即打开调试栏
godot --path . res://tests/scenes/combat_lab.tscn -- --debug
```

实验室自带窗口缩放处理（`content_scale_mode = CANVAS_ITEMS`，基准 1280×720），窗口小于设计尺寸时整体缩放而不是裁切。

## 6. 实现约定

- **组件引用一律按类型找兄弟节点。** Godot 4.7.2 的 `.tscn` 里节点引用（`NodePath("../X")` 与 `NodePath("X")`）在运行时解析为 null，因此实验室与战斗组件之间不存节点引用，改用仓库既有约定。
- **玩家由实验室生成，不写在场景文件里。** 玩家场景自带死亡标记，外部无法复活；实验室在玩家倒下时替换角色，保证工位不会因为一次失败就废掉。
- **相机是自由节点，由实验室每帧移动。** 相机若作为玩家的子节点，自己的平滑会和父节点变换叠加两次，会永久偏离它跟随的角色。
- **工位之间不互相知道。** 基类 `LabStation` 只定义"目标、计数、命令、诊断行"，具体工位各自实现。

## 7. 武器属性配置与热重载

### 7.1 配置文件

```text
config/weapons.json
```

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

- **`weapons` 按武器 id 索引**：`weapon.fist.bare` / `weapon.sword.iron` / `weapon.grunt.claw`。
- **`moves` 按招式 id 索引**：`move.fist.jab_left` / `move.fist.jab_right` / `move.fist.push_palm` / `move.sword.slash_1..3` / `move.grunt.claw`。
- **字段名与资源属性同名**：`windup_sec` / `active_sec` / `recovery_sec` / `base_damage` / `damage_multiplier` / `hitbox_offset` / `hitbox_size` / `knockback` / `hit_stun_sec` / `forced_behavior` / `movement_policy` 等，单位与资源一致（秒）。
- **字段可选**：只写要改的字段，没写的字段保持数据文件里的值。
- **删掉某个键即可恢复**该条目的数据文件默认值。
- `config/weapons.json` 是**覆盖层**，默认值仍在 `data/weapons/**/*.tres`。仓库里提交的配置与数据文件一致，即"配置不改变任何东西"。

值的写法：

| 类型 | 写法 | 例子 |
|---|---|---|
| 数字 | JSON 数字 | `"windup_sec": 0.2` |
| 布尔 | JSON 布尔 | `"can_crit": false` |
| 字符串 | JSON 字符串 | `"display_name": "拳套"` |
| 字符串列表 | JSON 数组 | `"tags": ["melee", "fist"]` |
| 向量 | `{"x": .., "y": ..}` 或 `[x, y]` | `"hitbox_size": { "x": 66.0, "y": 52.0 }` |
| 枚举 | 枚举名（小写） | `"movement_policy": "cancel"`、`"forced_behavior": "knockback"` |
| 场景 | 资源路径字符串 | `"visual_scene": "res://scenes/weapons/bare_fists.tscn"` |

**不可覆盖的字段**：武器的 `id`（它就是索引键）、武器的 `attack_moves`（结构由数据文件决定）、以及任何资源上不存在的字段。写这些字段会在调试事件栏产生告警，并被忽略。

### 7.2 热重载

加载器是 `scripts/combat/weapon/weapon_config.gd`（`WeaponConfig` 节点），实验室场景里有一个实例。

- 每 `poll_interval_sec`（默认 0.5 秒）比对一次文件内容的 **sha256 摘要**。用摘要而不是修改时间，是为了不漏掉同一秒内的两次保存。
- 发现变化就重新读取并应用；**改完存盘即生效，不需要重启游戏**。
- 应用前先把上一次覆盖的值还原，再套用新值，因此删键能正确回到默认值。
- **坏文件不改变已生效的值**：JSON 解析失败或文件缺失时保留上一次的结果，并在调试事件里报错，不会让一次手滑把手感清零。
- **未知 id 与非法字段只告警**：跳过该条目，其余条目照常生效。
- 应用只改内存中的资源实例，不写 `.tres`。

### 7.3 覆盖为什么能作用到游戏里

武器定义是**共享资源实例**：场景文件、背包、攻击组件和加载器拿到的是同一个对象。加载器在启动时用 `load()` 取到这些实例并写入配置值，游戏里再读到的就是改过的值。

因此热重载立即生效，不需要重新实例化场景或重启进程。

> 注意：`preload` 常量读到的是脚本解析时的旧值。自动化测试要断言覆盖后的值，必须走运行时路径（`load()` 的结果，或 `attack_component.get_weapon_definition().get_move(i)`）。

### 7.4 看得见的反馈

实验室 HUD 左上角常驻显示当前武器的生效数值：

```text
武器配置（res://config/weapons.json，* ＝ 配置覆盖）
* weapon.fist.bare | 基础伤害 2.00 / 暴击 0.00
* move.fist.jab_left | 前摇 0.300 / 生效 0.060 / 后摇 0.160
  move.fist.push_palm | 前摇 0.200 / 生效 0.100 / 后摇 0.280
```

带 `*` 的表示该条目正被配置文件覆盖。因此调参循环是：改 JSON → 存盘 → 看 HUD 的数字变了 → 挥一次手验证手感。

调试事件栏会记录每次应用：`配置已应用：3 把武器 / 7 段招式`。

### 7.5 边界

- 配置从 `res://` 读取，**导出后的 Release 构建里只读**，烘焙进数据文件的值才是最终值。配置是开发期工具。
- 配置文件只覆盖**武器与招式**。角色、装备、消耗品的数值不在这条链路上。
- 配置文件不参与存档，也不写盘。

## 8. 验收

- [x] 三个工位存在，id 分别为 `attack` / `damage` / `duel`，进入后玩家被对齐到站位。
- [x] 调试模块出现 `lab` 分区与 `lab` 命令，且模块本身不含任何实验室知识。
- [x] `lab goto / reset / weapon / policy / buffer / hitconfirm / def / hp / armor / seed / config` 全部按白名单工作，未知命令被拒绝。
- [x] 伤害分项来自战斗侧 `HitOutcome.damage_breakdown`，与实际结算一致。
- [x] 暴击倍率只作用一次（`lab` 与自动化测试都覆盖）。
- [x] 走出工位即重置；对练台走出即清场。
- [x] 玩家倒下后工位仍可继续使用。
- [x] 自动化测试 `tests/lab/combat_lab_tests.gd` 全部通过（74 项断言）。
- [x] 自动化测试 `tests/combat/weapon_config_tests.gd` 全部通过（43 项断言）。
- [x] 覆盖立即生效：运行中的游戏改 JSON 后 HUD 数值随之变化，无需重启（实机验证，武器级与招式级都验证过）。
- [x] 删掉键即恢复该条目的数据文件默认值。
- [x] 坏配置文件不改变已生效的值。
- [x] 未知 id 与不可覆盖字段只告警，不影响其余条目。
- [x] Release 构建处置已拍板：实验室与 `config/` 都随构建打包，配置在导出后只读（负责人确认于 2026-12-10）。

## 9. 变更记录

- 2026-12-10：初版实现。地图 + 三工位 + 木桩 + `lab` 白名单命令 + 调试模块通用注册能力 + 自动化测试。
- 2026-12-10：新增招式时长配置文件与热重载（`config/combat_timing.json` + `CombatTimingConfig`），HUD 常驻显示生效时长，`lab timing` 提供查看/重载/丢弃。
- 2026-12-10：配置层扩展到**全部武器属性**：`config/combat_timing.json` 合并为 `config/weapons.json`，加载器改名 `WeaponConfig` 并移到 `scripts/combat/weapon/`；覆盖范围从三个时长扩展到武器与招式的所有可覆盖字段；`lab timing` 改名 `lab config`；新增 `tests/combat/weapon_config_tests.gd`。
