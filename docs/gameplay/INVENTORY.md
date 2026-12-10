# 背包与物品拾取设计

> 状态：**原型中**（槽位制背包、地面拾取、武器替换已实现并有自动化测试；属性菜单可查看并丢弃身上的装备；被动装备与消耗品目前只有占位物品，敌人掉落表与随机数服务尚未实现）
> 范围：槽位制背包、物品入库规则、地面拾取交互、武器替换与双拳回落、属性菜单丢弃。
> 最后更新：2026-12-10（负责人问答定稿四个关键岔路，同日完成原型实现；同日追加属性菜单丢弃）。

本文件是背包与拾取的规格来源。与 [`WEAPONS.md`](WEAPONS.md)、[`EQUIPMENT.md`](EQUIPMENT.md)、[`SKILLS.md`](SKILLS.md) 配套使用：武器/装备/技能各自的设计条目在对应文件，本文件只定义「这些东西怎么被玩家拿到、放在哪、怎么用」。

## 1. 设计总则

- 背包是**局内（Run）状态**，随 Run 结束清空；局外只保留解锁与永久升级。
- 背包是**槽位制**，不做拖拽整理；平时全部信息通过 HUD 角标呈现。
- 需要**查看并丢弃**身上装备时打开**属性菜单**（Esc / 手柄 Menu），菜单打开即暂停。
- 拾取是**走近 + 按键**，不做「碰就捡」自动吸取。
- 入库冲突按**同类槽位内替换最旧**处理，被替换的物品掉在地面而不是销毁。
- 物品静态定义用 `Resource`；运行时背包只持有「定义 + 数量」的组合，不在运行时改写共享定义（见 [`../engineering/ARCHITECTURE.md`](../engineering/ARCHITECTURE.md) 领域边界）。

### 1.1 为什么不做网格背包

横板动作肉鸽的注意力预算集中在走位与读招。网格整理是反节奏的：战斗中打开背包整理格子，等于要求玩家在最容易被击杀的时刻做填空题。槽位制把「构筑」的决定权放在**拾取顺序**上，而不是放在背包界面的整理动作上，这与本作「前摇可读、后摇接段」的战斗节奏是同一套语言。

属性菜单沿用同一条线：它是**只读清单 + 丢弃**，没有拖拽、没有排序、没有容量整理。菜单打开时游戏暂停，所以「打开菜单」不会成为战斗中分神的代价；菜单存在的唯一理由是把「丢掉某件装备」这件事做成一个**明确、可预期**的动作，而不是绑在战斗键上造成误触。

## 2. 槽位模型

槽位按类型分区，每类容量固定。

| 槽位类型 | 容量 | 装载内容 | 排序 / 替换依据 |
|---|---|---|---|
| `WEAPON` 武器 | 1 | `WeaponDefinition` | 容量唯一，无「最旧」比较，见 §5.2 |
| `PASSIVE` 被动装备 | 6（待定） | `EquipmentDefinition` | 按获得顺序 FIFO |
| `CONSUMABLE` 消耗品 | 3 格（待定） | `ConsumableDefinition` | 按获得顺序 FIFO，同类可堆叠 |
| 主动技能 | **不占槽位** | 技能定义 | 直接绑定键位 |

主动技能不占背包槽位：技能带冷却与资源占用，把它做成需要占格的物品会让冷却管理变成背包管理负担。技能槽位的具体键位分配属于输入设计，见 [`INPUT_MODULE.md`](INPUT_MODULE.md)。

## 3. 物品数据层

### 3.1 `ItemDefinition`（基类，Resource）

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | `StringName` | 稳定 ID，建议 `item.<concept>.<variant>` |
| `display_name` | `String` | 玩家可见名称 |
| `description` | `String` | 玩家可见说明 |
| `icon_scene` | `PackedScene` | 占位图标场景（物品级） |
| `kind` | `Kind` 枚举 | `WEAPON` / `PASSIVE` / `CONSUMABLE` / `MATERIAL` |
| `stack_max` | `int` | 单格最大堆叠数，`1` 表示不可堆叠 |
| `tags` | `Array[StringName]` | 分类标签，不参与规则判定 |

图标通过 `get_icon_scene()` 取得：基类返回 `null`（HUD 退回占位形状），`WeaponDefinition` 覆写为返回武器的 `visual_scene`，同一份表现既能当世界外观也能当 HUD 图标。

