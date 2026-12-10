# 击中组件与攻击状态机规格

> 状态：**已实现（M1 + M2）**。第 1–8 节描述目标设计与接口契约，已在 Godot 4.7.2 中实现并通过无头测试；第 10 节记录负责人已确认的决策。
> 关联：[`STATE_MODULE.md`](STATE_MODULE.md)（行为状态与属性状态权威来源）、[`WEAPONS.md`](WEAPONS.md)（武器条目台账）、[`INPUT_MODULE.md`](INPUT_MODULE.md)（输入层契约）、[`../engineering/ARCHITECTURE.md`](../engineering/ARCHITECTURE.md)（统一伤害入口与随机性约束）。

## 1. 术语对照

| 需求用语 | 本文用语 | 说明 |
|---|---|---|
| 击中组件 | `HitComponent` | 挂在角色上，同时具备「被击中」与「施加击中」两种能力 |
| 属性列表 | `AttributeSnapshot` | 命中瞬间冻结的目标属性只读快照 |
| 攻击状态机 | `AttackMove`（运行时 `AttackComponent` 内的一个阶段序列） | 前摇/生效/后摇三部分 |
| 攻击状态机列表 | `WeaponDefinition.attack_moves` | 一把武器持有一个有序招式列表，索引即连段顺序 |
| 准备 | `BehaviorState.Kind.READY` | 待新增行为状态，与待机同档（优先级 0） |
| 状态模块组件 | `StateComponent` | 已实现，见 `STATE_MODULE.md` |
| 输入模块组件 | `InputRouter` | 已实现，玩家专用 |

## 2. 组件拓扑

```text
Character (CharacterBody2D)
├─ BodyShape / Sprite2D                 视觉占位，后续替换正式美术
├─ CollisionShape2D                     身体物理碰撞（层：player_body / enemy_body）
├─ InputComponent      (InputRouter)    仅玩家；弱化为「意图提供者」
├─ StateComponent                       行为/技能/属性三态，唯一权威
├─ AttributesComponent                  基础属性 + 装备修饰 + 状态百分比 → 最终值
├─ HealthComponent                      生命值、死亡、无敌计时
├─ HitComponent                         受击入口 + 攻击框装载
│   ├─ Hurtbox (Area2D)                 层：hurtbox，被动接收
│   └─ HitboxContainer (Node2D)         层：attack_hitbox，由攻击按需创建/启用
├─ AttackComponent                      攻击状态机执行器
├─ KnockbackComponent                   击退缓冲：被推时的位移与衰减
└─ WeaponInstance                       当前武器的运行时形态：定义 + 外形 + 击退配置
```

依赖方向：`AttackComponent` → `WeaponDefinition`/`AttackMoveDefinition`（数据）；`AttackComponent` → `WeaponInstance` → `WeaponDefinition`（实例存在时以实例的定义为准）；`AttackComponent` → `HitComponent`（开攻击框）；`HitComponent` → `AttributesComponent`/`StateComponent`/`HealthComponent`（结算受击）。`StateComponent` 不反向依赖任何战斗组件。

> `WeaponInstance` 是武器的运行时形态：`WeaponDefinition` 是静态数据，装不进节点；武器外形与击退配置需要节点，所以放在实例里。`AttackComponent.weapon`（纯定义）与 `AttackComponent.weapon_instance`（实例）二选一，实例优先。武器槽与「拾取即替换、丢武器回到空手固有招式」的规则属于拾取系统，另开任务实现。

## 3. 击中组件规格

### 3.1 职责边界

| 能力 | 接口 | 归属 |
|---|---|---|
| 被击中 | `receive_hit(hit_info) -> HitOutcome` | 受击方 `HitComponent` |
| 施加击中 | `activate_hitbox(move, hit_info) -> void` / `deactivate_hitboxes()` | 攻击方 `HitComponent` |
| 命中检测 | `Hitbox`(Area2D) 的 `area_entered` + 首次激活补扫 | 攻击方 `HitComponent` |
| 伤害/状态结算 | 全部在 `receive_hit` 内完成 | 受击方 `HitComponent` |

**统一伤害入口**：任何来源（武器、技能、环境、DOT）的伤害都必须经过目标 `HitComponent.receive_hit()`，不得由武器或场景脚本直接改生命值。流血这类无来源持续伤害由 `StateComponent` 产出比例，经角色生命系统调用同一入口的 `receive_percent_damage()` 变体。

### 3.2 碰撞层规划

新增以下层（`project.godot` 的 `layer_names/2d_physics`，编号待实现时按空闲层选定）：

| 层 | 用途 | 谁监听 |
|---|---|---|
| `player_body` / `enemy_body` | 物理推挤与地面 | 各自 `CharacterBody2D` |
| `hurtbox` | 可被击中的体积 | 攻击框 `Hitbox.mask` |
| `attack_hitbox` | 攻击判定体积 | 受击框不监听（单向），避免双触发 |
| `interactable` | 拾取/交互 | 交互检测 |

规则：

- `Hurtbox`：`layer = hurtbox`，`mask = 0`，被动；不参与物理推挤。
- `Hitbox`：`layer = attack_hitbox`，`mask = hurtbox`，仅生效阶段启用。
- 阵营过滤在代码层完成（`HitInfo.faction`），不依赖层；同阵营默认不产生伤害，但保留「可友军伤害」开关给后续机制。
- 视觉节点（`BodyShape`、攻击弧）与判定节点分离，形状数据来自招式定义，避免「看起来打到却没判定」。

### 3.3 检测、去重与多段

