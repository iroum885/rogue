# 美术资源清单与替换台账

> 本文是项目美术资源的唯一跟踪清单。**界面与特效仍以程序化几何占位表示**；玩家与杂兵已接入首版 AI 生成角色精灵表，状态为 `待验收`（生成完成，未由负责人验收美术效果）。不得把占位形状、配色当作最终美术决策。后续替换时，按资产 ID 更新状态和路径，尽量保持场景/数据引用稳定。
>
> 非占位资产的来源与授权登记在 [`ASSET_LICENSE_LEDGER.md`](ASSET_LICENSE_LEDGER.md)；角色动画规格见 [`../gameplay/ANIMATION.md`](../gameplay/ANIMATION.md)。

## 1. 使用规则

- 每个需要被场景、UI 或玩法数据引用的美术资源都登记一行；包括角色、敌人、武器、道具、环境、图标、特效、Tileset、字体和动画序列。
- 资源 ID 一经使用保持稳定，推荐 `<category>.<concept>.<variant>`，例如 `character.player.default`、`enemy.grunt.slime`、`ui.icon.health`。
- **几何占位**优先用 Godot 原生几何节点/绘制（如 `Polygon2D`、`ColorRect`、`draw_*`），不必为简单形状生成 PNG。确需作为纹理时，使用程序生成或内部制作的简单纯色/几何图形，并明确标为 placeholder。
- 占位形状只表达轮廓、阵营、碰撞/攻击范围或 UI 语义，不代表最终视觉设计；不要把占位配色、比例或细节当作已批准美术决策。
- 表中记录逻辑用途、尺寸/帧规格、当前占位实现、最终需求、使用位置和替换验收条件。
- 由 Agent 新增、生成或下载的非占位资产，在进入项目之前必须先遵循 `ASSETS_AND_LICENSES.md`；无许可信息、来源不明的素材不得入库/发布。
- 状态建议：`占位`、`待制作`、`制作中`、`待验收`、`已替换`、`已弃用`。占位状态永远不等同于最终美术已验收。
- 场景/数据引用中优先使用稳定的资源路径或定义资源；替换时同步更新清单中的路径并验证所有引用与场景。

## 2. 清单字段

许可证详细信息可关联本文件中的“来源/授权”字段；若资产数量增多或需要单独审核，可另建授权台账并从这里链接。

| 字段 | 说明 |
|---|---|
| 资产 ID | 稳定唯一标识，替换美术时不变 |
| 类别 | 角色、敌人、武器、道具、环境、UI、特效、Tileset、字体等 |
| 名称 / 用途 | 玩家/设计者理解的内容和作用 |
| 使用位置 | 场景、数据资源、UI、动画或系统引用；可填写待接入 |
| 当前占位 | 几何形状/颜色/尺寸或节点绘制说明 |
| 最终需求 | 风格、视觉重点、状态/方向、动画内容等，不确定项标待讨论 |
| 规格 | 像素尺寸、帧尺寸/数量/帧率、轴心、图集约束；未知写待定 |
| 当前文件/实现 | 占位节点/脚本/资源路径；尚未实现写“未创建” |
| 最终文件路径 | 计划使用或当前正式资源路径 |
| 状态 | 按上文状态值 |
| 替换验收 | 替换后需要检查的内容（对齐、尺寸、可读性、动画、导入、引用等） |
| 来源/授权 | 最终资产作者、来源、许可证或 `ASSETS_AND_LICENSES.md` 条目 ID；占位可写“项目内程序化占位” |
| 备注 | 依赖、待确认点或关联任务/PR |

## 3. 待制作 / 占位资产清单

