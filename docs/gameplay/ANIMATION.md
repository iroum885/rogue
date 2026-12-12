# 角色动画规格

本文定义角色外观的驱动方式：谁决定播放哪一段动画、攻击动画的帧如何与命中框对齐、换武器时外观怎么切换、锚点怎么落。

- 实现：`scripts/combat/character/character_animator.gd`、`scripts/combat/character/character_animation_set.gd`
- 切图工具：`tools/build_sprite_sheets.gd`
- 测试：`tests/combat/character_animator_tests.gd`
- 资产清单：[`../production/ART_ASSET_CATALOG.md`](../production/ART_ASSET_CATALOG.md)

## 1. 设计原则

1. **动画组件只观察，不改状态。** 它读取行为状态、攻击组件和背包，决定显示哪一帧；从不写回状态、不触发攻击、不改武器。
2. **攻击动画由相位时钟驱动，不由播放进度驱动。** 击打帧必须与命中框开启的时刻严格对齐，因为前摇会被属性压缩（例如霸体/加速类状态改写前摇倍率）——烘焙好的固定时长动画会与命中框越走越偏，相位驱动不会。
3. **外观是数据，不是代码分支。** 一份 `CharacterAnimationSet` 描述一个外观；新增武器或新皮肤只需要新增一份资源。
4. **没有美术也能跑。** 角色没有精灵时退回几何占位，行为与碰撞完全不变。

## 2. 组件

| 类型 | 文件 | 职责 |
|---|---|---|
| `CharacterAnimator`（`Node`） | `scripts/combat/character/character_animator.gd` | 每帧根据当前状态决定动画与帧；处理锚点、换装 |
| `CharacterAnimationSet`（`Resource`） | `scripts/combat/character/character_animation_set.gd` | 一个外观：`id` / `weapon_id` / `sprite_frames` / 状态映射 / 招式映射 |

场景里的接法（玩家与杂兵一致）：

```text
Character (Node2D)
├── BodyShape (Polygon2D)      # 占位本体；换精灵后 color.a = 0，朝向靠 scale.x 镜像
│   └── Sprite (AnimatedSprite2D)   # 角色帧，作为本体子节点继承镜像与染色
├── CharacterAnimator (Node)
├── StateComponent / AttackComponent / InventoryComponent
└── FacingMarker (玩家) / Eye (杂兵)   # 有精灵时隐藏
```

> `Sprite` 必须是 `BodyShape` 的**子节点**，这样它自动继承本体的 `scale.x` 镜像与 `modulate` 染色。因此隐藏占位本体不能用 `visible = false`（会连带隐藏子节点），只能把 `color.a` 置 0。

### 导出属性

| 属性 | 说明 |
|---|---|
| `sprite_path` | 精灵节点路径（相对动画组件）。**不要**直接导出 `AnimatedSprite2D` 类型的节点引用——`.tscn` 里存 NodePath 时该类型不会被解析 |
| `state_component` / `attack_component` / `inventory` | 可选，缺省时在父节点下按类型查找同级节点 |
| `animation_sets` | 外观列表，顺序无关；按 `weapon_id` 匹配 |

## 3. 状态 → 动画映射

动画组件把行为状态枚举翻译成字符串键，再查当前外观的 `state_animations`：

| 行为状态 | 键 | 玩家动画 | 杂兵动画 |
|---|---|---|---|
| `IDLE` | `idle` | `idle` | `idle` |
| `MOVE` | `move` | `run` | `walk` |
| `JUMP` | `jump` | `jump` | —（回落 `idle`） |
| `ATTACK` | `attack` | 见第 4 节 | 见第 4 节 |
| `HIT` | `hit` | `hit` | `hit` |
| `KNOCKBACK` | `knockback` | `hit` | `hit` |
| `KNOCKDOWN` | `knockdown` | `knockdown` | `knockdown` |
| `LAUNCH` | `launch` | `knockdown` | `knockdown` |

规则：

- 表里没有的状态键回落到 `idle`。
- 外观资源里没有该动画时也回落到 `idle`。
- 非攻击动画按 `AnimatedSprite2D.play()` 播放，且**只在动画名变化时重新播放**——一次性动画（受击、倒地）因此会停在最后一帧，直到状态改变。

## 4. 攻击动画与相位时钟

攻击进行中，动画组件改用「手动置帧」：`sprite.animation = name; sprite.pause(); sprite.frame = idx`。

招式 id → 动画名由外观资源的 `move_animations` 决定：

| 招式 id | 前摇 | 生效 | 后摇 | 动画 | 击打帧 |
|---|---|---|---|---|---|
| `move.fist.jab_left` | 0.08 | 0.06 | 0.16 | `attack_a` | 1 |
| `move.fist.jab_right` | 0.07 | 0.06 | 0.16 | `attack_b` | 1 |
| `move.fist.push_palm` | 0.20 | 0.10 | 0.28 | `attack_c` | 1 |
| `move.sword.slash_1` | 0.14 | 0.09 | 0.20 | `attack_a` | 1 |
| `move.sword.slash_2` | 0.12 | 0.09 | 0.22 | `attack_b` | 1 |
| `move.sword.slash_3` | 0.24 | 0.12 | 0.34 | `attack_c` | 1 |
| `move.grunt.claw` | 0.50 | 0.14 | 0.50 | `claw` | 2 |

（上表为当前 `data/weapons/moves/*.tres` 的默认数值；可用 `config/weapons.json` 热重载覆盖。）

### 4.1 帧区间切分

设动画共 `N` 帧，前摇 `W`、生效 `A`、后摇 `R`（`W` 取 `AttackComponent.get_windup_duration_sec()`，**已包含属性乘数**），`T = W + A + R`：