1. 生效阶段开始：启用攻击框 → 立刻执行一次 `get_overlapping_areas()` **补扫**（目标已在框内时 `area_entered` 不保证补发），随后每物理帧接收 `area_entered`。
2. 去重：`_hit_counts: Dictionary`（`instance_id -> 命中次数`），在**每次攻击框启用时清空**。
3. 多段：`AttackMove.hit_interval_sec > 0` 时按间隔重开攻击框（清空去重），实现同一招式多次命中。
4. 多目标：`max_targets` 限制单次启用内的命中数；`0` 表示不限。
5. 生命周期：招式切换、打断、退出攻击、角色死亡时**必须**调用 `deactivate_hitboxes()`，不允许攻击框跨阶段存活。

### 3.4 启动前置条件

`AttackComponent.start()` 在以下任一情况拒绝启动，并返回 `false`：

- 角色已死亡；
- 当前行为状态属于 `HIT` / `KNOCKDOWN` / `LAUNCH`（受击硬直不可被 `change()` 直接覆盖）；
- 已在攻击中或处于招式切换的同一帧。

> 该保护是必要的：`change()` 无视优先级，若不显式拦截，攻击会「取消」自己的僵直。

## 4. 属性列表（命中快照）

### 4.1 组成

一次命中冻结一份 `AttributeSnapshot`，分五组。快照**只读**，结算所需数值全部从快照取，禁止用快照反向写状态。

**A. 身份与定位**

| 字段 | 类型 | 来源 |
|---|---|---|
| `instance_id` | int | 实例 |
| `definition_id` | StringName | 角色/敌人定义资源（稳定 ID） |
| `faction` | enum | 角色定义 |
| `global_position` / `facing` | Vector2 / float | 节点 |

**B. 状态模块快照**（`StateComponent`）

| 字段 | 说明 |
|---|---|
| `behavior_kind` / `behavior_priority` | 当前行为状态与档位 |
| `skill_states` | 数组 `{kind, remaining}` |
| `attribute_percents` | 字典 `kind → percent`（8 种百分比属性合计） |
| `is_interrupt_immune` / `has_filth` | 派生标志，等价于 `has_skill_state()` 查询 |

**C. 战斗属性（最终值，已含百分比修正）**

| 字段 | 单位 | 计算 |
|---|---|---|
| `max_health` / `current_health` / `health_ratio` | 点 / 比例 | `HealthComponent` |
| `attack_power` | 点 | `基准值 × (1 + 攻击%)` |
| `damage_reduction` | 比例 | 由 `防御` 百分比换算，换算曲线**待定**（当前建议 `1 - 1/(1+x)` 或直接裁剪到 `[-0.9, 0.9]`，实现前确认） |
| `crit_chance` / `crit_damage` | 比例 | 基础 + 装备 |
| `windup_multiplier` | 倍率 | `1 + 攻击前摇时间减少%`（减少类录为负） |
| `hit_stun_multiplier` | 倍率 | `1 + 击中僵直%` |
| `move_speed` / `jump_multiplier` | 点/倍率 | 基准 × 移速%/跳跃高度% |
| `lifesteal` | 比例 | 吸血% |
| `knockback_resistance` / `stun_resistance` | 比例 | 新增，默认 0；用于重甲敌人与 Boss |
| `knockback_duration` / `launch_duration` / `knockdown_duration` | 秒 | 该角色的击退 / 击飞 / 倒地状态时长（基准 × 百分比属性），由属性列表给出 |

**D. 装备与词条修饰汇总**

| 字段 | 说明 |
|---|---|
| `modifiers` | 数组 `{source_id, attribute_kind, percent}`，保留来源以便调试与 UI 展示 |
| `tags` | 标签集合（`elite`、`armored`、`undead` 等），供招式条件判断 |
| `immunities` | 免疫的技能状态种类集合 |

**E. 受击反应状态**

| 字段 | 说明 |
|---|---|
| `invulnerable` / `invulnerable_remaining` | 闪避、受击无敌 |
| `dead` | 已死亡 |
| `poise` | 韧性/霸体值，**待定**（与 `霸体` 技能状态的关系需先确认） |

### 4.2 返回结构

```gdscript
class_name HitInfo extends RefCounted        # 攻击方产出
var source: Node
var move_id: StringName
var faction: StringName
var base_damage: float
var damage_multiplier: float
var hit_stun_sec: float
var knockback: Vector2
var hit_stop_sec: float
var forced_behavior: int                     # HIT / KNOCKDOWN / LAUNCH / 0 = 无
var effects: Array[HitEffect]                # 流血、污垢等技能状态施加
var can_crit: bool
var element: StringName
```

```gdscript
class_name HitOutcome extends RefCounted      # 受击方返回
var target: Node
var attributes: AttributeSnapshot             # ← 需求中的「属性列表」
var final_damage: int
var is_crit: bool
var killed: bool
var behavior_interrupted: bool                # 是否真的打断了行为状态
var applied_effects: Array                      # [{kind, applied}]
var hit_stop_sec: float
```

- 即使命中被无敌/同阵营/已死亡过滤，`receive_hit()` 仍返回 `HitOutcome`，`final_damage = 0` 且 `attributes` 有效，便于调用方做条件判定与调试显示。
- 多目标一次命中只产生多份 `HitOutcome`，每份各自快照。攻击方不得复用上一目标的快照。

### 4.3 结算顺序（在 `receive_hit` 内固定）

