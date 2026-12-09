# 仓库规范总索引

本项目规范按主题拆分，便于 Agent 和维护者按任务读取。**规范细节的唯一真源在 `docs/` 中；不要在本索引复制维护具体规则。**

## Agent 入口

所有 Agent 开始工作先阅读 [`AGENTS.md`](AGENTS.md)，再按任务路由读取相应主题规范。所有任务必读 [`docs/agent/WORKFLOW.md`](docs/agent/WORKFLOW.md)。

## 规范目录

| 主题 | 文档 |
|---|---|
| Agent 工作流、权限、风险、并行协作、交付模板 | [`docs/agent/WORKFLOW.md`](docs/agent/WORKFLOW.md) |
| 仓库目录结构与命名 | [`docs/engineering/REPOSITORY_STRUCTURE.md`](docs/engineering/REPOSITORY_STRUCTURE.md) |
| GDScript、场景、节点与数据资源 | [`docs/engineering/GODOT_CODE_AND_SCENES.md`](docs/engineering/GODOT_CODE_AND_SCENES.md) |
| 服务全项目的调试模块与调试工具原则 | [`docs/engineering/DEBUG_MODULE.md`](docs/engineering/DEBUG_MODULE.md)、[`docs/engineering/DEBUG_TOOLS.md`](docs/engineering/DEBUG_TOOLS.md) |
| Run/Meta、战斗、生成、依赖边界与 Autoload | [`docs/engineering/ARCHITECTURE.md`](docs/engineering/ARCHITECTURE.md) |
| 输入模块玩法设计 | [`docs/gameplay/INPUT_MODULE.md`](docs/gameplay/INPUT_MODULE.md) |
| 输入工程、显示与 PC 平台 | [`docs/engineering/PLATFORM_AND_INPUT.md`](docs/engineering/PLATFORM_AND_INPUT.md) |
| 存档、迁移与兼容 | [`docs/engineering/SAVE_COMPATIBILITY.md`](docs/engineering/SAVE_COMPATIBILITY.md) |
| Git、分支、PR 与审查 | [`docs/engineering/GIT_AND_REVIEW.md`](docs/engineering/GIT_AND_REVIEW.md) |
| 测试、验收与完成定义 | [`docs/engineering/TESTING_AND_ACCEPTANCE.md`](docs/engineering/TESTING_AND_ACCEPTANCE.md) |
| ADR 决策规则 | [`docs/engineering/DECISIONS.md`](docs/engineering/DECISIONS.md) |
| 美术资源几何占位、需求清单与后续替换 | [`docs/production/ART_ASSET_CATALOG.md`](docs/production/ART_ASSET_CATALOG.md) |
| 美术/音频导入、许可、来源和 LFS | [`docs/production/ASSETS_AND_LICENSES.md`](docs/production/ASSETS_AND_LICENSES.md) |
| 项目待确认配置 | [`docs/PROJECT_DECISIONS.md`](docs/PROJECT_DECISIONS.md) |
| 武器、装备、技能、敌人及输入模块设计 | [`docs/gameplay/README.md`](docs/gameplay/README.md) 与分类设计文档 |
| 具体战斗/生成等玩法规格 | `docs/gameplay/` |
| ADR 记录 | [`docs/decisions/`](docs/decisions/README.md) |

## 推荐阅读路径

- **新 Agent / 新维护者**：`AGENTS.md` → `README.md` → `docs/agent/WORKFLOW.md` → 本次任务对应规范。
- **新增功能**：工作流 → 代码/场景 → 架构 → 对应玩法规格 → 测试验收。
- **项目级调试功能**：工作流 → `DEBUG_MODULE.md` / `DEBUG_TOOLS.md` → 对应业务模块诊断契约 → 测试验收。
- **美术音频任务**：工作流 → 仓库结构 → 资产与授权 → 测试验收（若涉及导入/场景）。
- **存档/输入/平台/依赖任务**：工作流 → 对应主题规范 → 风险审批 → 测试验收。

尚未确定的引擎、渲染、分辨率、测试、CI、平台及 Agent 权限策略在 `docs/PROJECT_DECISIONS.md` 中列为待决项；Agent 不得擅自将其视为已批准决定。
