# Kingbase高可用集群状态查询

## 能力简介
本技能用于查询Kingbase高可用集群运行状态。支持流复制状态与角色查询、LSN同步检查、WAL发送/接收状态监控、脑裂检测、归档状态检查，帮助保障集群高可用性。

## 适用场景
- 高可用集群状态监控与巡检
- 流复制拓扑与延迟查询
- 脑裂风险检测
- 故障转移后状态确认

## 触发话术
- "查看Kingbase主备复制状态"
- "检查一下流复制有没有延迟"
- "确认一下集群有没有脑裂风险"
- "查看WAL归档状态"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| ha_type | string | 否 | | HA类型（可选） |

## 输出示例
```
HA状态报告：
  - 实例角色: 主库 (sys_is_in_recovery = false)
  - 流复制连接: 2个备库
    - 192.168.1.11: streaming, 延迟 0 bytes
    - 192.168.1.12: streaming, 延迟 152 bytes
  - WAL归档: archived_count=2048, failed_count=0（正常）
  - 脑裂检测: 无风险（仅本节点为主库）
```

## 安全边界
- 本技能安全等级为 modify，仅执行可控轻量变更
- 不执行故障转移、主从切换等写操作
- 不修改集群或复制配置
- 所有操作可追溯、可审计

## 禁用场景
- 不执行故障转移操作
- 不修改集群配置
- 不启停流复制服务
- 不切换主备角色

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time；删除 §二.4 回滚段中未注释的真实 ALTER SYSTEM SET wal_keep_size/wal_sender_timeout 执行语句（改为 query+说明）、统一 safe_level=query、补本模块。