1. 冻结 `AttributeSnapshot`。
2. 过滤：`dead` / `invulnerable` / 同阵营 / 招式条件不满足 → 返回零伤害结果。
3. 暴击判定（使用 Run 注入的确定性随机源，见 `ARCHITECTURE.md` 随机性）。
4. 伤害：`(base_damage × damage_multiplier × 攻击方 attack_power 系数) × (1 - 目标 damage_reduction)`；公式系数**待定**，先用可调常量。
5. 扣血；按 `lifesteal` 回给攻击方。
6. 行为打断：`forced_behavior` 非零且目标非免打断 → `interrupt(forced_behavior, hit_stun_sec × 快照 hit_stun_multiplier)`。
   - 只有 `受击` 使用招式给的僵直时长；`击退`/`击飞`/`倒地` 的时长由目标自身的属性列表给出（见 `STATE_MODULE.md`）。
   - 打断成功且目标进入 `击退`/`击飞`/`倒地` 时，再按 `HitInfo.knockback × (1 - 目标击退抗性)` 写入目标的 `KnockbackComponent` 缓冲。`受击` 不位移。
7. 技能状态施加：逐条调用目标 `StateComponent.apply_skill()`，`圣洁` 拒绝时记录 `applied = false`。
8. 命中反馈：`hit_stop_sec`、屏震、音效、飘字由调用方（或统一 `CombatFeedback`）按结果播放。
9. 产出 `HitOutcome`。

### 4.4 快照生成与一致性

- `AttributesComponent.snapshot()` 是唯一生成入口；`StateComponent`、`HealthComponent`、装备系统都不单独提供快照。
- 一次命中只冻结一次；多段命中每段重新冻结（每段是新的一次 `receive_hit`）。
- 快照 `to_dictionary()` 供调试 HUD 展示（见 `../engineering/DEBUG_MODULE.md`），字段名即上文表头。

### 4.5 伤害分项（`DamageBreakdown`）

一次结算的每一项都会随 `HitOutcome` 返回，诊断视图不必反算：

| 字段 | 含义 |
|---|---|
| `base_damage` | 招式的基础伤害 |
| `attacker_multiplier` | 招式伤害系数 × 攻击方攻击属性 |
| `crit_multiplier` | 暴击倍率；未暴击时为 1.0 |
| `target_multiplier` | 目标防御带来的受伤倍率（`1/(1+防御)`） |
| `raw_damage` | 取整前的伤害 |
| `final_damage` | 取整后（至少 1 点）的伤害 |
| `is_crit` | 本次是否暴击 |

- 分项由**战斗侧**在 `receive_hit()` 内就地填好，场景只负责显示，因此屏幕上的数字与游戏实际结算的是同一组数。
- 暴击倍率只在这里作用一次：`HitInfo.get_damage()` 已经乘过 `crit_multiplier`，结算时不得再乘第二遍。
- 分项在命中被忽略（已死亡、无敌、同阵营）时为 `null`。

## 5. 攻击状态机规格

### 5.1 阶段与状态模块联动

| 阶段 | 行为状态 | 写接口 | 命中框 | 角色可移动 |
|---|---|---|---|---|
| 前摇 `WINDUP` | `READY`（准备，优先级 0） | `change(READY)` | 关 | `LOCK` 独占身体；`CANCEL` 交还角色，移动键按住就会取消攻击 |
| 生效 `ACTIVE` | `ATTACK`（攻击，优先级 3） | `change(ATTACK)` | 开 | 否（身体始终归攻击，移动/跳跃被优先级拒绝） |
| 后摇 `RECOVERY` | `READY`（准备，优先级 0） | `change(READY)` | 关 | `LOCK` 独占身体；`CANCEL` 交还角色，移动键按住就会取消攻击 |
| 退出 | `IDLE`（待机） | `change(IDLE)` | 关 | 是 |

- **必须用 `change()`**，不能用 `interrupt()`：`change()` 无视优先级，才能在 `ATTACK(3) ↔ READY(0)` 间自由上下切换。
- **新增 `BehaviorState.Kind.READY`**：追加在枚举末尾（不重排已有成员，避免任何已存整数失配），优先级表登记为 0 档，与 `IDLE` 同档、互相可打断。
- 攻击状态不携带 `duration`（=0，不超时）；阶段推进完全由 `AttackComponent` 负责，避免状态模块与攻击计时器双计时。

### 5.2 状态写入权与仲裁

优先级表仍是**唯一**的行为状态仲裁规则，但要求写入方自律：

| 写入方 | 允许写入 | 规则 |
|---|---|---|
| `AttackComponent` | `READY` / `ATTACK` / 退出时 `IDLE` | 使用 `change()`；`LOCK` 全程独占，`CANCEL` 只在生效期独占 |
| 角色移动/跳跃逻辑 | `MOVE` / `JUMP` | 使用 `interrupt()`；身体被独占期间**不发起请求**；`CANCEL` 的前摇/后摇里，只要**移动键按住**就发起请求并打断攻击 |
| 受击/死亡逻辑 | `HIT` / `KNOCKDOWN` / `LAUNCH` | 使用 `interrupt()`；受击方 `HitComponent` 统一发起 |
| 待机 | `IDLE` | 默认回落的**唯一**来源；不允许逐帧主动写 `IDLE` |

> `IDLE` 与 `READY` 同档，若待机逻辑每帧 `interrupt(IDLE)` 会把前摇/后摇立刻清掉。因此规定待机只作为默认回落，不作为主动写入方。

### 5.3 外部打断与退出

`AttackComponent` 订阅 `StateComponent.behavior_changed`：