### 3.2 子类

- `WeaponDefinition extends ItemDefinition`：沿用现有字段（`base_damage`、`attack_moves`、`special_skills`、`visual_scene`、`damage_type`），武器招式数据仍由 [`HIT_AND_ATTACK.md`](HIT_AND_ATTACK.md) 定义。
- `EquipmentDefinition extends ItemDefinition`：被动装备，效果通过属性状态 / 技能状态生效（见 [`STATE_MODULE.md`](STATE_MODULE.md)）。
- `ConsumableDefinition extends ItemDefinition`：使用后产生即时效果（治疗、增益）。
- `MaterialDefinition extends ItemDefinition`：材料，暂不实现，先留枚举位。

### 3.3 运行时 `ItemStack`（RefCounted）

- `definition: ItemDefinition`——只读引用，运行时不得改写。
- `count: int`——堆叠数量。
- `acquired_seq: int`——单调递增序号，标记「最旧」。由背包容器分配。

`ARCHITECTURE.md` 要求「运行时实例不得直接改写共享定义」，因此背包存的是 `ItemStack` 而不是被就地修改的 `Resource`。

## 4. 背包容器

`InventoryComponent`（Node）挂在玩家角色上，负责槽位状态与入库决策，不负责 UI 与世界交互。

- `add(definition, count) -> AddResult`：唯一入库入口，返回 `ADDED` / `STACKED` / `REPLACED` / `REJECTED`，`REPLACED` 需附被替换的 `ItemStack`。
- `remove(definition, count) -> bool`：使用或丢弃。
- `use_consumable(slot_index)`：消耗品使用入口。
- `equip_weapon(definition)`：武器槽写入。
- 信号 `inventory_changed`、`weapon_changed`：HUD 角标据此刷新。

容器不直接依赖任何具体物品子类，只依赖 `ItemDefinition` 与 `kind` 枚举，避免核心逻辑反向依赖具体内容（`ARCHITECTURE.md` 依赖方向）。

## 5. 入库与替换规则

### 5.1 通用入库顺序

在**同类槽位**内比较，跨类型不互相挤占：

1. 该类中存在 `stack_max > count` 的可堆叠栈 → 叠加数量，返回 `STACKED`。
2. 该类存在空槽 → 占位，返回 `ADDED`。
3. 该类已满 → 取该类中 `acquired_seq` 最小者替换，返回 `REPLACED` 并附被替换栈。
4. 无任何可用槽位 → 返回 `REJECTED`。

**溢出无损**：一次拾取的数量超过单栈上限时，多出来的部分进入该类的下一个空栈，而不是被丢弃；只有当整类槽位都满了才触发第 3 条替换。

### 5.2 武器槽特例

武器槽容量为 1，因此拾到武器**必然替换**当前武器——这是唯一解，不适用「最旧」比较。替换后当前武器掉地，见 §7。

### 5.3 被替换物品的去向

被替换的物品**不销毁**，转为地面掉落物掉在玩家脚下，玩家可以捡回。这样「自动替换」只改变持有顺序，不会造成不可逆的物品损失。

### 5.4 反馈要求

替换必须在 HUD 上写明关系，例如「铁剑 已替换 旧护符」，否则玩家会以为自己捡到的东西凭空消失。被替换物掉地后仍可拾回。

### 5.5 「最旧」的定义

指 `acquired_seq` 最小者，即**最早获得**的那一件，不是价值最低的那一件。被动装备没有独立的「装备」动作（持有即生效），因此中途替换不会重置计数。

## 6. 拾取交互

1. 敌人死亡或场景布置生成 `PickupItem`（Area2D + 碰撞形状 + 占位图标），落在来源位置。
2. 玩家进入拾取范围 → 显示提示「E 拾取 铁剑」（文案随当前设备显示键位）。
3. 玩家按下拾取键 → 调用 `InventoryComponent.add()`。
4. 成功 → 拾取物消失，HUD 角标刷新，弹出 toast（「拾取 铁剑」/「铁剑 已替换 旧护符」）。
5. 失败（`REJECTED`）→ 提示「背包已满」，**拾取物留在原地**，不消失也不自动丢弃。

拾取物在房间清理时统一移除，避免掉落物堆积。

## 7. 武器替换与双拳回落

