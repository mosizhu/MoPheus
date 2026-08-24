---
name: "db-kingbase-version-upgrade-plan"
description: "Kingbase版本升级与迁移策略顾问技能。覆盖V8R6→V9升级评估、前置兼容性检查清单、sys_upgrade升级工具使用指南、Oracle兼容模式迁移、回滚预案与执行runbook。适用场景：日常运维与故障排查中对应场景的查询/分析与方案输出。禁用场景：仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据"
version: "v1.0.0"
tags:
  - "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标Kingbase实例地址"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---

# Kingbase 版本升级与迁移策略

## 一、升级路径矩阵

| 当前版本 | 目标版本 | 支持路径 | 说明 |
|---------|---------|---------|------|
| V8R6C5 | V8R6C6 | 小版本原地升级 | 安装补丁包 |
| V8R6 | V9 | 大版本升级 | sys_upgrade或逻辑导出导入 |
| V8R3 | V8R6 | 跨小版本升级 | 需先升级到V8R4/5 |
| V8R2 | V9 | 跨大版本 | 需逐版本升级或逻辑迁移 |
| Oracle → Kingbase | V8R6/V9 | 异构迁移 | 使用KCSQL/KDTS工具 |

## 二、升级方式对比

| 方式 | 停机时间 | 风险 | 回滚难度 | 适用场景 |
|------|---------|------|---------|---------|
| 原地补丁升级(CU) | 5-15min | 低 | 较易 | 小版本/CU升级 |
| sys_upgrade大版本升级 | 30-120min | 中 | 需备份回滚 | 大版本升级推荐 |
| 逻辑导出导入(sys_dump) | 1-数小时 | 低 | 容易 | 跨架构/小数据量 |
| 流复制滚动升级 | 接近零停机 | 低 | 容易 | 主备环境 |
| 物理备份恢复迁移 | 30-60min | 中 | 容易 | 新环境迁移 |

## 三、前置兼容性检查

### 3.1 版本与配置信息采集

```sql
-- 采集版本信息
SELECT version();
SHOW server_version;
SHOW server_encoding;
SHOW lc_collate;

-- 查看兼容模式
SHOW enable_oracle_compatible;
SHOW ora_input_emptystr_isnull;

-- 查看已安装扩展
SELECT extname, extversion, nspname AS schema
FROM sys_extension e
JOIN sys_namespace n ON e.extnamespace = n.oid
ORDER BY extname;

-- 查看数据库列表与编码
SELECT datname, encoding, datcollate, datctype
FROM sys_database
ORDER BY datname;
```

### 3.2 关键兼容性检查项

```sql
-- 1. 检查废弃参数
SELECT name, setting, source
FROM sys_settings
WHERE name IN ('deprecated_param1', 'deprecated_param2')
  AND source != 'default';

-- 2. 检查自定义数据类型
SELECT n.nspname AS schema,
       t.typname AS type_name,
       t.typtype AS type_kind,
       format_type(t.oid, NULL) AS type_format
FROM sys_type t
JOIN sys_namespace n ON t.typnamespace = n.oid
WHERE n.nspname NOT IN ('sys_catalog', 'information_schema', 'sys_toast')
  AND t.typtype IN ('c', 'd', 'e')
ORDER BY n.nspname, t.typname;

-- 3. 检查存储过程/函数
SELECT n.nspname AS schema,
       p.proname AS routine_name,
       l.lanname AS language,
       p.prokind AS routine_kind
FROM sys_proc p
JOIN sys_namespace n ON p.pronamespace = n.oid
JOIN sys_language l ON p.prolang = l.oid
WHERE n.nspname NOT IN ('sys_catalog', 'information_schema')
  AND l.lanname IN ('plsql', 'c', 'internal')
ORDER BY n.nspname, p.proname;

-- 4. 检查触发器
SELECT n.nspname AS schema,
       c.relname AS table_name,
       t.tgname AS trigger_name,
       t.tgtype
FROM sys_trigger t
JOIN sys_class c ON t.tgrelid = c.oid
JOIN sys_namespace n ON c.relnamespace = n.oid
WHERE n.nspname NOT IN ('sys_catalog', 'information_schema')
  AND NOT t.tgisinternal
ORDER BY n.nspname, c.relname, t.tgname;

-- 5. 检查外部数据包装器
SELECT fdwname, fdwowner::regrole, fdwhandler, fdwvalidator
FROM sys_foreign_data_wrapper
WHERE fdwname != 'file_fdw';

-- 6. 检查复制槽
SELECT slot_name, plugin, slot_type, active, restart_lsn
FROM sys_replication_slots;
```

## 四、sys_upgrade 升级方案

### 4.1 升级流程

```
1. 安装新版本Kingbase（不影响旧版本运行）
2. 执行前置兼容性检查
3. 全量备份（物理备份sys_basebackup）
4. 停止旧实例写入（或停止实例）
5. 执行sys_upgrade --check（一致性检查）
6. 执行sys_upgrade升级
7. 启动新实例
8. 验证数据完整性
9. 更新统计信息
10. 应用连接切换
```

