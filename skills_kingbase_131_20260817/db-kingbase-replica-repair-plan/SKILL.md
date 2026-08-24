---
name: "db-kingbase-replica-repair-plan"
description: "Kingbase复制中断修复方案生成技能。核心能力：覆盖WAL间隙、复制槽失效、数据分歧等典型中断场景，产出跳过事务、重建备库(sys_basebackup)、复制槽重建步骤与风险评估。适用场景：备库复制因报错中断、需生成WAL间隙填补/备库重建/复制槽修复步骤时触发。禁用场景：不实际执行复制修复、不跳过未知事务、不修改业务数据。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase主库地址（host:port）"
  - name: "standby_host"
    type: "string"
    required: false
    default: ""
    desc: "备库地址（host:port）"
  - name: "error_type"
    type: "string"
    required: false
    default: ""
    desc: "错误类型：wal_gap/slot_invalid/data_diverge/connection_lost"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 复制中断修复方案生成

> 覆盖WAL间隙、复制槽失效、数据分歧等典型中断场景，产出跳过事务、重建备库（sys_basebackup）、复制槽重建步骤与风险评估。仅产出修复方案与命令步骤，不实际执行修复。

---

## 一、复制中断诊断推理框架

```
备库复制中断
        |
    分析错误类型
    /     |     \
  WAL间隙   复制槽失效   数据分歧
  |          |           |
主库WAL被覆盖  槽不活跃    备库数据不一致
  |          |           |
方案A:       方案B:       方案C:
跳过事务     重建复制槽    重建备库
或重建备库   或重建备库    sys_basebackup
  |          |           |
风险评估    风险评估      风险评估
  |          |           |
输出方案+回滚
```

### 1.1 复制中断场景矩阵

| 错误类型 | 典型错误信息 | 根因 | 修复方案 | 风险 |
|----------|-------------|------|----------|------|
| WAL间隙 | `requested WAL segment has already been removed` | 主库WAL被覆盖 | 跳过事务/重建备库 | 中 |
| 复制槽失效 | `slot is inactive` | 槽被删除/不活跃 | 重建复制槽 | 低 |
| 数据分歧 | `data directory was not initialized` | 备库数据不一致 | 重建备库 | 高 |
| 连接断开 | `connection refused` | 网络问题 | 修复网络/重启备库 | 低 |
| LSN不一致 | `recovery point is before ConsistencyPoint` | 恢复点不一致 | 重建备库 | 高 |

---

## 二、前置诊断查询

```sql
-- 主库：检查复制状态
SELECT
    application_name,
    client_addr,
    state,
    sync_state,
    sent_lsn,
    write_lsn,
    flush_lsn,
    replay_lsn,
    sent_lsn - replay_lsn AS lag_bytes
FROM sys_stat_replication;

-- 主库：检查复制槽
SELECT
    slot_name,
    plugin,
    slot_type,
    active,
    restart_lsn,
    wal_status,
    safe_wal_size,
    two_phase
FROM sys_replication_slots;

-- 主库：检查WAL文件
SELECT
    name,
    size,
    modification
FROM sys_ls_dir('sys_wal')
WHERE name ~ '^[0-9A-F]{24}$'
ORDER BY name DESC
LIMIT 10;

-- 备库：检查恢复状态
SELECT
    status,
    timeline_id,
    wal_lsn,
    replay_lsn,
    receiver_pid
FROM sys_wal_receiver;

-- 备库：检查恢复进程
SELECT
    pid,
    status,
    transaction_id,
    guids,
    command,
    location AS replay_lsn,
    time
FROM sys_stat_wal_receiver;

-- 备库：检查最后错误日志
SELECT
    now() AS current_time,
    now() - replay_lsn AS lag_interval
FROM sys_wal_receiver;
```

---

## 三、WAL间隙修复方案

### 3.1 跳过事务方案（低风险场景）

