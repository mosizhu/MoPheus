---
name: "db-kingbase-upgrade-check"
description: "Kingbase版本升级前置检查与兼容性评估技能。核心能力：版本兼容性检查、不兼容特性识别、升级方案评估、回退方案生成、数据字典检查。适用场景：V8R6→V9升级评估、补丁升级检查、跨大版本升级前置评估。禁用场景：不执行实际升级操作、不修改数据。"
version: "v1.0.0"
tags:
  - "db-query"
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
  - name: "target_version"
    type: "string"
    required: false
    default: ""
    desc: "目标版本（如V9）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 版本升级前置检查与兼容性评估技能

> 负责Kingbase数据库版本升级前的兼容性检查、不兼容特性识别、升级方案评估和回退方案生成。本技能仅执行查询和评估，不执行实际升级操作。

---

## 〇、Kingbase配置文件命名说明

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |

---

## 一、推理框架：升级评估决策链

```
升级需求
    |
    v
[步骤1] 当前版本确认
    | version() / 编译信息
    v
[步骤2] 目标版本特性对比
    | 已弃用 / 新增 / 行为变更
    v
[步骤3] 实例使用特性扫描
    | 已弃用特性使用情况
    v
[步骤4] 升级方案生成
    | pg_upgrade / dump&restore
    v
[步骤5] 回退方案生成
```

---

## 二、当前版本与目标版本信息

### 2.1 当前版本采集

```sql
-- 完整版本信息
SELECT version();

-- 编译信息
SHOW server_version;
SHOW server_version_num;

-- 平台信息
SHOW server_architecture;
```

### 2.2 V8R6 → V9 关键差异

| 差异项 | V8R6 | V9 | 升级影响 |
|-------|-----|----|---------|
| wal_keep_segments | 使用 | 已弃用 | 升级后需用wal_keep_size |
| max_slot_wal_keep_size | 不支持 | 支持 | V9新功能 |
| sys_stat_wal视图 | 不存在 | 存在 | 监控能力增强 |
| sys_stat_statements列名 | total_time | total_exec_time | 监控工具需适配 |
| 部分autovacuum参数 | 默认值 | 默认值变化 | 需重新评估 |
| 加密函数 | 部分 | 增强 | 可能需重新评估 |
| 兼容性参数db_dialect | 支持 | 支持 | 保持 |

---

## 三、升级前置检查查询

### 3.1 实例基本信息

```sql
-- 实例基本信息
SELECT version() AS version,
       sys_postmaster_start_time() AS instance_start_time,
       current_database() AS current_db,
       (SELECT count(*) FROM sys_database WHERE datallowconn) AS db_count,
       sys_size_pretty(sum(sys_database_size(datname))) AS total_size
FROM sys_database
WHERE datallowconn = true
GROUP BY current_database;
```

### 3.2 已弃用特性使用检查

```sql
-- 检查已弃用参数
SELECT name, setting
FROM sys_settings
WHERE name IN (
    'wal_keep_segments',  -- V9已弃用
    'sql_identifier',     -- 部分已弃用
    'geqo'                -- 部分已弃用
);

-- 检查已弃用函数
-- 通过information_schema查询
SELECT routine_schema, routine_name
FROM information_schema.routines
WHERE routine_schema NOT IN ('sys_catalog', 'information_schema')
  AND (routine_name LIKE '%deprecated%'
       OR routine_name IN ('sys_cancel_backend_old', 'old_function_xyz'));
```

### 3.3 扩展兼容性检查

```sql
-- 已安装扩展
SELECT extname, extversion
FROM sys_extension
ORDER BY extname;

-- 可用扩展（需对比目标版本）
SELECT name, default_version, installed_version
FROM sys_available_extensions
WHERE installed_version IS NOT NULL
ORDER BY name;
```

### 3.4 数据类型使用情况

```sql
-- 业务特殊类型使用
SELECT t.typname, count(*) AS usage_count
FROM sys_type t
JOIN sys_attribute a ON a.atttypid = t.oid
JOIN sys_class c ON a.attrelid = c.oid
JOIN sys_namespace n ON c.relnamespace = n.oid
WHERE n.nspname NOT IN ('sys_catalog', 'information_schema', 'sys')
  AND c.relkind = 'r'
  AND t.typname IN ('jsonb', 'json', 'uuid', 'inet', 'cidr', 'macaddr', 'xml')
GROUP BY t.typname
ORDER BY usage_count DESC;
```

### 3.5 角色与权限兼容性

```sql
-- 角色数量
SELECT count(*) AS role_count FROM sys_roles;
SELECT count(*) AS user_roles FROM sys_roles WHERE rolcanlogin;

-- 密码加密方式检查
SELECT rolname,
       CASE
         WHEN rolpassword IS NULL THEN '无密码'
         WHEN rolpassword LIKE 'md5%' THEN 'md5加密'
         WHEN rolpassword LIKE 'SCRAM%' THEN 'SCRAM加密'
         ELSE '其他'
       END AS password_type
FROM sys_roles
WHERE rolcanlogin = true
ORDER BY rolname;
```

---

## 四、升级方案评估

### 4.1 升级方式对比