- 玩家开局空手，攻击走双拳（`weapon.fist.bare`）。
- 拾取武器 → 立即装备，旧武器作为掉落物掉在原地，可再次拾回。
- 主动丢弃当前武器 → 立即回落双拳。
- 掉落物与拾取物都需要武器的独立占位表现；玩家场景目前没有武器视觉节点（见 [`../production/ART_ASSET_CATALOG.md`](../production/ART_ASSET_CATALOG.md) 中 `weapon.sword.iron` 备注「暂用角色本体的攻击框可视化，无独立外观节点」），实现时需补占位资产。

### 7.1 主动丢弃（属性菜单）

主动丢弃**没有战斗快捷键**，只在属性菜单里做。菜单本身就是防误触的上下文：玩家要先停下来、看清是哪一件装备，再决定丢不丢。

- 入口：`pause` 动作（键鼠 Esc / 手柄 Menu），**打开即暂停**；关闭菜单恢复游戏。
- 菜单内容：武器、被动装备、消耗品三段清单，每件装备一行，行内一个「丢弃」按钮。菜单是只读清单，不提供拖拽、排序或容量整理。
- 菜单自己维护选中行：`ui_up` / `ui_down` 移动（当前行以 `▶` 标记），`ui_accept` 丢弃选中行，「丢弃」按钮同时保留鼠标点击路径。菜单读 Input 单例的动作状态，不消费事件流，这样菜单在 SubViewport 里也能开关（见 [`../engineering/DEBUG_MODULE.md`](../engineering/DEBUG_MODULE.md) 的输入转发规则）。
- 丢弃武器 → 武器槽清空，**立即回落双拳**，武器作为掉落物掉在玩家脚下，可再次拾回。
- 丢弃被动装备 → 被动槽清空，**同步卸掉它的属性修饰**（防御/速度等加成立刻消失），装备掉在脚下可捡回。
- 丢弃消耗品 → 整栈掉在脚下，可捡回。
- 主动丢出的物品标记为 `persistent`：**房间清理时不会被一起扫掉**。玩家是主动把它放在那里的，后续波次不该把它删掉。这与「被替换后掉地的散落物」不同，后者仍按房间清理规则被扫除。
- 丢弃后 HUD 弹 toast（「丢弃 铁剑」），让玩家知道自己丢掉了哪一件。

### 7.2 为什么不用一个丢弃快捷键

把丢弃绑在战斗键旁边，意味着玩家在闪避、连段的间隙里会误触，把手里刚捡到的武器扔掉。菜单方式牺牲了「战斗中随时丢弃」的速度，换来两件事：动作可预期、不会在高压时段误操作。当前原型没有战斗中换装的需求（换装走拾取替换），因此这个取舍成立；如果后续出现「战斗中主动弃械」的设计，再单独评审快捷键方案。

## 8. 掉落来源与随机性

- 敌人死亡掉落：`ENEMIES.md` 中 Grunt 条目的「死亡、掉落、经验/资源奖励」当前写的是「掉落待定」，实现掉落时需补写。
- 场景预置拾取物。
- 掉落表必须使用**可注入的随机数来源**，每局 Run 有种子，便于复现（`ARCHITECTURE.md` 随机性约定）。仓库目前没有统一的随机数服务，属于本项的前置依赖。

## 9. HUD 表现

不做全屏背包面板，所有信息通过 HUD 角标呈现：

| 元素 | 内容 |
|---|---|
| 武器角标 | 当前武器图标（空手显示双拳） |
| 消耗品格 | 3 格：图标 + 数量 + 快捷键提示 |
| 被动装备行 | 6 个只读图标位（无查看详情面板） |
| 拾取提示 | 靠近拾取物时显示物品名 + 键位 |
| toast | 拾取成功 / 替换关系 / 背包已满 / 丢弃某件装备 |
| 属性菜单 | Esc / 手柄 Menu 打开，打开即暂停；分「武器 / 被动装备 / 消耗品」三段列出，每行一个「丢弃」按钮 |

具体角标布局与美术规格待定。

## 10. 局内 / 局外边界

- 背包内容属于 Run 状态，Run 结束（死亡重开或通关）即清空。
- 背包**不进存档**：局外只保存解锁与永久升级，不保存本局物品。当前存档策略见 [`../engineering/SAVE_COMPATIBILITY.md`](../engineering/SAVE_COMPATIBILITY.md)，本项不要求改动存档结构。
- 若后续引入「局外收藏图鉴」或「带出本局的遗物」，属于元进度设计，需要单独评审并可能触发存档结构变更审批。

