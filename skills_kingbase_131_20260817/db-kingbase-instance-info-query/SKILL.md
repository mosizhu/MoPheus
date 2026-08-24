---
name: "db-kingbase-instance-info-query"
description: "Kingbase实例基础信息与配置查询技能。核心能力：查询Kingbase版本、编译选项、字符集、关键参数配置、数据库与表空间列表、运行状态。适用场景：日常运维查询实例基础信息、版本确认、参数检查。禁用场景：不执行实例启停、不执行版本升级操作。"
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
  - name: "database_name"
    type: "string"
    required: false
    default: ""
    desc: "数据库名称（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# db-kingbase-instance-info-query

---

## 〇、Kingbase配置文件命名说明

> ⚠️ **重要**: Kingbase的配置文件命名与PostgreSQL不同！

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件(ALTER SYSTEM) | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |
| 认证配置文件 | `sys_hba.conf` | ~~`pg_hba.conf`~~ |

```sql
-- 查询所有关键配置文件位置
SELECT name, setting FROM sys_settings
WHERE name IN ('data_directory', 'config_file', 'hba_file', 'ident_file');

-- config_file: kingbase.conf 主配置文件的完整路径
-- hba_file: sys_hba.conf 认证配置文件的完整路径
-- data_directory: 数据目录（kingbase.conf所在）
```


## 一、推理框架

```text
[用户请求]
    |
    +-- 查询版本信息? --> 执行 SELECT version();
    +-- 查询参数配置? --> 执行 SHOW 命令 / sys_settings
    +-- 查询数据库列表? --> 执行 sys_database
    +-- 查询表空间列表? --> 执行 sys_tablespace
    +-- 查询时区/字符集? --> 执行 SHOW timezone; SHOW server_encoding;
    +-- 配置调整请求? --> 提供查询当前值 + 建议（不执行变更）
    +-- 其他? --> 根据意图匹配SQL章节
```

决策逻辑说明：
- 首先判断用户意图属于基础信息查询还是配置建议
- 查询类请求直接路由到对应SQL章节
- 配置调整请求仅提供查询当前值 + 建议，不执行变更；实际变更须由DBA评估执行

## 二、参数查询与配置建议（仅查询，不执行变更）

> 本技能仅查询参数当前值与运行状态，并提供调整建议；不执行任何 ALTER SYSTEM 变更。如确需调整，须由DBA在维护窗口（低峰期）走变更工单流程执行，且保留原值以便回滚。

### 2.1 变更前检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 当前连接权限 | SELECT session_user, current_user; | 具备超级用户或相应ALTER权限 |
| 目标参数当前值 | SHOW <参数名>; | 记录变更前值，用于回滚对比 |
| 参数生效方式 | SELECT context FROM sys_settings WHERE name='<参数名>'; | 确认需reload或重启 |
| 业务低峰期确认 | SELECT count(*) FROM sys_stat_activity WHERE state='active'; | 确认当前活跃连接数低 |

### 2.2 参数查询与调整建议

**建议1：时区标准化**
```sql
-- 查询当前时区
SHOW timezone;
-- 调整建议（需reload生效，由DBA执行）：
-- ALTER SYSTEM SET timezone = 'Asia/Shanghai';
-- SELECT sys_reload_conf();
```

**建议2：非核心日志参数（如log_min_duration_statement）**
```sql
-- 查询当前慢查询日志阈值
SHOW log_min_duration_statement;
-- 调整建议（reload生效，由DBA执行）：
-- ALTER SYSTEM SET log_min_duration_statement = 1000;
-- SELECT sys_reload_conf();
```

**建议3：连接字符集**
```sql
-- 查询当前客户端字符集
SHOW client_encoding;
-- 调整建议（reload生效，由DBA执行）：
-- ALTER SYSTEM SET client_encoding = 'UTF8';
-- SELECT sys_reload_conf();
```

> 护栏说明：上述参数如需变更，须满足——可追溯（记录原值与变更人）、可回滚（保留原值，`ALTER SYSTEM SET <参数名> = '<原值>'` 即可回退）、维护窗口（业务低峰期执行）。timezone / client_encoding / log_min_duration_statement 均为 reload 级参数，变更不得影响连接稳定性。

### 2.3 回滚说明

本技能不执行任何 ALTER SYSTEM 变更，故无回滚操作。若DBA按本技能建议实施参数调整，回滚方式为将参数恢复至变更前原值（如 `ALTER SYSTEM SET timezone = '<原值>'; SELECT sys_reload_conf();`），且须在维护窗口执行、保留变更记录。

### 2.4 配置生效验证（查询）

| 验证项 | 验证SQL | 预期结果 |
|--------|--------|---------|
| 参数是否生效 | SHOW <参数名>; | 显示新值 |
| 配置重载状态 | SELECT sys_reload_conf(); | 返回true |
| 连接是否正常 | SELECT 1; | 返回1 |
| 活跃会话状态 | SELECT count(*), state FROM sys_stat_activity GROUP BY state; | 业务连接正常 |