| 方式 | 适用场景 | 停机时间 | 风险 |
|-----|---------|---------|------|
| pg_upgrade (就地升级) | 小规模、V8R6→V9 | 短（分钟级） | 中（需充分测试） |
| dump & restore | 跨大版本、重大变更 | 长（小时级） | 低 |
| 逻辑复制 | 在线迁移 | 几乎无停机 | 中 |
| 主备切换 | 高可用环境 | 秒级 | 低 |

### 4.2 数据库规模评估

```sql
-- 升级停机时间估算基础
SELECT datname,
       sys_size_pretty(sys_database_size(datname)) AS size,
       sys_database_size(datname) AS size_bytes
FROM sys_database
WHERE datallowconn = true
ORDER BY sys_database_size(datname) DESC;

-- 大对象评估
SELECT count(*) AS large_object_count,
       sys_size_pretty(sum(sys_large_object_size(loid))) AS total_lo_size
FROM (SELECT DISTINCT loid FROM sys_largeobject_metadata) lo;
```

### 4.3 升级SQL命令建议

```bash
# pg_upgrade 就地升级（需Kingbase对应版本支持）
# 1. 停止实例
sys_ctl stop -D /data/kingbase

# 2. 执行升级（V8R6 → V9）
sys_upgrade -b /opt/KingbaseES/V8R6_OLD/bin \
            -B /opt/KingbaseES/V9_NEW/bin \
            -d /data/kingbase \
            -D /data/kingbase_new \
            -p 54321 -P 54322 \
            -c

# 3. 验证
sys_ctl start -D /data/kingbase_new
```

---

## 五、升级后兼容性检查项

### 5.1 参数兼容性

```sql
-- 检查V9新增参数默认值
SELECT name, setting
FROM sys_settings
WHERE name IN (
    'max_slot_wal_keep_size',
    'wal_keep_size',
    'wal_compression'
);

-- 确认wal_keep_segments已不再生效
SHOW wal_keep_segments;
```

### 5.2 视图兼容性

```sql
-- 验证V9新增视图可用
SELECT count(*) FROM sys_stat_wal;

-- 检查V8R6使用但V9变更的视图
SELECT column_name FROM information_schema.columns
WHERE table_name = 'sys_stat_wal_receiver'
ORDER BY column_name;
```

### 5.3 扩展兼容性

```sql
-- 验证所有扩展在V9正常加载
SELECT extname, extversion FROM sys_extension
WHERE extversion IS NULL;  -- 异常：扩展未正确加载
```

---

## 六、回退方案生成

### 6.1 升级前备份策略

```sql
-- 升级前必须执行全量备份
-- sys_dump -h <host> -p <port> -U system -F c -b -v -f /backup/full_backup.dump <dbname>

-- 物理备份
-- sys_basebackup -h <host> -p <port> -U system -D /backup/basebackup -Xs -P
```

### 6.2 升级失败回退步骤

```bash
# 1. 停止V9实例
sys_ctl stop -D /data/kingbase_new

# 2. 恢复V8R6数据目录（如用pg_upgrade -k硬链接则需回退原始数据）
mv /data/kingbase /data/kingbase_v9_failed
mv /data/kingbase_v8r6_backup /data/kingbase

# 3. 启动V8R6
sys_ctl start -D /data/kingbase

# 4. 验证数据完整性
ksql -h <host> -p <port> -U system -c "SELECT count(*) FROM <关键表>;"
```

---

## 七、版本兼容性矩阵

### 7.1 V8R6 → V9 主要变更

| 类别 | V8R6 | V9 | 升级影响 |
|-----|-----|----|---------|
| 数据目录 | 兼容 | 需升级 | 强制升级 |
| 控制文件 | 兼容 | 升级 | 强制 |
| WAL格式 | 部分兼容 | 升级 | 强制 |
| wal_keep_segments | 使用 | 已弃用 | 必须改用wal_keep_size |
| sys_stat_wal | 不存在 | 存在 | 监控升级 |
| sys_stat_statements | total_time | total_exec_time | 工具适配 |
| 部分加密函数 | 支持 | 增强 | 评估 |

### 7.2 升级风险等级评估

| 风险项 | 低 | 中 | 高 |
|-------|---|---|---|
| 数据规模 | <100GB | 100GB-1TB | >1TB |
| 停机时间 | <30min | 30min-4h | >4h |
| 扩展数量 | <5个 | 5-15个 | >15个 |
| 自定义类型 | 无 | 少量 | 大量 |
| 回退难度 | dump已备份 | 物理备份 | 需重做备库 |

---

## 八、推理总结

本技能聚焦Kingbase版本升级前置检查与兼容性评估。核心能力：

1. **版本信息采集**：当前版本、目标版本、差异分析
2. **兼容性检查**：参数、视图、扩展、数据类型
3. **方案评估**：升级方式对比、停机时间估算
4. **回退方案**：备份策略、失败回退步骤

**变更能力边界**：
- ✅ 可执行：所有查询、评估、方案生成
- ❌ 不执行：实际升级操作、数据修改

> **适用场景**: V8R6→V9升级评估、跨小版本升级、补丁升级前置检查
