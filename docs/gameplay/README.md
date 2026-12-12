# 玩法设计文档索引

本目录管理玩家能感知的玩法内容设计与已批准规则。设计文档是实现与调优的依据；不要只把设定留在聊天或代码注释中。

## 分类入口

- [`INPUT_MODULE.md`](INPUT_MODULE.md)：键鼠与手柄共用的输入层设计、逻辑动作、设备切换、验收标准及输入诊断视图数据需求。项目级调试基础设施不在本目录，见 [`../engineering/DEBUG_MODULE.md`](../engineering/DEBUG_MODULE.md)。
- [`WEAPONS.md`](WEAPONS.md)：武器概念、攻击模式、数值意图、升级联动与实现状态。现有条目：铁剑（可拾取的初始武器）与双拳（空手固有招式，不可拾取）。
- [`EQUIPMENT.md`](EQUIPMENT.md)：装备/被动道具、属性影响、触发条件与组合关系。
- [`SKILLS.md`](SKILLS.md)：主动技能、冷却/资源、操作输入、效果与成长。
- [`ENEMIES.md`](ENEMIES.md)：敌人定位、行为模式、攻击预警、数值目标与掉落。
- [`STATE_MODULE.md`](STATE_MODULE.md)：每个角色的状态实例规格——行为状态打断优先级、技能状态（霸体/圣洁/污垢/流血）、属性状态百分比与三类查询接口。
- [`HIT_AND_ATTACK.md`](HIT_AND_ATTACK.md)：击中组件（受击入口 + 攻击框）、命中属性快照、攻击状态机（前摇/生效/后摇与连段）、武器招式数据与角色组件装配规格。
- [`INVENTORY.md`](INVENTORY.md)：背包与物品拾取设计——槽位制背包、物品数据层与运行时栈、入库与自动替换规则、地面拾取交互、武器替换与双拳回落。
- [`ANIMATION.md`](ANIMATION.md)：角色动画规格——状态到动画的映射、攻击动画的相位时钟驱动（击打帧与命中框对齐）、武器换装外观、锚点与地面线、精灵表规格。

## 维护原则

- 每个设计条目分配稳定 ID；ID 在重命名或换占位美术时不变，建议使用 `weapon.*`、`equipment.*`、`skill.*`、`enemy.*` 前缀。
- 设计状态明确标记 `构思`、`待评审`、`已批准`、`原型中`、`已实现`、`已弃用`。只有负责人确认后才能从待评审进入已批准。
- 未确认的平衡值写为“待定”，可给出原型假设，但不得伪装成最终规格。
- 设计改动关联任务/PR；实现与设计不一致时更新文档或明确记录批准的偏差。
- 仅在完成评审后，将稳定规则视为实现约束；调优时记录目的、变更前后和验证结论。
- 视觉资产需求另见 [`../production/ART_ASSET_CATALOG.md`](../production/ART_ASSET_CATALOG.md)，许可和素材来源遵循 [`../production/ASSETS_AND_LICENSES.md`](../production/ASSETS_AND_LICENSES.md)。