```sql
-- 场景：备库因特定事务冲突无法继续恢复

-- 步骤1：确认冲突事务ID
-- 从备库日志中获取失败的LSN或事务ID

-- 步骤2：在备库配置跳过指定LSN
-- 编辑kingbase.conf或使用ALTER SYSTEM
-- recovery_skip_target_time = '指定时间点'
-- 或
-- recovery_skip_target_lsn = '指定LSN'

-- 步骤3：重启备库恢复
sys_ctl restart -D $KINGBASE_DATA

-- 步骤4：验证复制恢复
SELECT * FROM sys_wal_receiver;
SELECT * FROM sys_stat_replication;

-- 风险：跳过事务可能导致数据不一致，必须评估业务影响
-- 回滚：重建备库（见3.2）
```

### 3.2 重建备库方案（高可靠方案）

```bash
# 方案：使用sys_basebackup重新初始化备库

# 步骤1：停止备库
sys_ctl stop -D $STANDBY_DATA

# 步骤2：备份数据目录（保留配置）
cp -r $STANDBY_DATA $STANDBY_DATA.bak.$(date +%Y%m%d)

# 步骤3：清空数据目录（保留配置文件）
rm -rf $STANDBY_DATA/*
cp $STANDBY_DATA.bak.*/kingbase.conf $STANDBY_DATA/
cp $STANDBY_DATA.bak.*/sys_hba.conf $STANDBY_DATA/

# 步骤4：sys_basebackup重建
sys_basebackup \
    -h {primary_host} -p {primary_port} \
    -U {replication_user} -D $STANDBY_DATA \
    -Fp -Xs -P -R \
    --slot={slot_name}

# 步骤5：启动备库
sys_ctl start -D $STANDBY_DATA

# 步骤6：验证复制状态
# 在主库执行：
# SELECT * FROM sys_stat_replication WHERE application_name = '{standby_name}';
```

---

## 四、复制槽失效修复方案

```sql
-- 场景：复制槽不活跃（slot.active = false）

-- 步骤1：检查复制槽状态
SELECT
    slot_name,
    active,
    restart_lsn,
    wal_status,
    safe_wal_size
FROM sys_replication_slots
WHERE slot_name = '{slot_name}';

-- 步骤2：评估WAL堆积
SELECT
    slot_name,
    sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS retained_bytes,
    wal_status
FROM sys_replication_slots
WHERE slot_name = '{slot_name}';

-- 步骤3：重启备库恢复进程
-- 在备库执行：
sys_ctl restart -D $STANDBY_DATA

-- 步骤4：验证复制槽重新激活
SELECT slot_name, active, restart_lsn
FROM sys_replication_slots
WHERE slot_name = '{slot_name}';

-- 如果复制槽仍然不活跃，删除并重建
SELECT sys_drop_replication_slot('{slot_name}');
SELECT sys_create_physical_replication_slot('{slot_name}');

-- 回滚：重新创建原始复制槽
```

---

## 五、数据分歧修复方案

```sql
-- 场景：备库数据与主库不一致

-- 步骤1：对比主备LSN
-- 主库：
SELECT sys_current_wal_lsn() AS primary_lsn;
-- 备库：
SELECT replay_lsn AS standby_lsn FROM sys_wal_receiver;

-- 步骤2：行数对比（抽样校验）
-- 主库：
SELECT count(*) FROM {schema}.{table};
-- 备库：
SELECT count(*) FROM {schema}.{table};

-- 步骤3：如数据不一致，执行重建备库方案（见3.2）

-- 重建后验证
SELECT
    application_name,
    sent_lsn,
    replay_lsn,
    sent_lsn - replay_lsn AS lag_bytes
FROM sys_stat_replication
WHERE application_name = '{standby_name}';
```

---

## 六、风险评估矩阵

| 修复方案 | 数据一致性风险 | 停服时间 | 复杂度 | 推荐度 |
|----------|----------------|----------|--------|--------|
| 跳过事务 | 高（可能丢数据） | 短 | 低 | 谨慎 |
| 重建复制槽 | 低 | 短 | 低 | 推荐 |
| 重建备库 | 低（全量同步） | 长 | 中 | 推荐 |
| 网络修复 | 无 | 短 | 低 | 优先 |

---

## 七、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-replica-repair-plan:
- "复制中断" / "复制失败" / "replication error"
- "WAL间隙" / "WAL gap" / "requested WAL segment removed"
- "复制槽失效" / "slot inactive" / "复制槽重建"
- "备库重建" / "sys_basebackup" / "备库数据不一致"
```