| 资产 ID | 类别 | 名称 / 用途 | 使用位置 | 当前占位 | 最终需求 | 规格 | 当前文件/实现 | 最终文件路径 | 状态 | 替换验收 | 来源/授权 | 备注 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `character.player.default` | 角色 | 玩家角色（双拳外观），移动/受击/攻击可读性 | `scenes/characters/player/player_character.tscn` 的 `BodyShape/Sprite`（`AnimatedSprite2D`）+ `CharacterAnimator` 节点 | 换精灵后 `Polygon2D` 本体透明化并隐藏 `FacingMarker`；朝向仍靠本体 `scale.x` 镜像 | 待设计：轮廓、武器表现、受击/闪避反馈；本轮暂按**扁平矢量卡通**执行（`PROJECT_DECISIONS.md` 的像素风未定稿） | 图集 288×288，单元格 48×48；10 个动画：`idle`(4)/`run`(6)/`jump`(4)/`dash`(3)/`hit`(2)/`knockdown`(3)/`death`(2)/`attack_a~c`(各 4)；逐行地面线对齐，运行时锚点落在脚底 | 已创建：`assets/sprites/characters/player/player_bare_fists_atlas.png` + `player_bare_fists_frames.tres` + `player_bare_fists_set.tres` | `assets/sprites/characters/player/` | 待验收 | 左右镜像朝向正确；受击与攻击状态在目标视口下可读；碰撞尺寸不变（30×48）；攻击击打帧与命中框开启时刻对齐 | 台账 `AL-001` / `AL-004`（负责人 2026-12-11 已确认授权） | 源 PNG 5.8 MB，按 Git LFS 入库；风格若变更只换图，动画系统与规格不变 |
| `character.player.sword` | 角色 | 玩家角色（持铁剑外观），同一角色的武器变体 | 同上；由 `CharacterAnimationSet.weapon_id = weapon.sword.iron` 选中，拾取铁剑时切换 | 同上（换精灵后本体透明化） | 同上；剑身轮廓与握持方向待设计 | 图集 288×288，单元格 48×48；动画与 `character.player.default` 一一对应 | 已创建：`assets/sprites/characters/player/player_iron_sword_atlas.png` + `player_iron_sword_frames.tres` + `player_iron_sword_set.tres` | `assets/sprites/characters/player/` | 待验收 | 与双拳版脚底落在同一像素；换装瞬间无跳变；丢武器回落双拳 | 台账 `AL-002` / `AL-004`（负责人 2026-12-11 已确认授权） | 与裸拳版由同一段角色描述生成，因参考图通道不可用存在轻微造型漂移；无匹配武器外观时回落到空 `weapon_id` 的兜底外观 |
| `enemy.grunt.default` | 敌人 | 基础近战敌人 | `scenes/characters/enemies/grunt_enemy.tscn` 的 `BodyShape/Sprite` + `CharacterAnimator` 节点 | 换精灵后 `Polygon2D` 本体透明化并隐藏 `Eye` 节点 | 待设计：与其他敌人的轮廓区分、攻击预警 | 图集 240×160，单元格 40×40；6 个动画：`idle`(4)/`walk`(6)/`hit`(2)/`knockdown`(3)/`death`(2)/`claw`(4)；脚底对齐 | 已创建：`assets/sprites/characters/enemies/grunt/grunt_atlas.png` + `grunt_frames.tres` + `grunt_set.tres` | `assets/sprites/enemies/grunt/` | 待验收 | 玩家能快速区分敌我、攻击状态和威胁方向；与玩家体型区分明显；受击闪白与死亡消散仍可读 | 台账 `AL-003` / `AL-004`（负责人 2026-12-11 已确认授权） | 源 PNG 5.3 MB，按 Git LFS 入库；`claw` 动画的击打帧落在 ACTIVE 期 |
| `combat.projectile.basic` | 特效/投射物 | 基础投射物/远程攻击 | 待接入 | 高对比小圆/菱形 | 待设计：飞行轨迹、命中反馈与阵营区分 | 尺寸/寿命待定 | 未创建 | `assets/vfx/projectiles/` | 占位 | 高密度战斗中清晰可见，不遮挡主体；命中点可辨识 | 项目内程序化占位 |  |
| `environment.room.floor` | 环境 | 房间地面 | 待接入 | 纯色背景或简单网格/几何块 | 待设计：不抢主体注意力，支持房间识别 | 目标视口待定 | 未创建 | `assets/sprites/environment/floors/` | 占位 | 不降低角色、敌人、弹幕和掉落物可读性 | 项目内程序化占位 |  |
| `environment.room.boundary` | 环境 | 墙体/房间边界 | 待接入 | 简单矩形/多边形边界 | 待设计：轮廓、遮挡关系及出口视觉提示 | 待定 | 未创建 | `assets/sprites/environment/rooms/` | 占位 | 边界与碰撞一致，出口/障碍可辨认 | 项目内程序化占位 |  |
| `ui.icon.health` | UI 图标 | 生命值图标/指示 | 待接入 | 圆形/十字等纯色几何符号 | 待设计：符合 UI 图标体系，可缩放辨识 | 像素尺寸待定 | 未创建 | `assets/sprites/ui/icons/` | 占位 | HUD 缩放和不同背景下保持可读 | 项目内程序化占位 |  |
| `ui.icon.currency` | UI 图标 | 局内货币/资源图标 | 待接入 | 菱形/圆形几何符号 | 待设计：与生命、经验等资源语义区分 | 像素尺寸待定 | 未创建 | `assets/sprites/ui/icons/` | 占位 | 玩家能与其他资源图标快速区分 | 项目内程序化占位 |  |
| `ui.panel.equipment` | UI 面板 | 属性菜单面板（查看并丢弃身上装备） | `scenes/ui/menus/equipment_menu.tscn` | Theme 的 `PanelContainer` 样式（深色底 + 描边 + 圆角）+ 命名文字样式（`MenuTitle` / `SectionTitle` / `MenuRow` / `MenuHint`）；面板高度随内容自适应 | 待设计：面板层级、背景质感、分区图标与「丢弃」按钮样式 | 1280×720 视口内居中，宽 700 | 已创建（几何占位） | `assets/sprites/ui/panels/` | 占位 | 打开即暂停；装备名与键位提示清晰可读；不遮挡战斗主体 | 项目内程序化占位 | 美术规格未定，替换时只改样式不改布局 |
| `vfx.hit.basic` | 特效 | 通用受击/命中反馈 | `scripts/combat/feedback/hit_feedback.gd`（玩家与敌人场景各挂一个节点，自动监听自身受击） | 命中火花（`CPUParticles2D` + 程序化圆点纹理）+ 浮空伤害数字（`DamageNumber` 自绘） | 待设计：命中强度、方向和阵营/元素表现 | 时长/帧数待定 | 已创建（几何占位） | `assets/vfx/hit/` | 占位 | 不遮挡战斗主体，命中反馈及时且层级正确 | 项目内程序化占位 | 伤害数字是世界坐标锚定，不跟随角色移动 |
| `ui.theme.game` | UI | 项目界面主题（面板、按钮、进度条与命名文字样式） | `project.godot` 的 `gui/theme/custom`，全项目 `Control` 继承 | 由 `tools/build_ui_theme.gd` 依据 `scripts/ui/ui_palette.gd` 的色板生成的 Theme 资源 | 待设计：最终字体、面板质感、按钮形态与描边风格 | 1280×720 视口内设计 | 已创建（几何占位） | `assets/ui/theme/game_theme.tres` | 占位 | 改色板后重新生成；生成物与色板一致（由 `tests/ui/ui_theme_tests.gd` 校验）；全项目 Control 外观一致 | 项目内程序化占位 | **主题是生成物，不要手工编辑 `.tres`**；改色板后运行生成器 |
| `ui.icon.set` | UI 图标 | 界面图标组（生命 / 货币 / 武器 / 消耗品 / 被动装备 / 通用物品） | `scenes/combat/side_scroller_demo.tscn` 的 HUD；`scenes/ui/menus/equipment_menu.tscn` 运行时生成的物品行 | `scripts/ui/ui_icon.gd` 程序化矢量绘制，随控件缩放，不依赖纹理与过滤设置 | 待设计：统一的图标语言、描边与配色 | 建议 32×32 基准，可缩放 | 已创建（几何占位） | `assets/sprites/ui/icons/` | 占位 | 每个图标语义正确；缩放后不糊；与 HUD 面板配色一致 | 项目内程序化占位 | 图标 id 与本表资产 ID 对应，替换时只改绘制实现 |
| `ui.panel.hud` | UI 面板 | 战斗 HUD 面板（波次与生命条 / 携带栏） | `scenes/combat/side_scroller_demo.tscn` 的 `CanvasLayer/HUD` | Theme 的 `PanelContainer` 样式 + 命名文字样式（`HudTitle` / `HudValue` / `HudHint`）+ 生命条 `ProgressBar` | 待设计：面板外框、血条形态、层级与不遮挡战斗主体的规则 | 1280×720 视口内设计 | 已创建（几何占位） | `assets/sprites/ui/panels/` | 占位 | HUD 不遮挡战斗主体与拾取提示；血条与数字一致 | 项目内程序化占位 | 布局与样式分离：换皮只改 Theme，不动场景布局 |
| `vfx.enemy.dissolve` | 特效 | 敌人死亡消散 | `scenes/characters/enemies/grunt_enemy.gd` 的 `_start_dissolve()` | 身体颜色变暗 + 0.32 秒淡出上浮 | 待设计：消散方式（溶解/破碎/灰烬）与持续时间 | 时长 0.32 秒 | 已创建（几何占位） | `assets/vfx/enemy/` | 占位 | 死亡可读；消散期间尸体不再被击中或攻击 | 项目内程序化占位 | 消散期间敌人仍在场景中，会延后一波清理 |
| `vfx.camera.shake` | 特效 | 命中屏幕震动 | `scenes/combat/side_scroller_demo.tscn` 的 `Camera`（`scripts/combat/feedback/screen_shake.gd`） | 摄像机 `offset` 的衰减随机抖动，强度来自招式数据的 `shake_strength` | 待设计：震动曲线、最大幅度与是否按武器区分 | 最大 offset 20 px，衰减系数 6 | 已创建（几何占位） | `assets/vfx/`（若改为后处理） | 占位 | 强度与招式数据一致；不降低命中可读性 | 项目内程序化占位 | 强度写在 `AttackMoveDefinition.shake_strength`，可用 `config/weapons.json` 调 |
| `weapon.sword.iron` | 武器 | 初始近战武器「铁剑」 | `data/weapons/iron_sword.tres`（`WeaponDefinition`）；外观由 `CharacterAnimationSet.weapon_id` 选择 | 外观**并入角色精灵表** `character.player.sword`（剑烘焙在角色帧里），仍无独立武器节点，`visual_scene` 为空 | 待设计：剑身轮廓、握持方向、三段挥砍的轨迹差异；攻击框与视觉须同源 | 单元格 48×48；三段挥砍分别对应 `attack_a`/`attack_b`/`attack_c` | 已创建（并入角色图集） | `assets/sprites/weapons/sword/`（若改为独立武器节点） | 待验收 | 三段招式分别可读；视觉形状与命中判定一致 | 随 `character.player.sword`（台账 `AL-002`） | **本轮取舍**：不拆独立武器节点。若后续要做「换一把剑就换外观」，需新增按 `weapon_id` 索引的武器外观资源 |
| `weapon.fist.bare` | 武器 | 空手固有招式「双拳」 | `data/weapons/bare_fists.tres` + `scenes/weapons/bare_fists.tscn`；外观由 `CharacterAnimationSet.weapon_id` 选择 | 外观为角色精灵表 `character.player.default`（无持物造型），`visual_scene` 仍为空 | 待设计：左右手出拳的区分（左手/右手/双手推掌三段）、拳头朝向与出拳轨迹；攻击框与视觉须同源 | 单元格 48×48；三段分别对应 `attack_a`/`attack_b`/`attack_c` | 已创建（并入角色图集） | `assets/sprites/weapons/fist/`（若改为独立外观） | 待验收 | 三段能分辨出不同用手；判定形状与命中一致 | 随 `character.player.default`（台账 `AL-001`） | 双拳没有实体外观，最终形态可能是「手臂/拳套」表现而非独立道具 |
| `item.pickup.generic` | 道具 | 通用地面掉落物（武器/被动/消耗品共用） | `scenes/world/pickups/pickup_item.tscn` 的 `Icon` | 22×22 方块 `Polygon2D`，颜色按物品类型区分（武器金/被动蓝/消耗品绿），上方带名称 `Label` | 待设计：掉落物的轮廓语言、类型区分、拾取高亮与被拾取消散表现 | 待定 | 已创建（`scenes/world/pickups/pickup_item.tscn`） | `assets/sprites/items/` | 占位 | 不与角色、敌人、弹幕混淆；地面可读且不抢主体注意力；类型颜色与 HUD 角标一致 | 项目内程序化占位 | 一个场景承担所有类型，最终美术可能拆分为按类型区分的独立掉落物 |
| `item.consumable.herbal_drink` | 道具 | 占位消耗品「草药饮剂」 | `data/items/consumable_herbal_drink.tres` | HUD 角标暂用文字，无图标 | 待设计：瓶身/药剂外观与「恢复类消耗品」语义 | 待定 | 未创建（`icon_scene` 为空） | `assets/sprites/items/consumable/` | 占位 | 与其它消耗品可区分；缩放后仍可辨认 | 项目内程序化占位 | 原型占位物品，数值见 `docs/gameplay/INVENTORY.md` |
| `item.equipment.heavy_belt` | 道具 | 占位被动装备「沉重腰带」 | `data/items/equipment_heavy_belt.tres` | HUD 角标暂用文字，无图标 | 待设计：护甲类被动装备外观与「防御向」语义 | 待定 | 未创建（`icon_scene` 为空） | `assets/sprites/items/equipment/` | 占位 | 与其它被动装备可区分；缩放后仍可辨认 | 项目内程序化占位 | 原型占位物品，防御 +20% 为原型数值 |
| `item.equipment.swift_boots` | 道具 | 占位被动装备「疾行靴」 | `data/items/equipment_swift_boots.tres` | HUD 角标暂用文字，无图标 | 待设计：速度类被动装备外观与「移速向」语义 | 待定 | 未创建（`icon_scene` 为空） | `assets/sprites/items/equipment/` | 占位 | 与其它被动装备可区分；缩放后仍可辨认 | 项目内程序化占位 | 原型占位物品，移速 +10% 为原型数值 |

