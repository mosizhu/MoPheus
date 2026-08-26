# agents_tidb_5.8.1

TiDB 工单总控智能体集合（v5.8.1）。

## 结构

每个智能体一个子目录，内含 `agent.json`：

```
agents_tidb_5.8.1/
├── README.md
├── <agent-name>/
│   └── agent.json
```

`agent.json` 字段：

| 字段 | 说明 |
|------|------|
| `name` | 智能体名称 |
| `description` | 简短描述 |
| `instructions` | 系统提示词（智能体身份与行为规范） |
| `skills` | 绑定的 skill 名称列表 |
| `env_vars` | 环境变量 |

## 智能体清单（29 个）

### 总控
- TiDB工单总控调度Agent

### 团队 Leader
- db-tidb-analyze-team-leader
- db-tidb-change-team-leader
- db-tidb-query-team-leader

### 分析类（analyze）
- db-tidb-analyze-balance
- db-tidb-analyze-cdc-failure
- db-tidb-analyze-hotkey
- db-tidb-analyze-lock-conflict
- db-tidb-analyze-plan
- db-tidb-analyze-sql-optimize

### 变更类（change）
- db-tidb-change-backup-restore
- db-tidb-change-cdc-task
- db-tidb-change-node
- db-tidb-change-schedule
- db-tidb-change-sql

### 查询/巡检类（query）
- db-tidb-query-backup-check
- db-tidb-query-cdc-monitor
- db-tidb-query-config
- db-tidb-query-ddl-task
- db-tidb-query-index-stat
- db-tidb-query-region-health
- db-tidb-query-session-txn
- db-tidb-query-slow-log
- db-tidb-query-storage-capacity
- db-tidb-query-topology

### 知识咨询类
- db-tidb-analyze-security
- db-tidb-analyze-htap
- db-tidb-analyze-pingkai
- db-tidb-analyze-mysql-diff
