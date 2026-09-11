# Mopheus-Prometheus 告警方案配置集

本仓库是 Mopheus-Prometheus 告警处理方案的**单一事实源**，用于版本控制、跨平台迁移与复用。

## 目录结构

```
alert-config-set/
├── prometheus/
│   ├── rules/          # 告警规则（dm/host/gpu/postgres）
│   └── prometheus.yml  # Prometheus 配置
├── alertmanager/
│   └── alertmanager.yml  # Alertmanager 配置（webhook URL 已脱敏）
├── agents/             # 各智能体指令
├── jobs/               # 各 Job 配置
├── skills/             # prom-alert-handling-* 技能
├── env/
│   ├── env.example.json  # 环境变量模板（占位符，进仓库）
│   └── env.prod.json     # 实际值（.gitignore，不进仓库）
├── db-connections/
│   └── connections.example.json  # DB 连接模板
├── scripts/
│   ├── export.sh       # 从当前环境导出配置（脱敏）
│   └── apply.sh        # 应用到目标平台
└── README.md
```

## 迁移流程

1. **源环境导出**：`./scripts/export.sh`（导出规则/配置/指令/Job/技能，脱敏）
2. **提交仓库**：检查敏感值已脱敏后 `git add` + `git commit` + `git push`
3. **目标端拉取**：clone 仓库
4. **目标端应用**：`./scripts/apply.sh <workspace-export-dir>`
   - 平台对象（agents/jobs/skills/teams）用 `mopheus workspace import`
   - 基础设施配置（规则/alertmanager/prometheus）用脚本部署
   - 环境变量/DB 连接手动配置（环境特定）

## 敏感信息处理

| 项 | 处理 |
|----|------|
| WECOM_WEBHOOK_URL | env/env.prod.json（gitignore） |
| DB 凭据 | db-connections/connections.prod.json（gitignore） |
| webhook token | alertmanager.yml 用占位符，目标端替换 |
| agentId/jobId | 目标端 import 后替换为实际 ID |

## 组件清单

- **智能体**：prom-controller（编排）、prom-wecom-notifier（推送）、prom-archiver（归档）、prom-health-check（健康巡检）、prom-solution-reviewer（方案审核）、DM/Linux/OB/PostgreSQL 诊断（诊断+出方案+执行）
- **Job**：prom-webhook（webhook）、prom-wecom-notifier（webhook）、prom-archive（schedule）、prom-health-check（schedule）
- **技能**：prom-alert-handling-linux/dm/ob/postgres
