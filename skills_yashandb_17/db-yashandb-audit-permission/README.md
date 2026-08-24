# db-yashandb-audit-permission

> YashanDB 数据库权限安全审计技能（safe_level: query）

## 一、能力简介

本技能对 YashanDB 数据库的用户、角色、系统权限、对象权限及权限继承关系执行**严格只读**的安全审计，基于 YashanDB 官方权限视图（`DBA_USERS` / `DBA_ROLES` / `DBA_ROLE_PRIVS` / `DBA_SYS_PRIVS` / `DBA_TAB_PRIVS`）采集当前权限配置状态，识别高权限账号风险、用户状态风险、角色授权风险、对象权限过度授权风险、权限继承关系风险与默认权限风险，输出审计对象、当前状态、风险等级、风险依据与整改建议。

所有判定基于「事实（当前授权情况）→ 判断（潜在风险）→ 建议（整改方向）」三层分离，不以存在高权限直接判定违规，必须结合用户类型、使用场景、环境用途综合判断。

**定位**：数据库权限状态审计，不是 SQL 审核、不是 GRANT 语句文本审核、不是 SQL 注入检测、不是数据库性能分析、不是自动修改权限。

## 二、适用场景

- 数据库权限安全审计（用户 / 角色 / 系统权限 / 对象权限 / 权限继承）
- 账号权限合规检查与权限最小化评估
- 高权限账号筛查（DBA 类、SYSDBA、SYSOPER 等）
- 上线前权限评审与角色授权关系审计
- 默认账号与默认权限风险检查

## 三、触发话术示例

- "对 YashanDB 做一次权限安全审计"
- "审计一下数据库的用户和角色权限"
- "检查有没有高权限账号风险"
- "审计权限配置，看看有没有过度授权"
- "上线前做一下权限合规检查"
- "检查用户角色权限继承关系"

## 四、入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| `instance_host` | string | 是 |  | YashanDB 实例地址（host） |
| `port` | integer | 是 | 1688 | YashanDB 实例端口 |
| `username` | string | 是 |  | 审计账号用户名（需具备查询权限视图的权限） |
| `password` | string | 是 |  | 审计账号密码 |

> **说明**：本技能接收数据库连接信息（`instance_host` / `port` / `username` / `password`），用于连接数据库执行只读权限查询。不接收 `sql_text` 参数（SQL 文本审核属于 `db-yashandb-audit-sql`）。

## 五、审计维度

| 维度 | 检查内容 | 数据来源 |
|------|---------|---------|
| 用户安全检查 | 用户列表、账号状态、默认用户、锁定状态、密码状态、长期未使用账号 | `DBA_USERS` |
| 角色授权检查 | 角色列表、角色类型、角色授予关系、管理选项、内置管理角色授予范围 | `DBA_ROLES` / `DBA_ROLE_PRIVS` |
| 系统权限检查 | 系统权限授权、DBA 类高权限、`* ANY *` 类权限、管理选项 | `DBA_SYS_PRIVS` |
| 对象权限检查 | 表 / 视图 / 对象授权、过度授权、可转授权限 | `DBA_TAB_PRIVS` |
| 权限继承关系 | 用户 → 角色 → 权限完整链路、权限来源、角色嵌套深度 | `DBA_ROLE_PRIVS`（递归）+ `DBA_SYS_PRIVS` + `DBA_TAB_PRIVS` |

## 六、风险等级

| 风险等级 | 说明 | 典型场景 |
|---------|------|---------|
| 严重 | 普通业务账号拥有数据库管理员权限、存在未使用但高权限账号 | 普通业务用户拥有 ALL PRIVILEGES / DBA / SYSDBA 角色；长期未使用但拥有 DBA 权限的账号 |
| 高风险 | 权限范围过大、角色继承过多 | 普通用户拥有 `* ANY *` 类系统权限；角色继承链路过深；`ADMIN_OPTION='Y'` 的高权限授予；PUBLIC 角色被授予额外权限 |
| 关注 | 用户长期未使用、权限配置复杂 | `LAST_LOGIN` 距今较久；账号已过期或锁定；密码长期未修改；权限配置复杂难以追溯 |
| 低风险 | 权限符合角色职责 | 普通业务用户仅拥有 CONNECT / RESOURCE 及必要对象权限；管理员账号拥有 DBA 权限且符合职责分离原则 |

