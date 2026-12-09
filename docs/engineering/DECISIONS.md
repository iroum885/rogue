# 技术决策记录（ADR）规范

## 何时记录

以下决策应记录 ADR：Godot 版本/渲染器、核心架构和依赖方向、插件/第三方依赖、存档格式与迁移、随机数/生成方案、输入与分辨率策略、资源管线、CI/导出平台等难以低成本撤销的选择。

局部可轻易撤销且不影响他人的实现细节通常不需要 ADR。

## 文件与状态

- ADR 存放在 `docs/decisions/`。
- 文件命名：`NNNN-short-title.md`，例如 `0001-lock-godot-version.md`。
- 状态建议：`Proposed`、`Accepted`、`Rejected`、`Superseded`。
- 只有负责人确认后才能标记 `Accepted`；被替代的 ADR 保留，并链接到新决策。

## 模板

```markdown
# ADR NNNN: <标题>

- 状态：Proposed
- 日期：YYYY-MM-DD
- 决策人：<负责人>
- 关联任务：<ID/链接>

## 背景 / 问题

## 候选方案

## 决策

## 理由

## 后果与风险

## 验证 / 回滚
```

Agent 发现规范缺失时可以提交 Proposed ADR 或建议，不得自行把提案写成已批准决策。