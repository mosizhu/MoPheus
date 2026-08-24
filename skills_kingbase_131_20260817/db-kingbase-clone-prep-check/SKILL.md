---
name: "db-kingbase-clone-prep-check"
description: "Kingbase实例克隆前置预检技能（只读）。核心能力：执行克隆可行性只读预检（源/目标版本一致性、pg_basebackup兼容性、磁盘空间余量、WAL归档状态、复制槽检查），并输出克隆参数建议与风险评估。适用场景：克隆实例、新增流复制节点、重建备库前评估。禁用场景：不执行实际克隆操作。"
version: "v1.0.0"
tags:
  - "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
  - name: "database_name"
    type: "string"
    required: false
    default: ""
    desc: "数据库名称（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 实例克隆前置预检

## 1. 技能概述

本技能用于Kingbase数据库实例克隆前的可行性预检，覆盖物理克隆（sys_basebackup）和逻辑克隆（sys_dump）两种方式的预检评估。

## 2. 预检维度

### 2.1 版本一致性检查
```sql
-- 源库版本信息
SELECT version();

-- 编译选项
SELECT name, setting FROM sys_settings
WHERE name IN ('server_version','server_version_num',
               'lc_collate','lc_ctype','server_encoding');

-- 兼容模式检查
SHOW kingbase_compat_type;
```

### 2.2 磁盘空间评估
```sql
-- 数据库总大小
SELECT pg_size_pretty(pg_database_size(current_database())) AS db_size;

-- 各表空间大小
SELECT spcname, pg_size_pretty(pg_tablespace_size(oid)) AS size
FROM sys_tablespace
ORDER BY pg_tablespace_size(oid) DESC;

-- WAL日志大小
SELECT pg_size_pretty(sum(size)) AS wal_size
FROM pg_stat_file('pg_wal')
UNION ALL
SELECT pg_size_pretty(sum(size))
FROM pg_ls_waldir();
```

### 2.3 WAL归档状态检查
```sql
-- 归档状态
SELECT name, setting FROM sys_settings
WHERE name IN ('archive_mode','archive_command','wal_level',
               'max_wal_senders','wal_keep_size','hot_standby');

-- 归档统计
SELECT archived_count, failed_count, last_archived_wal,
       last_archived_time, current_wal_lsn
FROM pg_stat_archiver;

-- WAL生成速率
SELECT wal_segments, pg_size_pretty(wal_bytes) AS wal_size
FROM (
  SELECT count(*) AS wal_segments, sum(size) AS wal_bytes
  FROM pg_ls_waldir()
) t;
```

### 2.4 复制槽检查
```sql
-- 复制槽状态
SELECT slot_name, slot_type, active, restart_lsn,
       pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)) AS retained_wal
FROM sys_replication_slots;

-- 现有流复制节点
SELECT application_name, client_addr, state, sync_state,
       sent_lsn, write_lsn, flush_lsn, replay_lsn
FROM pg_stat_replication;
```

### 2.5 连接性与权限检查
```sql
-- 检查复制权限
SELECT rolname, rolreplication, rolsuper, rolcanlogin
FROM sys_roles
WHERE rolreplication = true OR rolsuper = true;

-- sys_hba.conf复制条目检查
SELECT type, database, user_name, address, auth_method
FROM sys_hba_file_rules
WHERE auth_method IN ('replication','trust','md5','scram-sha-256')
  AND database = 'replication';
```

## 3. 克隆方案建议

### 3.1 sys_basebackup物理克隆（推荐）
```bash
# 前置条件检查通过后执行
sys_basebackup -h source_host -p 54321 -U replication_user \
  -D /data/kingbase/clone_data \
  -Fp -Xs -P -R -C -S clone_slot

# 参数说明:
# -Fp: plain格式
# -Xs: 使用流式WAL传输
# -P: 显示进度
# -R: 写入recovery配置
# -C: 创建复制槽
# -S: 指定复制槽名称
```

### 3.2 sys_dump逻辑克隆
```bash
# 全量导出
sys_dump -h source_host -p 54321 -U postgres \
  -F c -f clone.dump -j 4 \
  --verbose --no-owner --no-privileges

# 恢复
pg_restore -h target_host -p 54321 -U postgres \
  -d clone_db -j 4 \
  --verbose --no-owner --no-privileges \
  clone.dump
```

## 4. 克隆后验证

```sql
-- 数据库大小对比
SELECT pg_size_pretty(pg_database_size(current_database()));

-- 表数量对比
SELECT count(*) AS table_count
FROM information_schema.tables
WHERE table_schema NOT IN ('pg_catalog','information_schema','sys_catalog');

-- 索引数量对比
SELECT count(*) AS index_count
FROM pg_indexes
WHERE schemaname NOT IN ('pg_catalog','information_schema','sys_catalog');
```

## 5. 风险评估

| 风险项 | 评估标准 | 处置方案 |
|--------|----------|----------|
| 版本不一致 | 源/目标大版本不同 | 使用逻辑克隆替代 |
| 磁盘空间不足 | 目标可用 < 源库2倍 | 扩容或清理空间 |
| WAL归档未开启 | archive_mode=off | 开启归档后克隆 |
| 复制槽堆积 | retained_wal > 10GB | 清理旧复制槽 |
| 网络带宽不足 | 源/目标跨网段 | 使用压缩传输 |