- 若当前阶段非 `IDLE`，且新状态**不属于** `{READY, ATTACK}` → 判定为外部打断：停表、关命中框、清空输入缓冲、丢弃连段索引，**发射 `attack_interrupted` 且不再写行为状态**（把状态让给打断方，如 `HIT`/`MOVE`）。
- 正常走完最后一个招式的后摇 → 发射 `attack_finished`，并 `change(IDLE)` 交还控制权。

两条退出路径必须显式区分：打断路径**不得**再写 `IDLE`，否则会用待机覆盖受击/倒地。

### 5.4 连段与输入缓冲

1. 缓冲：主攻击按下时置 `_buffered = true` 并记时间戳；有效窗口 `input_buffer_sec`（建议 0.15–0.20s），超时丢弃。
2. 消费：**进入后摇时**立即判定——若 `_buffered` 且存在下一招式 → 同帧进入下一招式前摇（后摇剩余时间被取消）。
3. 最后一招后摇结束仍无有效缓冲 → 退出攻击。
4. 后摇中途按下也进缓冲（等待下一次进入后摇时消费），因此在后摇任意时刻点击都能接上，符合「后摇阶段再次点击攻击进入下一前摇」。
5. 打断时清空缓冲与索引；再次攻击从列表第 0 项开始。
6. 可选（默认关闭）`require_hit_confirm`：只有上一段命中才允许接续，用于重武器。

### 5.5 移动策略（`movement_policy`）

这是本设计里最需要负责人拍板的一项，因为「准备与待机同档」+「完全按优先级表」的直接影响是：

> 移动（优先级 1）永远能打断准备（优先级 0）。若玩家按住方向键攻击，且移动逻辑每帧写 `MOVE`，攻击会在启动当帧被取消。

方案是把「角色是否在攻击期间响应移动输入」做成招式数据：

| 取值 | 行为 | 适用 |
|---|---|---|
| `LOCK` | 攻击全程角色控制器**不发起** `MOVE`/`JUMP` 请求，攻击方接管 `velocity` | 站桩连段 |
| `CANCEL` | 前摇/后摇都是**准备**状态，只要移动按键按住，`MOVE` 立刻打断准备 → 攻击退出；生效期身体仍归攻击 | 可取消的重攻击、冲刺攻击 |

两种取值都**不违反**优先级表：`LOCK` 只是不产生移动意图，仲裁规则未变；`CANCEL` 完全按优先级表执行。

`CANCEL` 的判定只看两件事：**角色此刻是不是准备状态**，以及**玩家此刻是不是按着移动键**。

1. **准备状态 + 移动键按住 → 立即打断**：前摇与后摇都写 `READY`，而 `移动`(1) 压过 `准备`(0)，所以方向键还按着时攻击当场退出，把身体交还给玩家。生效期写的是 `ATTACK`(3)，不在此列。
2. **攻击启动当帧只豁免跳跃**：`跳跃` 是一次性按下而不是按住，攻击键与跳跃键同帧按下时攻击优先；方向键没有这个豁免——玩家按住方向键起手，攻击在起手当帧就被取消。

由此得到一条明确的操作后果：**移动中无法起手**。要出招必须先松开方向键（或让摇杆回到死区）。这是负责人 2026-12-11 拍板的规则——「前摇和后摇都会变成准备状态，如果由移动按键存在，应该立即被打断」。

生效期（`ACTIVE`）无论哪种策略都独占身体：身体归攻击时命中框与角色不会漂开，而且 `ATTACK`(3) 本来就压过 `MOVE`(1)，移动请求会被优先级拒绝。

**当前取值**：全部招式（双拳 3 段、铁剑 3 段、爪击 1 段）都是 `CANCEL`，写在 `data/weapons/moves/*.tres` 与 `config/weapons.json` 两处，两边必须一致。`LOCK` 保留为可选值，实验室可用 `lab policy lock` 临时切换观察。

### 5.6 时间推进与可测试性

- `AttackComponent` 采用与 `StateComponent` 一致的 `advance(delta)` 模型：`@export var auto_advance: bool = true`，无头测试置 `false` 手动推进。
- 阶段计时用 `_elapsed` 累加，不使用 `Timer` 节点，保证固定步长下的确定性（现有 `player_character.gd` 的 `Timer` 方案在多段/取消场景易残留）。
- 前摇时长 = `move.windup_sec × windup_multiplier`；生效与后摇暂不受属性影响。

### 5.7 招式时序

```text
IDLE ──start()──▶ WINDUP(change READY) ──时间到──▶ ACTIVE(change ATTACK, 开框)
                                                      │
                                     时间到 / 多段间隔 ─┤
                                                      ▼
                              RECOVERY(change READY, 关框) ──缓冲有效且非末段──▶ 下一 WINDUP
                                                      │
                                              末段且无缓冲
                                                      ▼
                                          FINISHED(change IDLE) / INTERRUPTED(不写状态)
```

## 6. 武器规格

### 6.1 `WeaponDefinition`（`data/weapons/*.tres`）

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | StringName | 稳定 ID，如 `weapon.sword.iron` |
| `display_name` | String | 玩家可见名称 |
| `attack_moves` | Array[AttackMoveDefinition] | **攻击状态机列表**，索引即连段顺序 |
| `base_damage` | float | 招式伤害系数的基准 |
| `crit_chance` / `crit_damage` | float | 武器自带暴击，与角色属性相加 |
| `special_skills` | Array[StringName] | 特殊技能 ID，指向 `SKILLS.md` 条目 |
| `visual_scene` | PackedScene | 外形与待机/攻击表现（当前用几何占位） |
| `handedness` / `damage_type` / `tags` | — | 供构筑与抗性系统使用 |
| `rarity` / `weight` | — | 局内掉落权重，**待定** |

