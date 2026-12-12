# Agent 仓库入口

本文件是所有 Agent 开始工作的**必读入口**。规范按主题拆分，按当前任务路由读取；不要每次把全部文档塞进上下文。

## 开始任何任务前

1. 阅读本文件和根目录 `README.md`（若存在）。
2. 阅读 `docs/agent/WORKFLOW.md`，了解任务生命周期、权限边界、风险审批与交付要求。
3. 检查当前分支和工作区状态，保护已有改动；未得到任务授权前，不做超范围修改或不可逆操作。
4. 根据下方路由表读取该任务涉及的规范；如果资料冲突、需求不清、范围扩大或风险升高，暂停并向负责人确认。
5. 任务完成后按 `docs/agent/WORKFLOW.md` 中的交付模板报告实际变更、验证证据、未验证项和风险。
6. 若任务涉及提交，提交前必须阅读 `docs/engineering/GIT_AND_REVIEW.md`，逐项核对分支、提交范围和提交消息；最终报告核对结果。不得因为任务直接要求“提交”而跳过仓库提交规则。

**治理原则：** Agent 承担主要实现工作；人类负责人保留产品决策权、高风险操作授权权与最终验收权。Agent 输出均视为待验证内容。不能假称测试、运行、素材授权或审查已完成。

## 按任务路由

| 任务类型 | 必须读取 | 按需补充 |
|---|---|---|
| 所有任务 | `docs/agent/WORKFLOW.md` | `README.md`、任务单、相关 ADR |
| 新建/重组目录、命名或文件 | `docs/engineering/REPOSITORY_STRUCTURE.md` | `docs/engineering/GODOT_CODE_AND_SCENES.md` |
| GDScript、场景、节点、资源定义 | `docs/engineering/GODOT_CODE_AND_SCENES.md` | `docs/engineering/ARCHITECTURE.md` |
| Run、局外成长、战斗、生成、随机性 | `docs/engineering/ARCHITECTURE.md` | `docs/gameplay/` 下对应规则 |
| 武器、装备、技能、敌人的概念设计/改动/实现 | `docs/gameplay/README.md` 与对应的 `WEAPONS.md`、`EQUIPMENT.md`、`SKILLS.md`、`ENEMIES.md` | `docs/engineering/ARCHITECTURE.md`、`docs/engineering/TESTING_AND_ACCEPTANCE.md`、`docs/production/ART_ASSET_CATALOG.md` |
| 角色状态实例、行为打断与状态优先级、技能状态（霸体/圣洁/污垢/流血）、属性百分比状态 | `docs/gameplay/STATE_MODULE.md` | `docs/engineering/GODOT_CODE_AND_SCENES.md`、`docs/engineering/TESTING_AND_ACCEPTANCE.md` |
| 击中组件、命中属性快照、攻击状态机（前摇/生效/后摇）、武器招式数据、角色组件装配 | `docs/gameplay/HIT_AND_ATTACK.md` | `docs/gameplay/STATE_MODULE.md`、`docs/engineering/ARCHITECTURE.md`、`docs/engineering/TESTING_AND_ACCEPTANCE.md` |
| 背包、槽位、物品拾取、装备与消耗品持有、武器替换 | `docs/gameplay/INVENTORY.md` | `docs/gameplay/EQUIPMENT.md`、`docs/gameplay/WEAPONS.md`、`docs/engineering/ARCHITECTURE.md`、`docs/engineering/SAVE_COMPATIBILITY.md` |
| 角色动画、精灵表切图、外观换装、攻击动画与命中框对齐 | `docs/gameplay/ANIMATION.md` | `docs/production/ART_ASSET_CATALOG.md`、`docs/production/ASSETS_AND_LICENSES.md`、`docs/engineering/GODOT_CODE_AND_SCENES.md` |
| 美术/音频/字体需求、占位几何、替换资产、导入或生成资源 | `docs/production/ART_ASSET_CATALOG.md`、`docs/production/ASSETS_AND_LICENSES.md` | `docs/engineering/REPOSITORY_STRUCTURE.md` |
| 输入模块设计、键鼠/手柄动作映射、设备行为、输入重绑定 | `docs/gameplay/INPUT_MODULE.md`、`docs/engineering/PLATFORM_AND_INPUT.md` | `docs/PROJECT_DECISIONS.md`、`docs/engineering/ARCHITECTURE.md`、相关 ADR |
| 项目级调试模块、工具注册、全局调试HUD/参数/快捷键 | `docs/engineering/DEBUG_MODULE.md`、`docs/engineering/DEBUG_TOOLS.md` | 被调试业务模块的诊断数据契约与 `docs/engineering/TESTING_AND_ACCEPTANCE.md` |
| 测试场景、战斗实验室、工位设计、运行时调参命令 | `docs/engineering/TEST_SCENES.md` | `docs/engineering/DEBUG_MODULE.md`、`docs/gameplay/HIT_AND_ATTACK.md`、`docs/engineering/TESTING_AND_ACCEPTANCE.md` |
| 存档、设置持久化或迁移 | `docs/engineering/SAVE_COMPATIBILITY.md` | `docs/agent/WORKFLOW.md`（高风险审批） |
| Git、分支、PR、合并 | `docs/engineering/GIT_AND_REVIEW.md` | `docs/agent/WORKFLOW.md` |
| 新增/修改测试、修 bug 或做验收 | `docs/engineering/TESTING_AND_ACCEPTANCE.md` | 相关领域规则、任务验收条件 |
| 插件、依赖、Autoload、核心接口 | `docs/engineering/ARCHITECTURE.md` | `docs/agent/WORKFLOW.md`（审批） |
| 重大技术取舍 | `docs/engineering/DECISIONS.md` | `docs/decisions/` 现有记录 |
| 导出、签名、发布 | `docs/agent/WORKFLOW.md`、`docs/engineering/TESTING_AND_ACCEPTANCE.md` | `docs/production/ASSETS_AND_LICENSES.md`、负责人发布清单 |

