# PC 端 2D 动作肉鸽

项目当前处于仓库规范与工程骨架初始化阶段。玩法目标、Godot 版本与平台参数待项目负责人确认。

## 仓库规范入口

- Agent 开始工作：先读 [`AGENTS.md`](AGENTS.md)，根据任务路由读取 `docs/` 中对应的规范。
- 项目规则与待确认配置：[`docs/PROJECT_DECISIONS.md`](docs/PROJECT_DECISIONS.md)。
- 人类维护者可从 [`docs/engineering/REPOSITORY_STRUCTURE.md`](docs/engineering/REPOSITORY_STRUCTURE.md) 浏览仓库目录约定。
- 美术资源占位与后续替换请维护 [`docs/production/ART_ASSET_CATALOG.md`](docs/production/ART_ASSET_CATALOG.md)；当前美术统一先用几何占位。
- 武器、装备、技能和敌人设计从 [`docs/gameplay/README.md`](docs/gameplay/README.md) 进入，分别维护在对应设计文档中。

## 当前状态

- 游戏实现：尚未初始化。
- Godot 精确版本、渲染器、分辨率、测试框架、CI 和导出平台：待确认。
- 新增项目配置时，应同步更新本文件和决策记录；不要假定未定项已经批准。

## 开始开发前

1. 确认并记录 `docs/PROJECT_DECISIONS.md` 中的关键选项。
2. 安装锁定版本 Godot 并初始化 `project.godot`。
3. 按规范新增最小可运行启动场景和验证流程。
4. 通过任务/PR 管理变更，并提供测试证据。