### 6.1.1 `WeaponInstance`（`scenes/weapons/*.tscn`）

| 字段 | 类型 | 说明 |
|---|---|---|
| `definition` | WeaponDefinition | 该实例代表的武器定义；招式与基础数值都来自它 |
| `visual_scene` | PackedScene | 可选外形节点，作为实例的子节点实例化 |
| `KnockbackComponent` | 子节点 | 武器的击退配置：`multiplier` 缩放冲量、`minimum_impulse` 保底冲量 |

- 武器的击退力度属于**武器数据**：招式只声明基础冲量，实际冲量由实例上的 `KnockbackComponent` 缩放。
- 冲量方向在攻击方结算：招式里的冲量写在攻击者本地空间（x 正方向为攻击者朝向），`AttackComponent` 按自身朝向翻转为世界空间后再交给受击方。受击方不知道攻击者朝哪边。
- 冲量写入受击方的 `KnockbackComponent` 缓冲并按帧衰减；角色控制器读取该缓冲叠加到自身速度上。控制器每帧重写速度，没有缓冲的话位移会在下一帧被抹掉。
- 角色自身的 `KnockbackComponent` 与武器实例上的同名组件是同一类的两个用法：角色侧是被推的缓冲，武器侧是推人的配置。
- `AttackComponent.weapon`（纯定义）与 `AttackComponent.weapon_instance`（实例）二选一，实例优先；现有场景仍只挂定义。

### 6.2 `AttackMoveDefinition`（一个攻击状态机）

| 字段 | 单位 | 说明 |
|---|---|---|
| `id` | — | 招式 ID，用于日志与调试 |
| `windup_sec` / `active_sec` / `recovery_sec` | 秒 | 三段时长 |
| `movement_policy` | 枚举 | 见 5.5 |
| `hitbox_shape` / `hitbox_offset` | 资源 / Vector2 | 判定形状与相对朝向的偏移 |
| `max_targets` | 个 | 0 = 不限 |
| `hit_interval_sec` | 秒 | 0 = 单段；>0 为多段间隔 |
| `damage_multiplier` | 倍率 | 相对武器 `base_damage` |
| `hit_stun_sec` | 秒 | 受击僵直基础时长，最终受目标僵直倍率影响；只对 `forced_behavior = HIT` 生效 |
| `knockback` | Vector2 | 击退向量（攻击者本地空间，x 正方向为攻击者朝向），受目标击退抗性与武器击退配置影响 |
| `forced_behavior` | 枚举 | 命中后强制 HIT / KNOCKBACK / KNOCKDOWN / LAUNCH |
| `effects` | Array[HitEffect] | 施加的技能状态（流血、污垢…） |
| `hit_stop_sec` / `shake_strength` | 秒 / 强度 | 反馈强度，从代码常量迁到数据 |
| `motion` | Vector2 | 招式期间的位移（冲刺攻击、击退自身） |
| `next_move_index` | int | `-1` = 结束；支持非线性连段（轻-轻-重） |
| `vfx_id` / `sfx_id` | 资产 ID | 对齐 `../production/ART_ASSET_CATALOG.md` |

> 每个招式自带 `next_move_index`，因此「列表里的下一个」是可编排的，而不强制顺序索引；默认填 `index + 1`。

### 6.3 外形与攻击方式差异化

- 外形：`visual_scene` 提供可替换节点树（占位用 `Polygon2D` 弧线/刀光），攻击弧的**形状与偏移直接取自 `hitbox_shape`/`hitbox_offset`**，保证视觉与判定同源。
- 攻击方式差异只能通过数据表达（三段时长、多段、击退、`forced_behavior`、`motion`、`movement_policy`），不允许为某把武器写专属分支；确需特殊逻辑时走 `effects`/技能系统扩展。

### 6.4 攻击范围可视化（`AttackRangeVisualizer`）

攻击范围必须可见，否则玩家只看到角色「打空气」，无法预判攻击落点。可视化由独立组件承担，挂在任意带 `AttackComponent` 的角色下，玩家与敌人共用。

| 项 | 规则 |
|---|---|
| 形状 | 取自当前招式的 `hitbox_size`，位置取自 `hitbox_offset` 按攻击者朝向翻转——与攻击框同源，不能另画一套 |
| 前摇 `WINDUP` | 绿色。范围先行预告，此时打不到人 |
| 生效 `ACTIVE` | 红色。攻击框此刻是开的 |
| 后摇 `RECOVERY` | 橙色。招式已定型但已无法命中 |
| 阶段文字 | 角色头顶显示阶段名与该阶段剩余秒数 |
| 显隐 | 三个阶段全程可见；攻击结束或被打断时隐藏 |
| 归属 | 组件自建形状节点（`Polygon2D` + `Line2D` 描边 + `Label`），不依赖场景文件里的节点引用——引擎不解析 `.tscn` 中的节点引用，组件之间靠「按类型找兄弟节点」连接 |

> 颜色与文字是占位表现，不是最终美术；替换为正式攻击特效时仍须保持「视觉与判定同源」。

## 7. 角色规格

| 组件 | 需求项 | 说明 |
|---|---|---|
| `AttributesComponent` | 属性列表 | 持 `CharacterDefinition` 基准值 + 装备修饰，输出最终值与快照 |
| `InputRouter` | 输入模块组件 | 保留现状，新增 `get_attack_pressed()` 等语义封装；不再直接驱动物理 |
| `StateComponent` | 状态模块组件 | 唯一行为状态权威，新增 `READY` |
| `HitComponent` | 击中组件 | 受击入口 + 攻击框装载 |
| `HealthComponent` | 生命 | 从 `PlayerCharacter.current_health` 迁出，统一死亡流程 |
| `AttackComponent` | 攻击状态机执行器 | 按武器招式列表推进 |

