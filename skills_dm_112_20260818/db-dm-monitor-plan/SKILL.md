---


name: "db-dm-monitor-plan"
description: "达梦监控平台搭建方案技能。覆盖Prometheus+Grafana部署、dm_exporter配置、仪表盘（QPS/连接数/Buffer命中率/归档空间/主备延迟/慢查询）、告警规则。禁用场景：本技能仅提供监控平台搭建方案，不部署监控组件、不修改数据库配置，不适用于实时监控告警的直接触发与自动处置。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦监控平台搭建方案

## 1. 监控架构设计

### 1.1 架构选型

| 监控方案 | 组件 | 适用场景 | 优势 |
|----------|------|----------|------|
| Prometheus+Grafana | dm_exporter | 自建监控 | 灵活可扩展 |
| DEM平台 | 达梦企业管理器 | 企业级 | 图形化管理 |
| 脚本监控 | Shell+定时任务 | 轻量 | 无额外组件 |
| 混合方案 | DEM+Prometheus | 大型生产 | 互补 |

### 1.2 监控架构

```
达梦实例 → dm_exporter → Prometheus → Grafana仪表盘
                              ↓
                         AlertManager → 告警通知
达梦实例 → DEM平台 → 图形化运维
```

## 2. dm_exporter配置

### 2.1 部署方案

| 组件 | 部署位置 | 端口 | 说明 |
|------|----------|------|------|
| dm_exporter | 数据库服务器 | 9200 | 指标采集 |
| Prometheus | 监控节点 | 9090 | 数据存储 |
| Grafana | 监控节点 | 3000 | 可视化 |
| AlertManager | 监控节点 | 9093 | 告警管理 |
| DEM | 监控节点 | 8080 | 企业管理(可选) |

### 2.2 Prometheus采集配置

```yaml
scrape_configs:
  - job_name: 'dameng'
    scrape_interval: 15s
    static_configs:
      - targets:
        - '10.0.0.1:9200'
        - '10.0.0.2:9200'
    metrics_path: /metrics
```

## 3. 核心监控仪表盘

### 3.1 性能指标仪表盘

| 指标分类 | 指标名称 | 数据来源 | 告警阈值 |
|----------|----------|----------|----------|
| QPS/TPS | dm_qps / dm_tps | v$sysstat | 下降>50% |
| 会话数 | active_sessions | v$sessions | >MAX_SESSIONS×80% |
| 慢查询 | slow_query_count | 慢查询日志 | 突增告警 |
| SQL执行 | sql_execute_count | v$sysstat | - |
| 响应时间 | avg_response_time | v$sysstat | >50ms |

### 3.2 内存与Buffer仪表盘

| 指标分类 | 指标名称 | 数据来源 | 告警阈值 |
|----------|----------|----------|----------|
| 内存使用 | memory_used/total | v$parameter | >85% |
| Buffer命中率 | buffer_hit_ratio | v$bufferpool | <95% |
| Buffer使用 | buffer_used/total | v$bufferpool | >90% |
| 排序区 | sort_area_usage | v$sysstat | - |
| 哈希连接 | hj_buf_usage | v$sysstat | - |

### 3.3 存储与归档仪表盘

| 指标分类 | 指标名称 | 数据来源 | 告警阈值 |
|----------|----------|----------|----------|
| 表空间使用 | tablespace_used | dba_tablespaces | >75% |
| 归档空间 | archive_used | v$archived_log | >80% |
| Redo日志 | redo_log_size | v$rlog | - |
| 数据文件 | datafile_size | dba_data_files | - |
| 临时空间 | temp_used | v$tablespace | >80% |

### 3.4 数据守护仪表盘

| 指标分类 | 指标名称 | 数据来源 | 告警阈值 |
|----------|----------|----------|----------|
| 守护状态 | dw_status | v$dmwatcher | !=ACTIVE |
| MAL链路 | mal_link_status | v$dmmal_info | 断开告警 |
| 主备延迟 | standby_lag | v$rlog | >5s(SYNC) |
| 切换次数 | failover_count | 守护日志 | 突增告警 |
| 同步模式 | sync_mode | v$dmwatcher | 配置不符 |