## 三、查询/操作SQL章节

### 3.1 Kingbase版本与编译选项查询

```sql
-- 查询详细版本信息
SELECT version();

-- 查询服务器版本号
SHOW server_version;

-- 查询服务器版本号（数值形式）
SHOW server_version_num;

-- 查询数据库软件编译选项
SELECT name, setting FROM sys_settings WHERE category = 'Preset Options';
```

### 3.2 关键参数配置查询

```sql
-- 查询所有运行时参数（带描述）
SELECT name, setting, unit, short_desc, context, vartype 
FROM sys_settings 
ORDER BY category, name;

-- 查询关键性能参数
SELECT name, setting, unit 
FROM sys_settings 
WHERE name IN (
  'shared_buffers', 'effective_cache_size', 'work_mem', 
  'maintenance_work_mem', 'max_connections', 'wal_buffers',
  'checkpoint_completion_target', 'random_page_cost', 'seq_page_cost'
);

-- 查询日志相关参数
SELECT name, setting, unit 
FROM sys_settings 
WHERE name LIKE 'log_%';
```

### 3.3 数据库与表空间列表查询

```sql
-- 查询所有数据库基本信息
SELECT d.datname, d.datdba, r.rolname as owner, 
       d.datencoding, d.datcollate, d.datctype,
       d.datistemplate, d.datallowconn,
       sys_database_size(d.datname) as size_bytes
FROM sys_database d
JOIN sys_roles r ON d.datdba = r.oid
ORDER BY d.datname;

-- 查询表空间信息
SELECT spcname, sys_tablespace_location(oid) as location,
       sys_size_pretty(sys_tablespace_size(oid)) as size
FROM sys_tablespace
ORDER BY spcname;

-- 查询各数据库大小
SELECT datname, sys_size_pretty(sys_database_size(datname)) as size
FROM sys_database
WHERE datallowconn = true
ORDER BY sys_database_size(datname) DESC;
```

### 3.4 时区与字符集查询

```sql
-- 查询服务器时区
SHOW timezone;
SELECT current_setting('timezone');

-- 查询服务器字符集
SHOW server_encoding;
SHOW client_encoding;
SHOW lc_collate;
SHOW lc_ctype;

-- 查询所有可用字符集
SELECT * FROM sys_charset;
```

### 3.5 实例运行状态查询

```sql
-- 查询实例启动时间
SELECT sys_postmaster_start_time();

-- 查询当前配置加载时间
SELECT sys_conf_load_time();

-- 查询数据库运行时长
SELECT current_timestamp - sys_postmaster_start_time() as uptime;

-- 查询当前活动后端数
SELECT count(*) as active_backends FROM sys_stat_activity;

-- 查询当前配置重载状态
SELECT sys_reload_conf();
```

### 3.6 用户与角色查询

```sql
-- 查询所有角色列表
SELECT rolname, rolsuper, rolcreatedb, rolcreaterole, rolinherit,
       rolcanlogin, rolconnlimit, rolvaliduntil
FROM sys_roles
ORDER BY rolname;

-- 查询当前用户信息
SELECT session_user, current_user, current_database(), current_schema();
```


### 3.6 Kingbase配置文件位置查询

```sql
-- 查询数据目录
SELECT setting AS data_directory FROM sys_settings WHERE name = 'data_directory';

-- 查询kingbase.conf主配置文件路径
SELECT setting AS kingbase_conf_path FROM sys_settings WHERE name = 'config_file';

-- 查询认证配置文件路径
SELECT setting AS hba_file_path FROM sys_settings WHERE name = 'hba_file';

-- 查询ident_file路径
SELECT setting AS ident_file_path FROM sys_settings WHERE name = 'ident_file';

-- 一次性查询所有配置相关路径
SELECT name, setting FROM sys_settings
WHERE name IN ('data_directory', 'config_file', 'hba_file', 'ident_file', 'external_pid_file');
```

> 注意: Kingbase使用`kingbase.conf`和`sys_hba.conf`（不是`postgresql.conf`和`pg_hba.conf`）。

## 六、推理总结

本技能聚焦Kingbase实例基础信息查询与配置建议。核心覆盖版本信息、参数配置、数据库/表空间列表、时区字符集、用户角色等维度。

本技能仅执行查询，并对以下参数提供调整建议（不执行变更）：
1. 时区标准化（timezone，reload生效）
2. 非核心日志参数（如log_min_duration_statement，reload生效）
3. 连接字符集（client_encoding，reload生效）

任何参数实际调整须由DBA在维护窗口走变更工单流程执行；涉及shared_buffers、max_connections等需重启生效的核心参数，以及实例启停、版本升级操作，均不在本技能范围内。