- 玩家与敌人**共用**上述组件；差异只体现在 `CharacterDefinition`（数值）、`WeaponDefinition`（招式）、AI 控制器。
- `CharacterDefinition` 包含：`max_health`、`attack_power`、`defense`、`crit_chance/damage`、`move_speed`、`jump_height`、`knockback_resistance`、`stun_resistance`、`base_knockback_sec`、`base_launch_sec`、`base_knockdown_sec`、`tags`。

## 8. 实现状态与迁移

`player_character.gd` 原先用硬编码常量 + `Timer` 实现三段攻击，`side_scroller_demo.gd` 用距离数学做命中判定，`grunt_enemy.gd` 另写一套阶段逻辑——三处都不满足「统一伤害入口」。旧逻辑已全部下线。

| 里程碑 | 内容 | 状态 | 验证 |
|---|---|---|---|
| M1 | 新增 `READY`、`AttributesComponent`/`HealthComponent`、`HitComponent`/`Hurtbox`/`Hitbox`、`AttackComponent` 与多招式武器；玩家改为数据驱动 | 已完成 | 无头测试：阶段推进、状态写入、打断退出、命中结算 |
| M2 | 敌人改用同一套组件与招式数据，删除三段硬编码与距离判定；场景脚本只保留波次/暂停/HUD | 已完成 | 场景集成测试：双方互殴经 Area2D 真实检测路径 |
| M3 | 多招式连段 + 输入缓冲 + 属性快照接入伤害公式 + 前摇/僵直属性生效 | 已完成（手感待人工验证） | 连段无头测试 + 场景可运行 |
| M4 | 第二把武器（不同外形/攻击方式）验证数据化扩展 | 部分完成：现有「铁剑」三段与「爪击」单段，外形仍为几何占位 | 两种招式数据均可加载并驱动 |
| M5 | 击退管线：新增「击退」行为状态、击退/击飞/倒地时长属性、武器实例节点与击退组件 | 已完成 | 无头测试：击退状态、时长缩放、击退位移与衰减 |

### 实现映射

| 内容 | 位置 |
|---|---|
| 行为状态（含「准备」） | `scripts/combat/state/behavior_state.gd` |
| 角色静态数值 | `scripts/combat/character/character_definition.gd`、`data/characters/*.tres` |
| 属性合并与快照生成 | `scripts/combat/character/attributes_component.gd` |
| 命中瞬间的属性列表 | `scripts/combat/character/attribute_snapshot.gd` |
| 生命、死亡、受击无敌 | `scripts/combat/character/health_component.gd` |
| 击中组件（受击入口 + 攻击框） | `scripts/combat/hit/hit_component.gd` |
| 受击框 / 攻击框 | `scripts/combat/hit/hurtbox.gd`、`scripts/combat/hit/hitbox.gd` |
| 命中信息与结果 | `scripts/combat/hit/hit_info.gd`、`hit_outcome.gd`、`hit_effect.gd` |
| 伤害分项 | `scripts/combat/hit/damage_breakdown.gd`（由 `hit_component.gd` 的 `receive_hit()` 填入 `HitOutcome.damage_breakdown`） |
| 碰撞层常量 | `scripts/combat/hit/combat_layers.gd`、`project.godot` 的 `layer_names` |
| 攻击状态机执行器 | `scripts/combat/attack/attack_component.gd` |
| 攻击范围可视化（形状/阶段颜色/阶段文字） | `scripts/combat/attack/attack_range_visualizer.gd` |
| 招式与武器数据 | `scripts/combat/attack/attack_move_definition.gd`、`weapon_definition.gd`、`data/weapons/**` |
| 武器属性的开发期覆盖与热重载 | `scripts/combat/weapon/weapon_config.gd`、`config/weapons.json` |
| 武器实例与击退组件 | `scripts/combat/weapon/weapon_instance.gd`、`knockback_component.gd`、`scenes/weapons/**` |
| 无头测试 | `tests/combat/combat_tests.gd`、`tests/combat/scene_combat_tests.gd`、`tests/combat/attack_range_visualizer_tests.gd`、`tests/combat/movement_cancel_tests.gd`、`tests/lab/combat_lab_tests.gd`、`tests/lab/input_station_tests.gd` |

### 实现约定（与上文设计的差异）