## 11. 实现映射

| 内容 | 位置 | 状态 |
|---|---|---|
| 物品定义基类与子类 | `scripts/economy/item_definition.gd`、`equipment_definition.gd`、`consumable_definition.gd`、`attribute_modifier_definition.gd` | 已实现 |
| 运行时栈 | `scripts/economy/item_stack.gd` | 已实现 |
| 背包容器 | `scripts/economy/inventory_component.gd` | 已实现 |
| 拾取物与拾取交互 | `scripts/economy/pickup_item.gd`、`pickup_component.gd` + `scenes/world/pickups/pickup_item.tscn` | 已实现 |
| 物品数据 | `data/items/*.tres`（占位消耗品与被动装备各一） | 已实现 |
| 玩家接入 | `scenes/characters/player/player_character.tscn`（`InventoryComponent`、`PickupComponent`）与 `player_character.gd` | 已实现 |
| 演示场景接入 | `scenes/combat/side_scroller_demo.tscn`（`Items` 容器、地面铁剑、HUD 角标） | 已实现 |
| 属性菜单面板 | `scenes/ui/menus/equipment_menu.tscn`、`scripts/ui/equipment_menu.gd` | 已实现 |
| 按栈取出装备 | `InventoryComponent.remove_stack()`（被动装备同步卸属性修饰） | 已实现 |
| 主动丢弃落地 | `PickupComponent.drop_stack()`（`persistent` 标记不被房间清理扫掉） | 已实现 |
| 武器定义基类调整 | `scripts/combat/attack/weapon_definition.gd` 改为继承 `ItemDefinition` | 已实现 |
| 碰撞层 | `CombatLayers.PICKUP`（`1 << 5`）+ `project.godot` 的 `layer_6="pickup"` | 已实现 |
| 输入动作 | `pickup`、`use_item_1`、`use_item_2`、`use_item_3` | 已实现 |
| 属性菜单开关键 | 复用既有 `pause` 动作（键鼠 Esc / 手柄 Menu），**未新增输入动作** | 已实现 |
| 掉落表 | 敌人掉落数据与随机数服务 | 未实现 |

目录选择依据 `REPOSITORY_STRUCTURE.md`：`scripts/economy/` 与 `data/items/` 已在规范骨架中预留给背包与经济类内容。

### 11.1 验证方式

```powershell
godot --headless --path . --script res://tests/economy/inventory_tests.gd
godot --headless --path . --script res://tests/economy/scene_pickup_tests.gd
godot --headless --path . --script res://tests/ui/equipment_menu_tests.gd
godot --headless --path . --script res://tests/ui/demo_pause_tests.gd
godot --headless --path . --script res://tests/ui/shell_menu_tests.gd
```

- `inventory_tests.gd`：44 项断言，覆盖入库顺序、武器替换、被动修饰的施加与释放、堆叠与溢出、满槽替换最旧、消耗品使用与不浪费、`clear()` 重置、占位数据加载。
- `scene_pickup_tests.gd`：18 项断言，走真实 Area2D 检测路径，覆盖「靠近发现 → 拾取入包 → 攻击组件跟随 → 提示条清除 → 旧武器掉地 → 替换关系上报 → 丢武器回落双拳」。
- `equipment_menu_tests.gd`：29 项断言，用真实动作驱动菜单，覆盖「Esc 打开 / 关闭 / 打开即暂停 → 菜单列出武器 → 确认丢弃后回落双拳 → 掉落物落地且不被房间清理扫掉 → 可再次拾回 → 选中行移动后丢的是被动而不是武器 → 鼠标点击路径同样生效」。
- `demo_pause_tests.gd`：9 项断言，在演示场景里覆盖「属性菜单取代旧的暂停遮罩 → 打开后敌人不再移动 → 关闭后敌人恢复移动」。
- `shell_menu_tests.gd`：8 项断言，在**真实外壳结构**（游戏内容位于 SubViewport）里覆盖「菜单可开可关 → 暂停中仍能确认丢弃 → 丢弃物落在游戏世界里 → 关闭后恢复运行」。

## 12. 验收条件

原型实现完成后应满足：