> 上述行是规划占位，不表示这些场景或资源已实现。新增实际资源后，替换“待接入/未创建”等字段，并关联任务或 PR。

### 3.1 角色精灵表流水线

角色外观走一条固定的「源图 → 图集 → 外观资源」链路，三个环节都可复现：

```text
AI 生成源图（洋红底 + 规则网格 + 白分隔线）
  → tools/build_sprite_sheets.gd
      · 按颜色规则抠除洋红背景与白色分隔线
      · 按 uniform 网格切分单元格
      · 逐行对齐地面线（脚底落在同一像素）
      · 预乘 alpha 面积平均降采样到游戏实际尺寸
  → *_atlas.png + *_frames.tres（SpriteFrames）
  → *_set.tres（CharacterAnimationSet：状态/招式 → 动画）
  → CharacterAnimator → 场景里的 AnimatedSprite2D
```

- 源图的**完整提示词**记录在 [`sprite_source_requests/`](sprite_source_requests/)，来源与授权在 [`ASSET_LICENSE_LEDGER.md`](ASSET_LICENSE_LEDGER.md)。
- 图集、`SpriteFrames` 与 `CharacterAnimationSet` 都是**生成物**，不手工编辑；改源图后重新跑工具。
- 换武器外观只需新增一份 `*_set.tres` 并挂到角色的 `animation_sets`，不改动画组件代码。
- 动画规格（状态映射、攻击相位帧、锚点）见 [`../gameplay/ANIMATION.md`](../gameplay/ANIMATION.md)。

## 4. 替换流程

1. 按稳定资产 ID 找到对应条目；如无条目，先新增清单项。
2. 确认最终素材需求、帧/尺寸规格、使用位置、资产许可与导入设置；有未决产品取舍时先询问负责人。
3. 将正式素材导入约定目录，记录到 `ASSETS_AND_LICENSES.md` 台账；保留源文件和导入设置。
4. 优先替换资源引用，不改变逻辑 ID、碰撞尺寸、动画接口或玩法参数。若需要改变，单独说明并按对应规范审批。
5. 验证相关场景、动画、朝向、锚点/轴心、碰撞/受击范围、像素过滤、分辨率和可读性。
6. 验收通过后将状态改为 `已替换`，填写最终路径、来源/授权、验收结果与关联 PR；旧占位实现仅在确认无引用后再清理。

## 5. 维护约定

- 新增可见资产需求与实现应在同一任务/PR 中更新本表。
- 每次换图/换音不只改文件名；同步清单中的状态、路径、授权和验收信息。
- 废弃条目标为 `已弃用` 并注明替代资产 ID；不直接删除历史行，以便查明场景引用变更。
- 当前阶段不确定的美术风格、调色板和分辨率规格留作待讨论，不由 Agent 擅自定稿。