1. **攻击框偏移按「前方为正」编写**，命中时再乘以朝向。数据里写负偏移会与朝向相乘变成反方向。
2. **待机无法打断移动**：`IDLE` 优先级 0 低于 `MOVE` 1，`interrupt(IDLE)` 必然失败。因此角色回到待机必须用 `change(IDLE)`，并且只能在自身拥有 `MOVE`/`JUMP` 状态时执行——高优先级状态（受击、倒地、攻击）必须先被排除。
3. **角色移动只使用 `interrupt()`**：`移动`/`跳跃` 优先级高于 `准备`，因此可以用打断语义表达；只有回到待机是例外（见上一条）。
4. **`forced_behavior` 等枚举字段在 `.tres` 中按整数序列化**，编辑数据文件时必须对照 `BehaviorState.Kind` 的实际取值（`HIT = 4`，`KNOCKBACK = 8`），写错会静默改变受击行为。数据文件默认不写该字段，继承脚本默认值。
5. **攻击组件的信号连接是惰性的**：`_ready()` 与 `start()` 都会调用 `_ensure_connections()`，因此组件即使没有进入场景树也能被测试驱动。
6. **场景文件里的节点引用不会被引擎解析**：把节点路径写进 `.tscn` 的导出属性后，运行时取到的是 `null`（相对写法与场景根相对写法都试过）。组件之间必须按类型找兄弟节点（`_find_sibling`）或在代码里建立关系，不能依赖场景文件里的节点路径。
7. **暴击倍率只作用一次**：`HitInfo.get_damage()` 已经乘过 `crit_multiplier`，`receive_hit()` 里不得再乘第二遍，否则 `crit_damage = 1.5` 会变成 2.25 倍。伤害分项（§4.5）里记录的 `crit_multiplier` 就是这一次乘上的值。
8. **武器属性的开发期覆盖层**：`data/weapons/**/*.tres` 里的 `windup_sec` / `active_sec` / `recovery_sec` / `base_damage` / `hitbox_size` / `knockback` 等是权威默认值；`config/weapons.json` 是开发期的覆盖层，按武器 id 或招式 id 覆盖其中任意字段，改完存盘即热重载（`WeaponConfig` 轮询文件摘要）。覆盖只改内存中的资源实例，不写回 `.tres`；删掉键即恢复数据文件默认值；文件损坏时保留上一次生效的值；未知 id 与不可覆盖字段只告警并跳过。覆盖之所以能立即生效，是因为武器定义是共享资源实例——场景、背包、攻击组件与加载器拿到的是同一个对象。
9. **准备状态下一律看「此刻是不是按着方向」**：`AttackComponent.is_cancellable()` 告诉控制器当前相位是否可被移动请求顶替（`CANCEL` 策略下前摇与后摇为真、生效期为假），`is_locking_movement()` 决定身体归谁（`LOCK` 全程独占，`CANCEL` 只在生效期独占）。角色控制器用 `_track_move_intent()` 跟踪「玩家此刻是否按住方向」（带迟滞，手柄摇杆停在死区附近不会抖出假沿）：只要该标记为真，就发起 `MOVE` 请求打断处于准备状态的攻击。**不区分方向是新按下还是一直按着**——「按住方向穿过生效期」是最常见的操作，那一次按下早在几十帧之前，等上升沿永远等不到，后摇就会完整走完。移动意图取自**原始输入**，不受攻击锁身影响，否则生效期的锁身会被误读成「玩家松手了」。跳跃是一次性按下而非按住，只在攻击起手当帧让位给攻击。

## 9. 测试计划

沿用现有无头测试风格（`tests/`，退出码 0/1）：

```powershell
godot --headless --path . --script res://tests/state/state_module_tests.gd
godot --headless --path . --script res://tests/combat/combat_tests.gd
godot --headless --path . --script res://tests/combat/scene_combat_tests.gd
godot --headless --path . --script res://tests/combat/attack_range_visualizer_tests.gd
godot --headless --path . --script res://tests/combat/movement_cancel_tests.gd
```

已覆盖：

- [x] 前摇写 `READY`、生效写 `ATTACK`、后摇写 `READY`、结束写 `IDLE`。
- [x] 生效阶段 `HIT` 打断 → 攻击退出且不覆盖 `HIT`（打断路径不写 `IDLE`）。
- [x] 前摇 `MOVE`（`CANCEL` 策略）打断 → 攻击退出；`LOCK` 策略下攻击独占身体。
- [x] 真实控制器路径下，前摇/后摇里**按住方向** → 攻击立即退出，且移动状态不被覆盖。
- [x] 生效期的移动请求 → 被优先级拒绝，攻击继续。
- [x] 攻击起手时已经按住方向键 → 攻击在起手当帧即被取消，前摇不会跑起来。
- [x] 生效期按住方向 → 后摇一开始即被打断，身体交还玩家（状态回到 `MOVE`），不等一个不会再来的上升沿。
- [x] 生效期按住方向 → 身体仍被攻击独占，角色不位移，攻击继续走完。
- [x] 没有按住方向 → 后摇照常走完，不被误打断。
- [x] `CANCEL` 下生效期身体被独占、前摇/后摇身体归玩家；`LOCK` 下身体全程归攻击。
- [x] 霸体下 `HIT` 打断失败 → 攻击继续走完。
- [x] 后摇缓冲 → 进入 `next_move_index` 前摇；末段结束 → 退出。
- [x] 缓冲超时 → 不接续。
- [x] 受击前置条件：`HIT` 状态下 `start()` 被拒绝。
- [x] 命中去重：同一目标单段只结算一次；多段按间隔重复结算。
- [x] 多目标：一次挥击产出多份 `HitOutcome`，各自快照。
- [x] 无敌/同阵营/已死亡 → 零伤害但返回有效快照。
- [x] 圣洁目标拒绝流血 → `applied = false` 且伤害仍结算。
- [x] 快照冻结：结算过程中修改目标属性不影响本次结果。
- [x] 攻击框在所有退出路径都被关闭。
- [x] 吸血按造成伤害的百分比回血给攻击方。
- [x] 场景集成：真实 Area2D 检测路径下双方互殴命中、掉血并进入受击状态。
- [x] 击退位移：击退/击飞/倒地写入目标缓冲，受击不位移；缓冲随时间衰减并停止。
- [x] 武器击退配置按倍率缩放冲量，并有保底冲量。
- [x] 攻击范围可视化：形状与招式攻击框同源；前摇绿、生效红、后摇橙；攻击结束或被打断后隐藏；阶段文字随阶段更新；朝向翻转时范围同步翻转；玩家与敌人场景均已接入。

未覆盖（需人工验证）：连段手感、多段攻击的实际节奏、命中停顿的观感、闪避与攻击的交互。