> 整体风险等级取所有风险项中的最高级。
>
> **重要**：不能因为存在高权限直接判定违规。必须结合用户类型（系统用户 / 普通用户）、使用场景（管理 / 业务）、环境用途（生产 / 测试）综合判断。

## 七、输出示例

### 示例 1：普通业务用户拥有 DBA 权限

```
================================
YashanDB 权限审计报告
================================

一、审计范围
数据库：yasdb
审计时间：2026-08-21 10:30:00
审计对象：用户 / 角色 / 系统权限 / 对象权限 / 权限继承关系

二、用户安全检查
| 用户 | 状态 | 权限 | 风险 | 建议 |
|------|------|------|------|------|
| SYS | OPEN | 系统超级管理员（DATABASE_MAINTAINED=Y） | 低风险 | 系统预置用户，符合预期 |
| APPUSER | OPEN | 直接拥有 DBA 角色（经 DBA_ROLE_PRIVS） | 严重 | 普通业务用户拥有 DBA 权限，确认是否符合职责分离原则，建议收窄至最小必要权限 |
| REPORTUSER | OPEN | CONNECT + RESOURCE 角色 | 低风险 | 权限符合业务职责 |
| TESTUSER | OPEN | LAST_LOGIN 为空，拥有 SELECT ANY TABLE | 高风险 | 长期未使用但拥有 ANY 类系统权限，建议确认是否仍需保留 |

三、角色授权检查
| 角色 | 授权对象 | 风险 | 建议 |
|------|---------|------|------|
| DBA | APPUSER（ADMIN_OPTION=N） | 严重 | DBA 角色授予普通业务用户，确认是否符合职责分离原则 |
| CONNECT | APPUSER / REPORTUSER / TESTUSER | 低风险 | CONNECT 为登录权限，符合预期 |
| PUBLIC | （默认无额外权限） | 低风险 | PUBLIC 角色未被授予额外权限 |

四、系统权限检查
| 用户/角色 | 权限 | 风险等级 | 依据 |
|----------|------|---------|------|
| APPUSER | ALL PRIVILEGES（经 DBA 角色继承） | 严重 | 普通业务用户经角色继承获得全部系统权限 |
| TESTUSER | SELECT ANY TABLE（ADMIN_OPTION=N） | 高风险 | 普通用户拥有 ANY 类系统权限，可查询任意表 |
| REPORTUSER | CREATE SESSION（经 CONNECT） | 低风险 | 仅登录权限，符合业务职责 |

五、对象权限检查
| 授权者 | 对象 | 权限 | 被授权者 | 风险 |
|--------|------|------|---------|------|
| SYS | SYS.CORE_TABLE | SELECT | APPUSER | 高风险 | 普通用户访问系统核心表 |
| REPORTUSER | REPORTUSER.SALES_SUMMARY | SELECT | APPUSER（GRANTABLE=N） | 低风险 | 业务对象授权，范围合理 |

六、风险汇总
| 风险项 | 等级 | 依据 | 建议 |
|--------|------|------|------|
| APPUSER 拥有 DBA 权限 | 严重 | 普通业务用户经角色继承获得 ALL PRIVILEGES | 确认职责分离，建议收窄至最小必要权限 |
| TESTUSER 长期未使用且拥有 ANY 权限 | 高风险 | LAST_LOGIN 为空且拥有 SELECT ANY TABLE | 确认是否仍需保留，建议回收非必要权限 |
| APPUSER 访问系统核心表 | 高风险 | 普通用户对 SYS.CORE_TABLE 有 SELECT 权限 | 确认业务必要性，建议收窄对象访问范围 |

七、整改建议
- APPUSER：确认 DBA 权限是否符合职责分离原则，建议收窄至业务所需的最小权限集（如 CONNECT + RESOURCE + 必要对象权限）
- TESTUSER：确认账号是否仍需保留，如不再使用建议锁定（ALTER USER ... ACCOUNT LOCK，由具备权限的运维执行，本审计不执行）
- APPUSER 对 SYS.CORE_TABLE 的访问：确认业务必要性，如非必要建议回收对象权限

八、安全说明
本审计仅执行只读查询，未修改用户、角色和权限。
================================
```

### 示例 2：权限配置合理