如果任务同时命中多行，读取所有对应文档。路由表不是授权表：某文档描述允许的做法，不代表当前任务已获准执行。

## 规范文件地图

- `docs/agent/WORKFLOW.md`：Agent 角色、任务流程、权限、风险等级、并行协作、交付模板。
- `docs/engineering/REPOSITORY_STRUCTURE.md`：目录职责、文件命名、项目结构。
- `docs/engineering/GODOT_CODE_AND_SCENES.md`：GDScript、场景、节点、资源定义的约定。
- `docs/engineering/ARCHITECTURE.md`：游戏领域边界、依赖方向、Run/Meta、战斗、随机生成与 Autoload。
- `docs/engineering/PLATFORM_AND_INPUT.md`：InputMap、键鼠/手柄、分辨率和 PC 行为。
- `docs/engineering/SAVE_COMPATIBILITY.md`：存档位置、版本、迁移与安全策略。
- `docs/engineering/GIT_AND_REVIEW.md`：忽略规则、分支、提交、PR 和合并要求。
- `docs/engineering/TESTING_AND_ACCEPTANCE.md`：验证策略、最低门槛和完成定义。
- `docs/engineering/TEST_SCENES.md`：战斗测试场景（实验室）规格——四工位布局、白名单调参命令、伤害分项显示、武器属性配置热重载与实现约定。
- `docs/engineering/DECISIONS.md`：ADR 规则和决策索引。
- `docs/engineering/DEBUG_MODULE.md`、`DEBUG_TOOLS.md`：服务全项目的调试模块设计与通用调试工具规范。
- `docs/production/ART_ASSET_CATALOG.md`：几何占位、美术资产需求清单、稳定资产 ID、精灵表流水线与替换验收记录。
- `docs/production/ASSETS_AND_LICENSES.md`：资产导入、来源、许可、生成资产与 LFS；授权台账见 `docs/production/ASSET_LICENSE_LEDGER.md`。
- `docs/gameplay/README.md`：玩法设计索引、状态和维护原则。
- `docs/gameplay/WEAPONS.md`、`EQUIPMENT.md`、`SKILLS.md`、`ENEMIES.md`：武器、装备、技能、敌人设计台账与条目模板。
- `docs/gameplay/INPUT_MODULE.md`：键鼠/手柄统一输入层设计提案、逻辑动作映射、设备行为和验收标准。
- `docs/gameplay/STATE_MODULE.md`：角色状态实例规格——行为状态打断优先级、技能状态、属性百分比状态与查询接口。
- `docs/gameplay/HIT_AND_ATTACK.md`：击中组件与命中属性快照、攻击状态机（前摇/生效/后摇与连段）、武器招式数据与角色组件装配规格。
- `docs/gameplay/INVENTORY.md`：背包与物品拾取规格——槽位制背包、物品数据层与运行时栈、入库与替换规则、拾取交互、武器替换与双拳回落。
- `docs/gameplay/ANIMATION.md`：角色动画规格——状态到动画映射、攻击动画的相位时钟驱动、武器换装外观、锚点与地面线、精灵表规格。
- 其他 `docs/gameplay/` 文档：随项目迭代添加的战斗、碰撞、生成等玩法规格。

## 规范冲突处理

- `AGENTS.md` 负责入口与路由；主题规范负责细节；具体项目决策以已批准 ADR/项目配置为准。
- 任务说明不能静默覆盖安全、权限与发布审批规则。
- 文档缺失、相互冲突或和现状不符时，先报告证据与建议，不擅自创建隐式新标准。
- 获批修改规范时，同步更新本入口、相互引用和相关路由；避免复制同一条规则到多个文件。

## 项目状态

项目尚未确认的版本、渲染器、分辨率、测试框架、CI 和导出平台列在 `docs/PROJECT_DECISIONS.md`。未确认时，遵循现有工程状态，不要替负责人作产品/平台选择。