## 10. 已确认决策

| # | 决策 | 结论 |
|---|---|---|
| 1 | 新增 `BehaviorState.Kind.READY`（核心枚举 + 优先级表变更） | **已确认并实现**；追加在枚举末尾，与待机同档 |
| 2 | `movement_policy` 默认值 | **已确认（2026-12-10 修订，2026-12-11 再修订）**：全部招式改为 `CANCEL`；2026-12-11 负责人把打断条件改成「准备状态下只要移动键按住就立即打断」，因此**移动中无法起手**（见 §5.5）。`LOCK` 保留为可选值 |
| 3 | 霸体是否也应使前摇/后摇无法被移动取消 | **已确认**：保持现状（打断一律拒绝），霸体 = 站桩输出 |
| 4 | 闪避是否纳入行为状态（当前不是） | **待定**：闪避目前由玩家脚本的计时器实现，不写行为状态。若要支持「闪避取消攻击」，需新增 `DASH` 行为状态 |
| 5 | `防御` 百分比 → 减伤比例的换算曲线 | **暂定原型值**：`承伤倍率 = 1 / (1 + 防御)`，集中在 `AttributesComponent.get_damage_taken_multiplier()`，正式曲线待平衡确认 |
| 6 | 韧性/poise 是否引入，与`霸体`的关系 | **暂缓**，先用技能状态 `霸体` 表达；快照中预留 `poise` 字段 |
| 7 | 连段是否需要命中确认（`require_hit_confirm`） | **已确认默认关闭**，重武器可按招式开启 |
| 8 | 武器切换/双持规则、特殊技能的触发输入 | **待定**，另行设计 |
| 9 | 「击退」的实现方式 | **已确认**：新增行为状态（与倒地/击飞同档）；击退冲量由武器实例上的击退组件缩放，位移由受击方的击退缓冲承载 |

## 11. 风险

- **行为状态写入冲突**：多组件同时写状态是有状态模块以来最大的回归风险。已通过「写入方自律」与测试固化，但新增组件时必须遵守第 5.2 节的分工表。
- **待机/准备同档**：任何逐帧写 `IDLE` 的旧逻辑都会立刻杀掉攻击。新增角色脚本时不得主动写 `IDLE`，见第 8 节实现约定第 2 条。
- **快照与实时状态不一致**：多段命中期间目标属性变化是预期行为，调用方不得假设快照跨段有效。
- **`change()` 绕过霸体**：攻击控制器若在退出时无条件 `change(IDLE)`，会覆盖受击/倒地；必须区分打断与完成两条路径，已由测试固定。
- **性能**：每帧 `get_overlapping_areas()` 补扫只在攻击框启用首帧执行一次，其余依赖信号，避免高频遍历。
- **枚举序列化**：`.tres` 中的枚举字段是整数，写错不会报错只会改变行为，改动招式数据后必须跑场景集成测试。

## 12. 变更记录

- 初版提案：依据 2026-12-10 需求（击中组件、属性列表、攻击状态机三段、武器招式列表、角色属性与输入组件）编写；属性列表范围按负责人选择「状态属性 + 战斗属性 + 装备修饰」，命中判定采用 Area2D 攻击框/受击框 + 信号，打断仲裁采用完整优先级表，连段采用后摇切换 + 输入缓冲。
- 2026-12-10：负责人确认方案，实现 M1–M3；新增「准备」行为状态、统一伤害入口、命中属性快照、多段连段与数据化武器；玩家与敌人改用同一套组件。
- 2026-12-10：新增「击退」行为状态与击退位移管线、击退/击飞/倒地时长属性、武器实例节点与击退组件。
- 2026-12-10：新增攻击范围可视化组件 `AttackRangeVisualizer`：按招式数据画攻击范围，前摇绿/生效红/后摇橙，角色头顶显示阶段与剩余时间；玩家与敌人的攻击可视统一由该组件驱动，原先各自手写的攻击框/预警绘制逻辑已下线。
- 2026-12-10：新增伤害分项 `DamageBreakdown`（§4.5），由 `receive_hit()` 就地填入 `HitOutcome`；同时修正暴击倍率被重复施加的问题（实现约定第 7 条）。分项的显示端在战斗实验室，见 `../engineering/TEST_SCENES.md`。
- 2026-12-10：修复「移动打不断攻击」：角色控制器不再在攻击期间直接返回，而是在可取消相位发起 `MOVE`/`JUMP` 请求；攻击组件新增 `is_cancellable()`，生效期独占身体，`CANCEL` 的前摇/后摇交还身体。全部招式的 `movement_policy` 由 `LOCK` 改为 `CANCEL`（`config/weapons.json` 与 `data/weapons/moves/*.tres` 两处同时改）。新增 `tests/combat/movement_cancel_tests.gd` 走真实控制器路径回归。
- 2026-12-11：按负责人规则重做移动打断攻击的判定：「前摇和后摇都是准备状态，只要移动键按住就立即被打断」。原实现只认移动意图的**上升沿**（新按下），导致两种漏网：一是方向键从起手前就一直按着时前摇不会断，二是方向键按住穿过生效期后后摇不会断（同一次按下早在几十帧前，等不到上升沿）。改为在准备状态下直接判断「此刻是否按着方向」，移动意图的跟踪从**原始输入**取值并带迟滞。副作用按规则明确写入文档：**移动中无法起手**（§5.5、实现约定第 9 条）。回归断言见 `tests/combat/movement_cancel_tests.gd`（起手即被取消 / 后摇不再跑满 / 生效期仍独占身体）。