```
================================
YashanDB 权限审计报告
================================

一、审计范围
数据库：yasdb
审计时间：2026-08-21 11:00:00
审计对象：用户 / 角色 / 系统权限 / 对象权限 / 权限继承关系

二、用户安全检查
| 用户 | 状态 | 权限 | 风险 | 建议 |
|------|------|------|------|------|
| SYS | OPEN | 系统超级管理员（DATABASE_MAINTAINED=Y） | 低风险 | 系统预置用户，符合预期 |
| ADMINUSER | OPEN | DBA 角色（管理员账号） | 低风险 | 管理员账号拥有 DBA 权限，符合职责分离原则 |
| APPUSER | OPEN | CONNECT + RESOURCE 角色 | 低风险 | 权限符合业务职责 |

三、角色授权检查
| 角色 | 授权对象 | 风险 | 建议 |
|------|---------|------|------|
| DBA | ADMINUSER（ADMIN_OPTION=N） | 低风险 | DBA 角色授予管理员账号，符合职责分离 |
| CONNECT | APPUSER | 低风险 | 登录权限，符合预期 |
| RESOURCE | APPUSER | 低风险 | 资源创建权限，符合预期 |

四、系统权限检查
| 用户/角色 | 权限 | 风险等级 | 依据 |
|----------|------|---------|------|
| ADMINUSER | ALL PRIVILEGES（经 DBA 角色） | 低风险 | 管理员账号拥有高权限，符合职责分离原则 |
| APPUSER | CREATE SESSION（经 CONNECT） | 低风险 | 仅登录权限，符合业务职责 |
| APPUSER | CREATE TABLE（经 RESOURCE） | 低风险 | 资源创建权限，符合业务职责 |

五、对象权限检查
| 授权者 | 对象 | 权限 | 被授权者 | 风险 |
|--------|------|------|---------|------|
| APPUSER | APPUSER.ORDERS | SELECT | REPORTUSER（GRANTABLE=N） | 低风险 | 业务对象授权，范围合理 |

六、风险汇总
| 风险项 | 等级 | 依据 | 建议 |
|--------|------|------|------|
| 无高风险项 | 低风险 | 权限配置符合职责分离原则 | 保持当前权限配置 |

七、整改建议
- 当前权限配置合理，无高风险项
- 建议定期复审权限配置，确保持续符合职责分离原则

八、安全说明
本审计仅执行只读查询，未修改用户、角色和权限。
================================
```

## 八、安全边界（safe_level: query）

**严格只读**：仅做权限查询与审计，输出建议不执行变更。

### 8.1 严格禁止的操作

- `CREATE USER` / `ALTER USER` / `DROP USER`
- `GRANT` / `REVOKE`
- 修改密码（不执行 `ALTER USER ... IDENTIFIED BY`、不重置密码）
- 修改权限（不修改系统权限、不修改对象权限）
- 修改角色（不创建 / 删除 / 修改角色）
- 自动回收权限（仅输出建议，不执行任何权限回收）
- DDL / DML（不创建 / 删除 / 修改任何数据库对象）
- `ALTER SYSTEM` / `ALTER DATABASE` / `ALTER SESSION`
- `STARTUP` / `SHUTDOWN`
- KILL SESSION
- OS 命令

### 8.2 仅使用数据库只读权限视图

默认仅使用 YashanDB 官方权限视图（`DBA_USERS` / `DBA_ROLES` / `DBA_ROLE_PRIVS` / `DBA_SYS_PRIVS` / `DBA_TAB_PRIVS`），不依赖 OS 命令与文件读取，不套用 MySQL 专属视图（`mysql.user` / `mysql.db` / `information_schema.USER_PRIVILEGES`）。

## 九、YashanDB 技术依据（全部来自官方文档）

