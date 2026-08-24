# MySQL my.cnf 调优方案生成与落地

## 能力简介
本技能根据负载画像生成 MySQL 调优方案（innodb_buffer_pool_size / innodb_io_capacity / max_connections / thread_cache_size 等），对动态参数用 SET PERSIST 即时生效、对静态参数落盘 my.cnf（含重启说明），并内置变更前检查清单与回滚方案。本技能仅限低风险参数，可控轻量变更，自包含、单一职责。

## 适用场景
- 实例参数调优
- 容量扩容后参数调整
- 高并发 / 分析型负载适配

## 触发话术
- "这台实例高并发，帮我调一下参数"
- "内存扩到 32G 了，调整下 buffer pool"
- "生成一份 my.cnf 调优方案并落地"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| workload_profile | string | 是 | | 负载画像：oltp_high_concurrency / olap_analytics / mixed / default |

## 输出示例
```
负载画像: oltp_high_concurrency
━━━━━━━━━━━━━━━━━
动态参数(SET PERSIST):
  SET PERSIST max_connections = 800;
  SET PERSIST thread_cache_size = 64;
  SET PERSIST innodb_io_capacity = 2000;
静态参数(落盘my.cnf,需重启):
  innodb_buffer_pool_size = 8G
回滚: SET PERSIST <param>=<原值>; 或恢复 my.cnf.bak 重启
注意: 变更前已备份 my.cnf 并记录原值
```

## 安全边界
- 本技能安全等级为 modify（tags: db-ops），仅限低风险参数，可控轻量变更。
- 变更前有检查清单、记录原值，变更后可回滚；不修改核心破坏性参数。

## 禁用场景
- 不修改核心破坏性参数（sql_mode / 字符集 / 数据目录）
- 不执行 DROP / TRUNCATE
- 不调整复制拓扑

## 版本记录
- v1.0.0（2026-07-24）：新建。按出厂标准化落地，单一职责「my.cnf 调优方案生成与落地」（modify/db-ops），内置变更前检查清单与回滚方案，仅低风险参数。
