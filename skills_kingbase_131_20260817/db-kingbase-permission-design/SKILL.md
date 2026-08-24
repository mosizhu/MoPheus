---
name: "db-kingbase-permission-design"
description: "Kingbase权限体系设计技能。核心能力：设计角色层级结构（CREATE ROLE/GRANT/REVOKE），包括只读角色、读写角色、DDL角色、管理角色，支持Schema级权限、列级权限、存储过程权限设计，最小权限原则落地。适用场景：新业务上线权限规划、最小权限整改、角色矩阵设计、列级精细化授权。禁用场景：不直接修改用户账号生命周期、不授予SUPERUSER/BYPASSRLS等高危属性、变更可回滚。"
version: "v1.0.0"
tags:
  - "db-modify"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "target_db"
    type: "string"
    required: false
    default: ""
    desc: "目标数据库名（为空则全库设计）"
  - name: "design_scope"
    type: "string"
    required: false
    default: "all"
    desc: "设计范围：role/privilege/column/proc/all"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 权限体系设计

> 按业务角色需求设计最小权限角色矩阵，产出 CREATE ROLE/GRANT 设计稿，支持 Schema 级、列级、存储过程权限的精细化授权，全部可回滚。

---

## 一、权限设计推理框架

```
需要设计权限体系
        |
    分析业务角色需求
    /              \
  只读需求        读写需求
  |               |
设计只读角色    设计读写角色
  |               |
检查Schema级   评估DDL需求
  |               |
列级精细化     设计DDL角色
  |               |
输出角色矩阵   生成GRANT/REVOKE语句
  |
安全校验：排除SUPERUSER/BYPASSRLS
  |
输出回滚方案
```

### 1.1 角色权限设计矩阵

| 角色名 | 典型场景 | 权限范围 | 风险等级 |
|--------|----------|----------|----------|
| ro_role | 报表/监控/审计 | CONNECT + SELECT | 低 |
| rw_role | 应用服务 | CONNECT + SELECT/INSERT/UPDATE/DELETE | 中 |
| ddl_role | 运维开发 | rw_role + CREATE/ALTER/DROP | 中高 |
| admin_role | DBA代理 | ddl_role + GRANT/INDEX/TRIGGER | 高 |
| etl_role | 数据同步 | rw_role + COPY/TRUNCATE | 中高 |

---

## 二、标准化变更流程

### 2.1 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 角色是否存在 | `sys_roles`查询 | 避免重复创建 |
| 目标Schema存在 | `information_schema.schemata` | 确认授权目标 |
| SUPERUSER检查 | `rolsuper`字段 | 禁止授予 |
| BYPASSRLS检查 | `rolbypassrls`字段 | 禁止授予 |

### 2.2 只读角色设计与创建

```sql
-- 步骤1：创建只读角色
CREATE ROLE ro_role NOLOGIN;
GRANT CONNECT ON DATABASE appdb TO ro_role;
GRANT USAGE ON SCHEMA public, app_schema TO ro_role;
GRANT SELECT ON ALL TABLES IN SCHEMA public, app_schema TO ro_role;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA public, app_schema TO ro_role;

-- 步骤2：设置默认权限（新表自动授权）
ALTER DEFAULT PRIVILEGES IN SCHEMA public, app_schema
    GRANT SELECT ON TABLES TO ro_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public, app_schema
    GRANT SELECT ON SEQUENCES TO ro_role;

-- 步骤3：将用户加入角色
GRANT ro_role TO app_readonly_user;
```

### 2.3 读写角色设计与创建

```sql
-- 创建读写角色
CREATE ROLE rw_role NOLOGIN;
GRANT CONNECT ON DATABASE appdb TO rw_role;
GRANT USAGE, CREATE ON SCHEMA app_schema TO rw_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA app_schema TO rw_role;
GRANT USAGE, SELECT, UPDATE ON ALL SEQUENCES IN SCHEMA app_schema TO rw_role;

-- 默认权限
ALTER DEFAULT PRIVILEGES IN SCHEMA app_schema
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO rw_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA app_schema
    GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO rw_role;

-- 授权给应用账号
GRANT rw_role TO app_service_user;
```

### 2.4 DDL角色设计与创建

```sql
-- 创建DDL角色（含结构变更权限）
CREATE ROLE ddl_role NOLOGIN;
GRANT rw_role TO ddl_role;  -- 继承读写权限
GRANT CREATE ON SCHEMA app_schema TO ddl_role;

-- 回滚语句：REVOKE CREATE ON SCHEMA app_schema FROM ddl_role;
```

### 2.5 列级权限精细化设计

```sql
-- 列级权限设计：仅允许读取敏感列的脱敏视图
-- 场景：用户表中的phone/idcard字段需要列级控制
REVOKE SELECT ON TABLE app_schema.users FROM ro_role;

-- 仅授予非敏感列
GRANT SELECT(id, name, email, created_at) ON app_schema.users TO ro_role;

-- 敏感列单独角色
CREATE ROLE pii_viewer_role NOLOGIN;
GRANT SELECT(id, name, phone, idcard) ON app_schema.users TO pii_viewer_role;
```

### 2.6 存储过程权限设计

```sql
-- 授予存储过程执行权限
GRANT EXECUTE ON FUNCTION app_schema.calculate_interest(integer, numeric) TO rw_role;

-- 授予Schema下所有函数执行权限
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA app_schema TO rw_role;

-- 默认权限
ALTER DEFAULT PRIVILEGES IN SCHEMA app_schema
    GRANT EXECUTE ON FUNCTIONS TO rw_role;
```

---

## 三、安全边界（出厂红线）

| 禁止项 | 原因 |
|--------|------|
| GRANT SUPERUSER | 超级用户绕过所有权限检查 |
| GRANT BYPASSRLS | 绕过行级安全策略 |
| GRANT CREATEROLE | 可创建任意角色导致提权 |
| GRANT REPLICATION | 流复制权限可读取所有数据 |
| GRANT ALL ON DATABASE | 过度授权 |

---

## 四、变更后验证与回滚

```sql
-- 验证角色权限
SELECT
    r.rolname AS role_name,
    n.nspname AS schema_name,
    string_agg(c.relname, ', ') AS objects,
    string_agg(privilege_type, ', ') AS privileges
FROM sys_roles r
JOIN information_schema.role_table_grants g ON g.grantee = r.rolname
JOIN sys_class c ON c.relname = g.table_name
JOIN sys_namespace n ON n.oid = c.relnamespace
WHERE r.rolname IN ('ro_role', 'rw_role', 'ddl_role')
GROUP BY r.rolname, n.nspname
ORDER BY r.rolname, n.nspname;

-- 回滚方案示例
-- REVOKE SELECT ON ALL TABLES IN SCHEMA app_schema FROM ro_role;
-- DROP ROLE IF EXISTS ro_role;
```

---

## 五、输出示例

```json
{
  "skill": "db-kingbase-permission-design",
  "roles_created": ["ro_role", "rw_role", "ddl_role"],
  "grants": [
    "GRANT SELECT ON ALL TABLES IN SCHEMA app_schema TO ro_role",
    "GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA app_schema TO rw_role"
  ],
  "rollback": [
    "REVOKE SELECT ON ALL TABLES IN SCHEMA app_schema FROM ro_role",
    "DROP ROLE IF EXISTS ro_role"
  ],
  "safe": true
}
```

---

## 六、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-permission-design:
- "权限设计" / "角色矩阵" / "最小权限"
- "GRANT" / "REVOKE" / "CREATE ROLE"
- "列级权限" / "Schema权限" / "存储过程权限"
- "权限规划" / "权限整改" / "精细化授权"
```