```text
windup_end  = clamp(round(N × W / T), 1, max(N - 2, 1))
active_end  = clamp(round(N × (W + A) / T), windup_end + 1, max(N - 1, windup_end + 1))
```

- 前摇占 `[0, windup_end]`，生效占 `[windup_end, active_end]`，后摇占 `[active_end, N)`。
- 每个相位**至少 1 帧**：前摇被压缩到极短时也不会把击打帧吞掉。
- 生效期至少 1 帧：击打帧必然落在命中框开启期间。

### 4.2 相位内推进

相位内的帧按该相位的时钟推进：

```text
progress = clamp(elapsed / duration, 0, 0.999)
frame    = start + clamp(floor(count × progress), 0, count - 1)
```

`elapsed` 取 `AttackComponent.get_phase_elapsed_sec()`。因此前摇被压缩时，动画自动跟着变快，而不是继续放慢的前摇。

### 4.3 已知取舍

- 动画帧数固定（每段攻击 4 帧），相位切分是整数帧的近似，长相位（如杂兵 `claw` 前摇 0.5 秒）会有较明显的跳帧感。增加源图帧数可缓解。
- 攻击动画不循环；连段接续由招式数据的后摇窗口决定，与动画本身无关。

## 5. 换装（武器外观）

`CharacterAnimationSet.weapon_id` 指向武器 id：

- 背包发出 `weapon_changed(definition)` 时，动画组件重新按 `weapon_id` 选外观：先找 `weapon_id` 完全匹配的，找不到则用**空 `weapon_id`** 的兜底外观。
- 玩家当前挂了两份外观：`weapon.fist.bare`（双拳）与 `weapon.sword.iron`（持铁剑）。开局空手显示双拳版，拾取铁剑后切到持剑版，丢武器回落双拳。
- 新增武器外观只需：生成新精灵表 → 新建一份 `*_set.tres` → 挂到角色的 `animation_sets`。不改任何动画组件代码。

## 6. 锚点与地面线

- 图集里每一行动画按**该行最低脚底**对齐到统一地面线，保证跨动画、跨武器姿态一致。
- 运行时 `Sprite.centered = false`，`position = (-cell_w / 2, -(cell_h - GROUND_MARGIN))`，角色原点落在脚底。
- `GROUND_MARGIN = 2`，必须与 `tools/build_sprite_sheets.gd` 的同名常量一致，否则脚底会浮空或陷入地面。
- 精灵图集尺寸取**游戏实际尺寸**（玩家 48 px、杂兵 40 px），运行时不再缩放，避免 mipmap 与闪烁。

## 7. 精灵表规格

| 表 | 源图 | 图集 | 单元格 | 动画 |
|---|---|---|---|---|
| 玩家·双拳 | `assets/sprites/characters/player/player_bare_fists.png`（1600×2656，6×10） | `player_bare_fists_atlas.png`（288×288） | 48×48 | `idle`/`run`/`jump`/`dash`/`hit`/`knockdown`/`death`/`attack_a`/`attack_b`/`attack_c` |
| 玩家·铁剑 | `assets/sprites/characters/player/player_iron_sword.png`（1600×2656，6×10） | `player_iron_sword_atlas.png`（288×288） | 48×48 | 同上 |
| 杂兵 | `assets/sprites/characters/enemies/grunt/grunt.png`（2048×2048，6×6） | `grunt_atlas.png`（240×160） | 40×40 | `idle`/`walk`/`hit`/`knockdown`/`death`/`claw` |

- 源图统一**洋红底 + 规则网格 + 细白分隔线**；切图工具按颜色规则抠背景，不依赖生成图上分隔线的实际位置。
- 帧率写在 `SpriteFrames` 里：待机 6 fps、跑步 16 fps、跳跃 10 fps、冲刺 12 fps、受击/倒地 8 fps、死亡 6 fps、攻击 12–16 fps；待机/跑步/行走循环，其余不循环。
- 图集与 `SpriteFrames` 是**生成物**，不手工编辑；改源图后重跑 `tools/build_sprite_sheets.gd`。

## 8. 验收

`tests/combat/character_animator_tests.gd` 覆盖：

- 图集动画名与帧数符合第 7 节；背景已抠净（按 alpha 统计判定）。
- 状态 → 动画映射符合第 3 节。
- 攻击相位帧符合第 4 节：击打帧落在生效期；**前摇被压缩到 90% 后击打帧仍指向同一帧**。
- 武器换装：`weapon_changed` 后切换到对应外观，无匹配时回落到兜底外观。

人工验收：左右镜像朝向正确、攻击击打帧与命中框开启时刻肉眼一致、脚底贴地不浮空、换武器瞬间无跳变。

## 9. 待确认

- **美术风格未定稿**：`PROJECT_DECISIONS.md` 里的像素风尚未确认，本轮按扁平矢量卡通执行。若风格变更，只需换图，动画系统与本规格不变。
- **源图授权已确认**：负责人 2026-12-11 确认生成服务条款允许商业发行与再分发，见 [`../production/ASSET_LICENSE_LEDGER.md`](../production/ASSET_LICENSE_LEDGER.md)；署名与地区披露要求仍待发布前核对。
- **帧数偏少**：每段攻击只有 4 帧，长前摇时跳帧明显。若要改善，需要重新生成更长帧序列的源图（同步改 `tools/build_sprite_sheets.gd` 的 `SHEETS` 清单）。
- **未实现**：招式命中后的「武器脱手」「残影」「命中顿帧」等附加表现；`dash` 动画已备好但当前没有对应状态映射。