### 4.2 sys_upgrade 执行命令

```bash
# 前置检查（不实际执行升级）
su - kingbase
/opt/kingbase/v9/Server/bin/sys_upgrade \
  --old-bindir /opt/kingbase/v8r6/Server/bin \
  --new-bindir /opt/kingbase/v9/Server/bin \
  --old-datadir /data/kingbase/v8r6/data \
  --new-datadir /data/kingbase/v9/data \
  --check

# 执行升级（停机时间约30-120分钟）
/opt/kingbase/v9/Server/bin/sys_upgrade \
  --old-bindir /opt/kingbase/v8r6/Server/bin \
  --new-bindir /opt/kingbase/v9/Server/bin \
  --old-datadir /data/kingbase/v8r6/data \
  --new-datadir /data/kingbase/v9/data \
  --link \
  --jobs 4

# 升级后启动新实例
/opt/kingbase/v9/Server/bin/sys_ctl -D /data/kingbase/v9/data start

# 执行统计信息更新
/opt/kingbase/v9/Server/bin/vacuumdb --all --analyze-in-stages
```

### 4.3 --link 模式说明

| 模式 | 说明 | 停机时间 | 磁盘需求 | 风险 |
|------|------|---------|---------|------|
| 默认（拷贝） | 复制数据文件 | 长 | 新旧数据目录空间 | 低 |
| --link（硬链接） | 创建硬链接而非拷贝 | 短 | 仅新目录少量空间 | 中（不可回滚到旧版） |

## 五、流复制滚动升级方案

```bash
# 步骤1：升级备库（逐个）
# 1) 停止备库
sys_ctl -D /data/kingbase/standby stop

# 2) sys_upgrade升级备库（使用--link模式，配合rsync）
sys_upgrade \
  --old-bindir /opt/kingbase/v8r6/Server/bin \
  --new-bindir /opt/kingbase/v9/Server/bin \
  --old-datadir /data/kingbase/standby_old \
  --new-datadir /data/kingbase/standby_new \
  --link \
  --jobs 4

# 3) 启动新版本备库
/opt/kingbase/v9/Server/bin/sys_ctl -D /data/kingbase/standby_new start

# 步骤2：故障转移到新版本备库
# 1) 停止旧版本主库
sys_ctl -D /data/kingbase/primary stop
# 2) 提升新版本备库为主库
/opt/kingbase/v9/Server/bin/sys_ctl -D /data/kingbase/standby_new promote

# 步骤3：升级旧版本主库（现为孤立节点）
# 使用rsync从新主库同步，或sys_upgrade升级后重新加入流复制
```

## 六、Oracle兼容模式迁移注意事项

```sql
-- V8R6→V9 Oracle兼容性变化检查
-- 1. 检查Oracle兼容参数
SHOW enable_oracle_compatible;
SHOW ora_input_emptystr_isnull;
SHOW nls_date_format;
SHOW nls_timestamp_format;

-- 2. 检查PL/SQL对象
SELECT n.nspname, p.proname, l.lanname
FROM sys_proc p
JOIN sys_namespace n ON p.pronamespace = n.oid
JOIN sys_language l ON p.prolang = l.oid
WHERE l.lanname = 'plsql'
  AND n.nspname NOT IN ('sys_catalog', 'information_schema');

-- 3. 检查Oracle兼容数据类型使用
SELECT n.nspname AS schema,
       c.relname AS table_name,
       a.attname AS column_name,
       format_type(a.atttypid, a.atttypmod) AS data_type
FROM sys_attribute a
JOIN sys_class c ON a.attrelid = c.oid
JOIN sys_namespace n ON c.relnamespace = n.oid
WHERE a.attnum > 0
  AND format_type(a.atttypid, a.atttypmod) LIKE '%number%'
ORDER BY n.nspname, c.relname;
```

## 七、回滚预案

| 场景 | 回滚方式 | 操作 |
|------|---------|------|
| sys_upgrade失败 | 保留旧数据目录 | 启动旧版本实例 |
| 应用兼容性问题 | 切回旧版本实例 | 更新连接字符串 |
| 流复制滚动升级中断 | 切回未升级节点 | promote旧备库 |
| 数据不一致 | 从备份恢复 | sys_basebackup物理恢复 |

### 回滚检查清单

```sql
-- 验证回滚后实例状态
SELECT version();
SELECT datname, encoding FROM sys_database;
SELECT count(*) FROM sys_stat_activity WHERE state = 'active';
-- 验证核心表行数
SELECT 'orders' AS table_name, count(*) FROM orders
UNION ALL
SELECT 'users', count(*) FROM users;
```

## 八、升级后优化建议

- 执行统计信息更新：`ANALYZE;` 或 `vacuumdb --all --analyze-in-stages`
- 检查并重建碎片化严重的索引
- 评估V9新特性并逐步启用
- 验证所有应用连接与业务功能
- 保留旧数据目录至少7天作为回滚保障