- [x] 开局空手，攻击走双拳招式（[`WEAPONS.md`](WEAPONS.md) 中双拳的三段判定框）。
- [x] 走近地面武器出现拾取提示，按键后立即装备，攻击判定切换为该武器招式。
- [x] 手中武器被替换后，旧武器掉地且可再次拾回。
- [x] 主动丢弃当前武器后立即回落双拳。
- [x] 属性菜单（Esc / 手柄 Menu）可打开并暂停游戏，菜单内可丢弃武器、被动装备与消耗品。
- [x] 属性菜单在 SubViewport 外壳结构中同样可开可关、可确认丢弃（不会把游戏卡在暂停里）。
- [x] 主动丢弃的装备掉在脚下可再次拾回，且不会被房间清理扫掉。
- [x] 拾取消耗品后 HUD 数量增加，使用后数量减 1，耗尽后不可再用。
- [x] 被动装备槽满时再拾取一个被动装备，最旧的一件掉地，HUD 提示替换关系。
- [x] 背包无可用槽位时提示「背包已满」，物品留在原地不消失。
- [x] 房间清理时地面掉落物被移除。
- [x] Run 结束（死亡重开）后背包回到空槽 + 双拳状态。
- [x] 键鼠与手柄都能完成拾取，且手柄不与跳跃键冲突。
- [ ] 键鼠以外设备的手柄消耗品快捷键。
- [ ] 敌人死亡掉落与掉落表。

## 13. 待定项

| 项 | 说明 | 状态 |
|---|---|---|
| 被动装备槽数量 | 建议 6 | 待定（原型用 6） |
| 消耗品格数量与堆叠上限 | 建议 3 格、每格 5 | 待定（原型用 3 格 / 5） |
| 拾取键位方案 | 已定：新增独立 `pickup` 动作，键鼠 **E**、手柄 **Y**（`JoypadButton` 3）。不复用 `interact`，避免与「倒下后重开」共用语义；手柄侧避开已被攻击占用的 X 键 | 已定 |
| 丢弃入口 | 已定：属性菜单（Esc / 手柄 Menu），打开即暂停；不设战斗快捷键 | 已定 |
| 属性菜单视觉规格 | 当前是几何占位（ColorRect 面板 + 文字行 + 系统按钮），美术规格未定 | 待定 |
| 消耗品手柄快捷键 | 键鼠 1/2/3 已接入；手柄侧快捷使用尚未绑定 | 待定 |
| 掉落物占位资产 | 已登记 `item.pickup.*`（见 `ART_ASSET_CATALOG`），当前为几何占位 | 已接入 |
| 敌人掉落表 | Grunt 掉落规则仍为待定，原型只有场景预置掉落物 | 待定 |
| 随机数服务 | 掉落表的前置依赖，仓库暂无 | 待建 |
| HUD 角标布局 | 已在演示场景给出临时位置，美术规格未定 | 待定 |
| 消耗品内容 | `EQUIPMENT.md` 当前没有已批准装备，原型只有占位物品 | 待定 |

## 14. 已确认决策记录

| 日期 | 决策 | 结论 |
|---|---|---|
| 2026-12-10 | 背包形态 | 槽位制（武器 1 + 被动 + 消耗品），HUD 直接使用，不做全屏面板 |
| 2026-12-10 | 拾取交互 | 走近 + 按键拾取，不做接触自动拾取 |
| 2026-12-10 | 背包面板 | 不做可打开的面板，全部信息走 HUD 角标 |
| 2026-12-10 | 槽位冲突 | 自动替换同类中最旧的槽位；被替换物品掉地保留，不销毁 |
| 2026-12-10 | 武器替换 | 拾取武器立即替换，旧武器掉地可捡回；空手回落双拳（沿用 `WEAPONS.md` 既有规则） |
| 2026-12-10 | 拾取键位 | 新增独立 `pickup` 动作：键鼠 E、手柄 Y（`JoypadButton` 3）；不复用 `interact`，避免与「倒下后重开」语义重叠 |
| 2026-12-10 | 丢弃入口 | 做成属性菜单面板，在菜单里选中身上的装备丢弃；键鼠 Esc / 手柄 Menu 打开，打开即暂停；不做战斗快捷键丢弃 |
| 2026-12-10 | 主动丢弃结果 | 丢弃物掉在脚下，可再次拾回；主动丢弃的装备不被房间清理扫掉（`persistent`），与「被替换掉地」的散落物区分 |

未列入本表的内容属于本文件的规格推导，不是负责人已批准的决定。
