# Git、分支与审查规范

## 1. 工作区与安全

- 开工前检查分支、工作区状态及未提交改动；保护不属于当前任务的用户变更。
- 不在受保护主分支直接开发；不擅自重写主分支历史或覆盖他人改动。
- 不提交密钥、令牌、个人路径、私人存档、用户数据、未脱敏日志、未授权素材、临时导出物和生成缓存。
- 批量重命名、删除、移动、大范围格式化或历史改写属于需先审批的高风险操作。

## 2. 忽略文件

建议 `.gitignore` 至少包含：

```gitignore
.godot/
.export/
export.cfg
export_presets.cfg
*.tmp
*.bak
.DS_Store
Thumbs.db
```

若团队决定共享 `export_presets.cfg`，检查个人路径、签名密钥或凭据；敏感内容不得入库。Godot UID 元数据（例如 `.gd.uid`）和场景 UID 引用应按项目版本需求入库，不要宽泛忽略所有 `*.uid`。

## 3. 分支与提交

- `main` 保持可运行。
- 分支建议：`feat/<topic>`、`fix/<topic>`、`docs/<topic>`、`refactor/<topic>`、`test/<topic>`。
- 提交格式必须使用 Conventional Commits，并且提交主题必须同时包含**英文和中文**；两种语言应表达同一变更，建议英文在前、中文在后，以 ` / ` 分隔。不能把格式示例视为可选。
- 格式：`<type>(<optional-scope>): <English description> / <中文描述>`。常用 type：`feat`、`fix`、`docs`、`refactor`、`test`、`build`、`ci`、`chore`。示例：`feat(combat): add dash attack / 新增冲刺攻击`、`fix(save): handle missing schema version / 修复存档版本缺失`、`docs: add repository guidelines / 新增仓库规范`。
- 英文描述使用简洁的祈使表达；中文描述准确概括同一范围。类型/作用域保留 Conventional Commits 形式，不翻译。
- 每个提交/PR 聚焦一个主题；提交前检查工作区和完整 diff。
- 提交前必须对照本节检查分支、暂存范围和 Conventional Commit 格式，并在任务交付报告中确认完成；未通过检查不得提交。
- 初始化仓库时，先创建/切换到 `main`，不得把“main 保持可运行”误读为允许直接在 `main` 开发。若项目明确采用单人直推策略，由负责人通过 ADR/配置明确记录例外；该例外不改变提交消息规范。
- 二进制资源入库前确认体积、格式及授权；大资源采用已约定的 Git LFS 或资产管理方案。

## 4. PR 与审查

PR 描述包含目的、玩家/工程价值、改动范围、验收结果、Godot 版本与验证步骤、风险及回滚方式。关键视觉变化附截图/短视频；美术导入变化写明源文件与授权。玩法参数调优尽量与重构、资源重排分开。

所有变更由人类负责人审查；关键系统可增加独立 Agent 审查，但不能替代人类批准。合并前满足 `TESTING_AND_ACCEPTANCE.md` 的门槛。合并后确认主分支仍可导入/运行。
