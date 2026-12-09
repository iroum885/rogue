# PC 端 2D 动作肉鸽

项目当前处于仓库规范与工程骨架初始化阶段。计划通过 Steam 发售；初始工程采用 Godot 4.7.2，目标操作系统和具体 Steamworks 功能仍待项目负责人确认。

## 仓库规范入口

- Agent 开始工作：先读 [`AGENTS.md`](AGENTS.md)，根据任务路由读取 `docs/` 中对应的规范。
- 项目规则与待确认配置：[`docs/PROJECT_DECISIONS.md`](docs/PROJECT_DECISIONS.md)。
- 人类维护者可从 [`docs/engineering/REPOSITORY_STRUCTURE.md`](docs/engineering/REPOSITORY_STRUCTURE.md) 浏览仓库目录约定。
- 美术资源占位与后续替换请维护 [`docs/production/ART_ASSET_CATALOG.md`](docs/production/ART_ASSET_CATALOG.md)；当前美术统一先用几何占位。
- 武器、装备、技能、敌人和输入模块设计从 [`docs/gameplay/README.md`](docs/gameplay/README.md) 进入，分别维护在对应设计文档中。
- 输入初版键鼠与 Xbox 手柄映射已配置在 Godot 4.7.2 InputMap，并有可运行的几何演示场景；实体手柄测试待做。规格见 [`docs/gameplay/INPUT_MODULE.md`](docs/gameplay/INPUT_MODULE.md)。

## 当前状态

- 工程：Godot 4.7.2 初始工程已建立，当前仅包含输入模块原型/测试场景，不代表完整游戏实现已开始。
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

## 调试工具

项目级调试模块设计见 [`docs/engineering/DEBUG_MODULE.md`](docs/engineering/DEBUG_MODULE.md)，通用工具规则见 [`docs/engineering/DEBUG_TOOLS.md`](docs/engineering/DEBUG_TOOLS.md)。当前输入演示内的 Input Debug HUD 是一个模块级原型，默认关闭，可按 **F3** 切换显示；启动时可用以下命令打开：

```powershell
godot --path . -- --input-debug
```

`--` 后的 `--input-debug` 是传给游戏的用户参数。该命令当前仅控制输入演示 HUD；未来项目级 DebugModule 实现后，按其统一入口规范迁移。PowerShell 可以从仓库根目录执行；个人 Godot 安装路径不得写入仓库文档或脚本。

## 开始开发前

1. 确认并记录 `docs/PROJECT_DECISIONS.md` 中的关键选项。
2. 使用锁定版本 Godot 打开 `project.godot`。
3. 按规范新增最小可运行启动场景和验证流程。
4. 通过任务/PR 管理变更，并提供测试证据。