| 维度 | 视图 | 关键官方字段 |
|------|------|------------|
| 用户信息 | `DBA_USERS` | `USERNAME` / `USER_ID` / `ACCOUNT_STATUS`（OPEN / EXPIRED / LOCKED 等）/ `LOCK_DATE` / `EXPIRY_DATE` / `DEFAULT_TABLESPACE` / `CREATED` / `AUTHENTICATION_TYPE`（PASSWORD / EXTERNAL / GLOBAL）/ `LAST_LOGIN` / `PASSWORD_CHANGE_DATE` / `DATABASE_MAINTAINED`（Y / N）/ `PROFILE` |
| 角色信息 | `DBA_ROLES` | `ROLE` / `ROLE_ID` / `TYPE`（NORMAL ROLE / SYSTEM ROLE / OBJECT ROLE）/ `SYS_MAINTAINED`（YES / NO） |
| 角色授权关系 | `DBA_ROLE_PRIVS` | `GRANTEE` / `GRANTED_ROLE` / `ADMIN_OPTION`（Y / N） |
| 系统权限 | `DBA_SYS_PRIVS` | `GRANTEE` / `PRIVILEGE` / `ADMIN_OPTION`（Y / N） |
| 对象权限 | `DBA_TAB_PRIVS` | `GRANTEE` / `OWNER` / `TABLE_NAME` / `TYPE`（TABLE / VIEW / SEQUENCE / TYPE / PROCEDURE / UDF / PACKAGE）/ `GRANTOR` / `PRIVILEGE` / `GRANTABLE`（Y / N） |

## 十、禁用场景

- 不执行 `CREATE USER` / `ALTER USER` / `DROP USER`
- 不执行 `GRANT` / `REVOKE`
- 不修改密码、不修改权限、不修改角色
- 不自动回收权限（仅输出建议）
- 不执行 DDL / DML
- 不执行 `ALTER SYSTEM` / `ALTER DATABASE` / `ALTER SESSION`
- 不执行 `STARTUP` / `SHUTDOWN`
- 不 KILL SESSION
- 不执行 OS 命令
- 不审核 SQL 文本风险（属于 `db-yashandb-audit-sql`）
- 不做 SQL 注入检测、不做数据库性能分析
- 不调用其他 Skill

## 十一、与 db-yashandb-audit-sql 的边界区分

| 维度 | db-yashandb-audit-permission（本技能） | db-yashandb-audit-sql |
|------|--------------------------------------|----------------------|
| 定位 | 数据库权限状态审计（事前权限状态） | SQL 执行前审核（事前 SQL 风险） |
| 输入 | 数据库连接信息（instance_host / port / username / password） | SQL 文本（sql_text） |
| 是否连接数据库 | 是（只读查询权限视图） | 否（不连接数据库） |
| 检查对象 | 数据库当前的用户 / 角色 / 权限配置状态 | 即将执行的 SQL 文本 |
| 数据来源 | DBA_USERS / DBA_ROLES / DBA_ROLE_PRIVS / DBA_SYS_PRIVS / DBA_TAB_PRIVS | SQL 文本本身 |
| 是否执行权限变更 | 否 | 否 |
| 产出 | 权限审计报告 | SQL 审核报告 |

> 本技能专注于数据库权限配置状态的安全审计，不审核 SQL 文本本身的风险。若需审核即将执行的 SQL 语句风险，请使用 `db-yashandb-audit-sql`。

## 十二、异常处理

- **无法查询权限视图**：输出「当前账号无权限查看完整权限信息，请提供具备审计权限的账号（需具备查询 DBA_USERS / DBA_ROLES / DBA_ROLE_PRIVS / DBA_SYS_PRIVS / DBA_TAB_PRIVS 的权限，如 DBA 或 SELECT_CATALOG_ROLE 角色）」，不编造结果
- **无法确认角色继承关系**：明确说明「无法确认角色继承关系」（如分布式部署下角色不能授予给另一个角色），不编造权限链路
- **没有权限数据**：不要编造结果，明确说明「未查询到权限数据」
- **视图字段版本差异**：如某视图字段在当前 YashanDB 版本不存在（如 `LAST_LOGIN` / `PASSWORD_CHANGE_DATE` 可能在低版本不存在），应说明该字段不可用，不假设其存在
- **查询失败**：捕获异常，提示检查实例连接与查看权限，不向上抛出原始堆栈
- 单个维度审计失败不影响整体，标记该维度异常后继续其余审计

## 十三、版本记录

| 版本 | 日期 | 变更说明 |
|------|------|---------|
| v1.0.0 | 2026-08-21 | 新建。基于 YashanDB 官方权限视图（DBA_USERS / DBA_ROLES / DBA_ROLE_PRIVS / DBA_SYS_PRIVS / DBA_TAB_PRIVS）的只读权限安全审计技能，单一职责，不执行权限变更操作，与 `db-yashandb-audit-sql` 严格区分（权限状态审计 vs SQL 文本审核） |