### 3.5 DSC集群仪表盘

| 指标分类 | 指标名称 | 数据来源 | 告警阈值 |
|----------|----------|----------|----------|
| 节点状态 | dsc_ep_status | v$dsc_ep_info | !=ACTIVE |
| ASM磁盘 | asm_disk_status | v$asm_disk | !=ONLINE |
| 投票盘 | vote_disk_status | v$asm_diskgroup | !=ONLINE |
| 集群心跳 | heartbeat_status | v$dsc_ep_info | 断开告警 |
| 共享存储 | shared_storage_io | v$asm_disk | IOPS异常 |

## 4. 告警规则配置

### 4.1 核心告警规则

| 告警名称 | PromQL表达式 | 级别 | 通知方式 |
|----------|-------------|------|----------|
| 实例宕机 | dm_instance_status != 1 | P0 | 电话+短信 |
| 守护异常 | dm_dw_status != 1 | P0 | 电话+短信 |
| 内存使用高 | dm_memory_used / dm_memory_total > 0.85 | P1 | 短信+IM |
| Buffer命中率低 | dm_buffer_hit_ratio < 0.95 | P1 | IM |
| 表空间使用高 | dm_tablespace_used / dm_tablespace_total > 0.75 | P1 | 短信+IM |
| 归档空间高 | dm_archive_used / dm_archive_total > 0.80 | P1 | 短信+IM |
| 主备延迟 | dm_standby_lag_seconds > 5 | P1 | 短信+IM |
| 会话数高 | dm_active_sessions > 800 | P2 | IM |
| DSC节点异常 | dm_dsc_ep_status != 1 | P0 | 电话+短信 |

### 4.2 告警通知配置

```yaml
route:
  group_by: ['alertname', 'instance']
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 1h
  receiver: 'default'
receivers:
  - name: 'default'
    webhook_configs:
      - url: 'https://im.example.com/alert'
```

## 5. 监控查询参考

### 5.1 SQL查询

```sql
-- QPS/TPS查询
SELECT name, stat_value
FROM v$sysstat
WHERE name IN ('logical_reads','physical_reads',
               'execute_count','transaction_count');

-- 内存使用查询
SELECT name, value/1024/1024 AS value_mb
FROM v$parameter
WHERE name IN ('MEMORY_POOL','BUFFER','MAX_BUFFER');

-- 表空间使用查询
SELECT tablespace_name, 
       round(bytes/1024/1024/1024, 2) AS used_gb
FROM dba_tablespaces;

-- 数据守护状态
SELECT * FROM v$dmwatcher;
SELECT * FROM v$dmmal_info;
```

### 5.2 慢查询监控

```sql
-- 查询慢SQL(需开启慢查询日志)
SELECT * FROM v$long_exec_sqls
ORDER BY exec_time DESC;

-- 查询会话等待
SELECT sid, event, wait_time
FROM v$session_wait
WHERE wait_time > 1000;
```

## 6. DEM平台集成

### 6.1 DEM监控能力

| 功能 | 说明 | 部署要求 |
|------|------|----------|
| 拓扑可视化 | 主备/DSC拓扑 | DEM + Agent |
| 性能监控 | QPS/RT/资源 | DEM + Agent |
| 告警管理 | 多级告警 | DEM平台 |
| 自动化运维 | 自动备份/巡检 | DEM平台 |

## 7. 输出规范

监控方案包含：
1. **架构选型**：Prometheus+Grafana/DEM/混合方案
2. **采集配置**：dm_exporter部署与Prometheus配置
3. **仪表盘规划**：性能/内存/存储/数据守护/DSC五大维度
4. **告警规则**：分级告警阈值与通知方式
5. **DEM集成**：企业管理平台集成方案
