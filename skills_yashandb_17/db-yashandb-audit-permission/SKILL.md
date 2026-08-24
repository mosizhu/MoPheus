---
name: "db-yashandb-audit-permission"
description: "YashanDB 数据库权限安全审计技能。核心能力：以严格只读方式对 YashanDB 用户、角色、系统权限、对象权限及权限继承关系进行审计，基于 YashanDB 官方权限视图（DBA_USERS/DBA_ROLES/DBA_ROLE_PRIVS/DBA_SYS_PRIVS/DBA_TAB_PRIVS）采集当前权限配置状态，识别高权限账号风险、用户状态风险、角色授权风险、对象权限过度授权风险、权限继承关系风险与默认权限风险，输出审计对象、当前状态、风险等级、风险依据与整改建议。所有判定基于事实（当前授权情况）、判断（潜在风险）、建议（整改方向）三层分离，不以存在高权限直接判定违规，必须结合用户类型、使用场景、环境用途综合判断。适用场景：数据库权限安全审计、账号权限合规检查、高权限账号筛查、权限最小化评估、上线前权限评审、角色授权关系审计。禁用场景：本技能严格只读（safe_level=query），不执行 CREATE USER/ALTER USER/DROP USER/GRANT/REVOKE、不修改密码、不修改权限、不修改角色、不自动回收权限、不执行任何权限变更操作；本技能定位为'数据库权限状态审计'，不审核 SQL 文本风险（属于 db-yashandb-audit-sql）、不执行 SQL、不做性能分析、不做 SQL 注入检测、不自动修改权限。"
version: "v1.0.0"
tags: db-security
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "YashanDB 实例地址（host）"
  - name: "port"
    type: "integer"
    required: true
    default: 1688
    desc: "YashanDB 实例端口"
  - name: "username"
    type: "string"
    required: true
    default: ""
    desc: "审计账号用户名（需具备查询 DBA_USERS/DBA_ROLES/DBA_ROLE_PRIVS/DBA_SYS_PRIVS/DBA_TAB_PRIVS 的权限）"
  - name: "password"
    type: "string"
    required: true
    default: ""
    desc: "审计账号密码"
support_db: yashandb
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-21"
---

# YashanDB 数据库权限安全审计

本技能为**严格只读**的数据库权限安全审计技能，对 YashanDB 数据库的用户、角色、系统权限、对象权限及权限继承关系进行只读审计，识别权限管理风险，输出审计对象、当前状态、风险等级、风险依据与整改建议。本技能不执行任何权限变更操作，仅基于 YashanDB 官方权限视图采集当前权限配置状态并进行风险分析。

本技能定位为「数据库权限状态审计」，与 `db-yashandb-audit-sql`（SQL 执行前审核）严格区分：本技能审计的是数据库当前的权限配置状态（事前权限状态审计），`db-yashandb-audit-sql` 审核的是即将执行的 SQL 文本风险（事前 SQL 风险审核）。

---

## 核心能力
- **用户安全审计**：查询 `DBA_USERS`（官方字段：`USERNAME` / `USER_ID` / `PASSWORD` / `ACCOUNT_STATUS`（OPEN / EXPIRED / EXPIRED(GRACE) / LOCKED(TIMED) / LOCKED / EXPIRED & LOCKED 等）/ `LOCK_DATE` / `EXPIRY_DATE` / `DEFAULT_TABLESPACE` / `CREATED` / `AUTHENTICATION_TYPE`（PASSWORD / EXTERNAL / GLOBAL）/ `LAST_LOGIN` / `PASSWORD_CHANGE_DATE` / `DATABASE_MAINTAINED`（Y=系统创建 / N=用户创建）/ `PROFILE` / `TEMPORARY_TABLESPACE` / `TYPE`）检查用户列表、账号状态、默认用户、锁定状态、密码状态，区分系统用户（`DATABASE_MAINTAINED='Y'`）与普通用户（`DATABASE_MAINTAINED='N'`），关注长期未使用账号（`LAST_LOGIN`）、异常高权限用户、默认风险账号
- **角色授权审计**：查询 `DBA_ROLES`（官方字段：`ROLE` / `ROLE_ID` / `TYPE`（NORMAL ROLE / SYSTEM ROLE / OBJECT ROLE）/ `SYS_MAINTAINED`（YES=数据库自带 / NO=用户创建））与 `DBA_ROLE_PRIVS`（官方字段：`GRANTEE` / `GRANTED_ROLE` / `ADMIN_OPTION`（Y / N））检查角色列表与角色授权关系，关注高权限角色分配、不必要角色继承、内置管理角色（DBA / SYSDBA / SYSOPER / SYSBACKUP / SECURITY_ADMIN / AUDIT_ADMIN）的授予范围
- **系统权限审计**：查询 `DBA_SYS_PRIVS`（官方字段：`GRANTEE` / `PRIVILEGE` / `ADMIN_OPTION`（Y / N））检查系统权限授权，关注 DBA 类高权限（ALL PRIVILEGES / ALTER SYSTEM / ALTER DATABASE / CREATE USER / CREATE ROLE / GRANT ANY PRIVILEGE / GRANT ANY OBJECT PRIVILEGE）、系统级管理权限、`* ANY *` 类权限（SELECT ANY TABLE / INSERT ANY TABLE / UPDATE ANY TABLE / DELETE ANY TABLE / CREATE ANY TABLE 等）、普通业务用户拥有管理权限
- **对象权限审计**：查询 `DBA_TAB_PRIVS`（官方字段：`GRANTEE` / `OWNER` / `TABLE_NAME` / `TYPE`（TABLE / VIEW / SEQUENCE / TYPE / PROCEDURE / UDF / PACKAGE）/ `GRANTOR` / `PRIVILEGE` / `GRANTABLE`（Y / N））检查表、视图、对象授权，关注普通用户访问敏感对象、过度授权、`GRANTABLE='Y'`（可转授）的对象权限
- **权限继承关系审计**：通过 `DBA_ROLE_PRIVS`（`GRANTEE` 可为用户或角色）递归查询用户 → 角色 → 权限的完整链路，分析权限来源，识别角色嵌套过深、权限继承关系复杂等风险
- **风险分级与证据链**：基于事实（当前授权情况）、判断（潜在风险）、建议（整改方向）三层分离，统一采用「严重 / 高风险 / 关注 / 低风险」分级，不以存在高权限直接判定违规，必须结合用户类型、使用场景、环境用途综合判断

## 适用场景
- 数据库权限安全审计（用户 / 角色 / 系统权限 / 对象权限 / 权限继承）
- 账号权限合规检查与权限最小化评估
- 高权限账号筛查（DBA 类、SYSDBA、SYSOPER 等）
- 上线前权限评审与角色授权关系审计
- 默认账号与默认权限风险检查

## 禁用场景 / 安全边界
- **严格只读**：仅做权限查询与审计，输出建议不执行变更
- **不执行权限变更操作**：禁止 `CREATE USER` / `ALTER USER` / `DROP USER`
- **不执行授权操作**：禁止 `GRANT` / `REVOKE`
- **不修改密码**：不执行 `ALTER USER ... IDENTIFIED BY`、不重置密码
- **不修改权限**：不修改系统权限、不修改对象权限
- **不修改角色**：不创建 / 删除 / 修改角色
- **不自动回收权限**：仅输出风险与整改建议，不执行任何权限回收
- **不执行 DDL / DML**：不创建 / 删除 / 修改任何数据库对象
- **不执行 `ALTER SYSTEM` / `ALTER DATABASE` / `ALTER SESSION`**
- **不执行 `STARTUP` / `SHUTDOWN`**
- **不 KILL SESSION**
- **不执行 OS 命令**
- 不调用其它 Skill、仅按需手动触发，单次执行耗时 ≤3s

---

## 与 db-yashandb-audit-sql 的边界区分

| 维度 | db-yashandb-audit-permission（本技能） | db-yashandb-audit-sql |
|------|--------------------------------------|----------------------|
| 定位 | 数据库权限状态审计（事前权限状态） | SQL 执行前审核（事前 SQL 风险） |
| 输入 | 数据库连接信息（instance_host / port / username / password） | SQL 文本（sql_text） |
| 是否连接数据库 | 是（只读查询权限视图） | 否（不连接数据库） |
| 检查对象 | 数据库当前的用户 / 角色 / 权限配置状态 | 即将执行的 SQL 文本 |
| 数据来源 | DBA_USERS / DBA_ROLES / DBA_ROLE_PRIVS / DBA_SYS_PRIVS / DBA_TAB_PRIVS | SQL 文本本身 |
| 是否执行权限变更 | 否 | 否 |
| 产出 | 权限审计报告（审计对象 / 当前状态 / 风险等级 / 风险依据 / 整改建议） | SQL 审核报告（SQL 类型 / 风险等级 / 风险原因 / 审核依据 / 优化建议） |

> 本技能专注于数据库权限配置状态的安全审计，不审核 SQL 文本本身的风险。若需审核即将执行的 SQL 语句风险，请使用 `db-yashandb-audit-sql`。

---

## 审计维度

### 一、用户安全检查

检查用户列表、账号状态、默认用户、锁定状态、密码状态。

**数据来源**：`DBA_USERS`

| 检查项 | 字段依据 | 风险判断 |
|--------|---------|---------|
| 用户列表 | `USERNAME` / `USER_ID` / `DATABASE_MAINTAINED` | 区分系统用户（Y）与普通用户（N） |
| 账号状态 | `ACCOUNT_STATUS` | OPEN / EXPIRED / LOCKED 等状态 |
| 默认用户 | `DATABASE_MAINTAINED='Y'` | 系统预置用户，关注是否启用非必要系统用户 |
| 锁定状态 | `ACCOUNT_STATUS` 含 LOCKED / `LOCK_DATE` | 关注长期锁定账号 |
| 密码状态 | `PASSWORD_CHANGE_DATE` / `EXPIRY_DATE` / `AUTHENTICATION_TYPE` | 关注密码长期未修改、已过期账号 |
| 创建时间 | `CREATED` | 关注近期创建的高权限账号 |
| 最近登录 | `LAST_LOGIN` | 关注长期未使用账号（`LAST_LOGIN` 为空或距今较久） |
| PROFILE | `PROFILE` | 关注用户使用的密码策略 profile |

> **事实 / 判断 / 建议分离**：
> - **事实**：`DBA_USERS` 中查询到的用户状态字段（客观）
> - **判断**：基于状态推断的潜在风险（如长期未登录可能为僵尸账号）
> - **建议**：针对风险给出的整改方向（不自动执行）

**风险关注点**：
- 长期未使用账号（`LAST_LOGIN` 为空或距今较久）
- 异常高权限用户（普通用户拥有 DBA / SYSDBA 等管理角色）
- 默认风险账号（非必要的系统用户处于 OPEN 状态）
- 密码长期未修改（`PASSWORD_CHANGE_DATE` 距今较久）
- 账号已过期或锁定（`ACCOUNT_STATUS` 含 EXPIRED / LOCKED）

---

### 二、角色授权检查

检查角色列表与角色授权关系。

**数据来源**：`DBA_ROLES` + `DBA_ROLE_PRIVS`

| 检查项 | 字段依据 | 风险判断 |
|--------|---------|---------|
| 角色列表 | `DBA_ROLES.ROLE` / `ROLE_ID` / `TYPE` / `SYS_MAINTAINED` | 区分内置角色（YES）与自定义角色（NO） |
| 角色类型 | `DBA_ROLES.TYPE` | NORMAL ROLE / SYSTEM ROLE / OBJECT ROLE |
| 角色授予关系 | `DBA_ROLE_PRIVS.GRANTEE` / `GRANTED_ROLE` / `ADMIN_OPTION` | 谁被授予了什么角色 |
| 管理选项 | `DBA_ROLE_PRIVS.ADMIN_OPTION` | `ADMIN_OPTION='Y'` 表示可转授，关注范围 |

**YashanDB 内置管理角色**（依据 YashanDB 官方文档）：

| 角色名称 | 权限描述 |
|---------|---------|
| DBA | 未开启三权分立时：具有几乎所有权限（除 SHUTDOWN）；开启三权分立时：权限受限制 |
| AUDIT_ADMIN | 管理数据库审计机制（创建审计策略、跟踪分析审计日志等） |
| SECURITY_ADMIN | 为其他账号授权、密钥管理、强制访问控制 |
| SYSDBA | 执行 SHUTDOWN、备份、BUILD |
| SYSOPER | 只具有执行 SHUTDOWN 的权限 |
| SYSBACKUP | 只具有执行备份、BUILD 的权限 |

**YashanDB 内置普通角色**（依据 YashanDB 官方文档）：

| 角色名称 | 权限描述 |
|---------|---------|
| PUBLIC | 默认无任何权限，所有用户都具有 PUBLIC 角色，为该角色授权会影响所有用户 |
| CONNECT | CREATE SESSION 权限 |
| RESOURCE | CREATE TABLE / CREATE SEQUENCE / CREATE PROCEDURE / CREATE TRIGGER / CREATE TYPE |
| SELECT_CATALOG_ROLE | 访问 V$ 与 GV$ 视图的权限 |
| AUDIT_VIEWER | 查看系统审计项视图的权限 |
| LBAC_DBA | 执行行访问控制设置 |
| SYSKM | 执行钱包操作 |

**风险关注点**：
- 高权限角色（DBA / SYSDBA / SYSOPER / SYSBACKUP / SECURITY_ADMIN / AUDIT_ADMIN）分配给普通业务用户
- `ADMIN_OPTION='Y'` 的角色授予（被授予者可转授该角色）
- 不必要角色继承（普通用户拥有过多角色）
- PUBLIC 角色被授予额外权限（影响所有用户）

---

### 三、系统权限检查

检查系统权限授权。

**数据来源**：`DBA_SYS_PRIVS`

| 检查项 | 字段依据 | 风险判断 |
|--------|---------|---------|
| 系统权限授权 | `GRANTEE` / `PRIVILEGE` / `ADMIN_OPTION` | 谁被授予了什么系统权限 |
| 管理选项 | `ADMIN_OPTION` | `ADMIN_OPTION='Y'` 表示可转授 |

**YashanDB 高风险系统权限**（依据 YashanDB 官方文档）：

| 系统权限 | 风险说明 |
|---------|---------|
| ALL PRIVILEGES | 所有的系统权限，最高风险 |
| ALTER SYSTEM | 更改 system 级别参数及设置 |
| ALTER DATABASE | 更改 database 级别参数及设置 |
| CREATE USER | 创建用户 |
| CREATE ROLE | 创建用户自定义角色 |
| GRANT ANY PRIVILEGE | 授予任何系统权限 |
| GRANT ANY OBJECT PRIVILEGE | 授予任何对象权限 |
| SELECT ANY TABLE | 查询任意表（sys schema 除外） |
| INSERT ANY TABLE | 对任意表插入数据（sys schema 除外） |
| UPDATE ANY TABLE | 更新任意表（sys schema 除外） |
| DELETE ANY TABLE | 删除任意表数据（sys schema 除外） |
| CREATE ANY TABLE | 在任意 schema 下创建表（sys schema 除外） |
| DROP ANY TABLE | 删除任意表 |
| DELETE USER | 删除用户 |

**风险关注点**：
- DBA 类高权限（ALL PRIVILEGES 等）授予普通业务用户
- 系统级管理权限（ALTER SYSTEM / ALTER DATABASE / CREATE USER / CREATE ROLE）授予普通业务用户
- `* ANY *` 类权限授予普通业务用户
- `ADMIN_OPTION='Y'` 的系统权限授予（可转授）
- 普通业务用户拥有管理权限

> **注意**：不能因为存在高权限直接判定违规。例如管理员账号拥有 DBA 权限是事实，判断为「具备高权限」，建议「确认是否符合职责分离原则」，不要直接判定违规。必须结合用户类型、使用场景、环境用途综合判断。

---

### 四、对象权限检查

检查表、视图、对象授权。

**数据来源**：`DBA_TAB_PRIVS`

| 检查项 | 字段依据 | 风险判断 |
|--------|---------|---------|
| 对象权限授权 | `GRANTEE` / `OWNER` / `TABLE_NAME` / `TYPE` / `GRANTOR` / `PRIVILEGE` / `GRANTABLE` | 谁对什么对象有什么权限 |
| 对象类型 | `TYPE` | TABLE / VIEW / SEQUENCE / TYPE / PROCEDURE / UDF / PACKAGE |
| 可转授 | `GRANTABLE` | `GRANTABLE='Y'` 表示可转授该对象权限 |

**风险关注点**：
- 普通用户访问敏感对象（如系统表、核心业务表）
- 过度授权（如 ALL PRIVILEGES 授予对象权限）
- `GRANTABLE='Y'` 的对象权限（被授权者可转授）
- 普通用户对 PROCEDURE / UDF / PACKAGE 的执行权限过大

---

### 五、权限继承关系审计

分析用户 → 角色 → 权限的完整链路。

**数据来源**：`DBA_ROLE_PRIVS`（递归查询）+ `DBA_SYS_PRIVS` + `DBA_TAB_PRIVS`

`DBA_ROLE_PRIVS.GRANTEE` 可为用户或角色，通过递归查询（`CONNECT BY` 或递归 `WITH`）可追溯用户经角色继承的全部权限来源。

**审计方法**：
1. 查询用户直接授予的角色：`DBA_ROLE_PRIVS`（`GRANTEE` = 用户名）
2. 递归查询角色嵌套：`DBA_ROLE_PRIVS`（`GRANTEE` = 上一层的 `GRANTED_ROLE`）
3. 查询角色包含的系统权限：`DBA_SYS_PRIVS`（`GRANTEE` = 角色名）
4. 查询角色包含的对象权限：`DBA_TAB_PRIVS`（`GRANTEE` = 角色名）
5. 合并直接权限与角色继承权限，标注权限来源路径

**输出**：权限来源（直接授予 / 经角色继承 / 经角色嵌套继承）

**风险关注点**：
- 角色嵌套过深（角色继承链路过长）
- 权限继承关系复杂（难以追溯权限来源）
- 经角色继承获得的高权限（用户直接权限看似普通，但经角色继承了 DBA 等高权限）

> **注意**：如无法确认角色继承关系（如分布式部署下角色不能授予给另一个角色），应明确说明，不编造结果。

---

## YashanDB 技术依据（全部来自官方文档）

> 所有视图、字段、状态值均依据 YashanDB 官方文档确认，未套用 Oracle / MySQL，未杜撰。

| 维度 | 视图 | 关键官方字段 |
|------|------|------------|
| 用户信息 | `DBA_USERS` | `USERNAME`（VARCHAR(64)）/ `USER_ID`（INTEGER）/ `PASSWORD`（VARCHAR(4000)，加密密文）/ `ACCOUNT_STATUS`（VARCHAR(49)，OPEN / EXPIRED / EXPIRED(GRACE) / LOCKED(TIMED) / LOCKED / EXPIRED & LOCKED 等）/ `LOCK_DATE`（DATE）/ `EXPIRY_DATE`（DATE）/ `DEFAULT_TABLESPACE`（VARCHAR(64)）/ `CREATED`（DATE）/ `AUTHENTICATION_TYPE`（VARCHAR(8)，PASSWORD / EXTERNAL / GLOBAL）/ `LAST_LOGIN`（DATE）/ `PASSWORD_CHANGE_DATE`（DATE）/ `DATABASE_MAINTAINED`（VARCHAR(1)，Y=系统创建 / N=用户创建）/ `PROFILE`（VARCHAR(128)）/ `TEMPORARY_TABLESPACE`（VARCHAR(64)）/ `LOCAL_TEMP_TABLESPACE`（VARCHAR(64)）/ `DEFAULT_TABLESPACE_SET`（VARCHAR(64)，仅分布式有意义）/ `TYPE`（VARCHAR(7)）/ `INITIAL_RSRC_CONSUMER_GROUP`（VARCHAR(22)） |
| 角色信息 | `DBA_ROLES` | `ROLE`（VARCHAR(64)）/ `ROLE_ID`（INTEGER）/ `TYPE`（VARCHAR(11)，NORMAL ROLE / SYSTEM ROLE / OBJECT ROLE）/ `SYS_MAINTAINED`（VARCHAR(3)，YES=数据库自带 / NO=用户创建） |
| 角色授权关系 | `DBA_ROLE_PRIVS` | `GRANTEE`（VARCHAR(64)，接收授权的用户或角色名）/ `GRANTED_ROLE`（VARCHAR(64)，授权的角色名）/ `ADMIN_OPTION`（VARCHAR(1)，Y / N） |
| 系统权限 | `DBA_SYS_PRIVS` | `GRANTEE`（VARCHAR(64），被授权者名）/ `PRIVILEGE`（VARCHAR(64），所授权限名）/ `ADMIN_OPTION`（VARCHAR(1)，Y / N） |
| 对象权限 | `DBA_TAB_PRIVS` | `GRANTEE`（VARCHAR(64），被授权者名）/ `OWNER`（VARCHAR(64)，对象所属用户名）/ `TABLE_NAME`（VARCHAR(64)，对象名）/ `TYPE`（VARCHAR(9)，TABLE / VIEW / SEQUENCE / TYPE / PROCEDURE / UDF / PACKAGE）/ `GRANTOR`（VARCHAR(64)，发起授权者用户名）/ `PRIVILEGE`（VARCHAR(64），所授对象权限名）/ `GRANTABLE`（VARCHAR(1)，Y / N） |
| 数据库信息（上下文） | `V$DATABASE` | `DATABASE_NAME` / `DATABASE_ROLE`（用于确认当前节点角色上下文） |

---

## 风险等级

统一采用四级风险等级：

| 风险等级 | 说明 | 典型场景 |
|---------|------|---------|
| 严重 | 普通业务账号拥有数据库管理员权限、存在未使用但高权限账号 | 普通业务用户拥有 ALL PRIVILEGES / DBA / SYSDBA 角色；长期未使用（`LAST_LOGIN` 为空）但拥有 DBA 权限的账号 |
| 高风险 | 权限范围过大、角色继承过多 | 普通用户拥有 `* ANY *` 类系统权限；角色继承链路过深；`ADMIN_OPTION='Y'` 的高权限授予；PUBLIC 角色被授予额外权限 |
| 关注 | 用户长期未使用、权限配置复杂 | `LAST_LOGIN` 距今较久；账号已过期或锁定；密码长期未修改；权限配置复杂难以追溯 |
| 低风险 | 权限符合角色职责 | 普通业务用户仅拥有 CONNECT / RESOURCE 及必要对象权限；管理员账号拥有 DBA 权限且符合职责分离原则 |

> **规则**：以风险最高的一项作为整体风险等级。如一个用户同时存在多个风险项，整体风险等级取最高级。
>
> **重要**：不能因为存在高权限直接判定违规。必须结合用户类型（系统用户 / 普通用户）、使用场景（管理 / 业务）、环境用途（生产 / 测试）综合判断。例如管理员账号拥有 DBA 权限是事实，应判断为「具备高权限」，建议「确认是否符合职责分离原则」，不直接判定违规。

---

## 表达方式（事实 / 判断 / 建议）

所有结论统一采用「事实 → 判断 → 建议」三层分离的表达方式：

- **事实**：直接来自官方视图字段的当前权限配置状态（如 `DBA_SYS_PRIVS` 中 `GRANTEE='APPUSER'` / `PRIVILEGE='ALL PRIVILEGES'` / `ADMIN_OPTION='Y'`）
- **判断**：基于事实推断的潜在风险（如「普通业务用户拥有 ALL PRIVILEGES，存在高权限风险」），需结合用户类型、使用场景、环境用途综合判断
- **建议**：针对风险给出的整改方向（如「确认是否符合职责分离原则，建议收窄权限至最小必要集」），仅作为参考建议，本技能 **不执行任何权限变更操作**

---

## 输出格式

```
================================
YashanDB 权限审计报告
================================

一、审计范围
数据库：<DATABASE_NAME>
审计时间：<审计执行时间>
审计对象：<用户 / 角色 / 系统权限 / 对象权限 / 权限继承关系>

二、用户安全检查
| 用户 | 状态 | 权限 | 风险 | 建议 |
|------|------|------|------|------|
| <USERNAME> | <ACCOUNT_STATUS> | <直接权限 / 角色概要> | <风险等级> | <整改建议> |

三、角色授权检查
| 角色 | 授权对象 | 风险 | 建议 |
|------|---------|------|------|
| <ROLE> | <GRANTEE 列表> | <风险等级> | <整改建议> |

四、系统权限检查
| 用户/角色 | 权限 | 风险等级 | 依据 |
|----------|------|---------|------|
| <GRANTEE> | <PRIVILEGE> | <风险等级> | <风险依据> |

五、对象权限检查
| 授权者 | 对象 | 权限 | 被授权者 | 风险 |
|--------|------|------|---------|------|
| <GRANTOR> | <OWNER.TABLE_NAME> | <PRIVILEGE> | <GRANTEE> | <风险等级> |

六、风险汇总
| 风险项 | 等级 | 依据 | 建议 |
|--------|------|------|------|
| <风险项名称> | <风险等级> | <风险依据> | <整改建议> |

七、整改建议
<针对性整改建议明细>

八、安全说明
本审计仅执行只读查询，未修改用户、角色和权限。
================================
```

---

## 异常处理
- **无法查询权限视图**：输出「当前账号无权限查看完整权限信息，请提供具备审计权限的账号（需具备查询 DBA_USERS / DBA_ROLES / DBA_ROLE_PRIVS / DBA_SYS_PRIVS / DBA_TAB_PRIVS 的权限，如 DBA 或 SELECT_CATALOG_ROLE 角色）」，不编造结果
- **无法确认角色继承关系**：明确说明「无法确认角色继承关系」（如分布式部署下角色不能授予给另一个角色），不编造权限链路
- **没有权限数据**：不要编造结果，明确说明「未查询到权限数据」
- **视图字段版本差异**：如某视图字段在当前 YashanDB 版本不存在（如 `LAST_LOGIN` / `PASSWORD_CHANGE_DATE` 可能在低版本不存在），应说明该字段不可用，不假设其存在
- **查询失败**：捕获异常，提示检查实例连接与查看权限，不向上抛出原始堆栈
- 单个维度审计失败不影响整体，标记该维度异常后继续其余审计

---

## 输出格式说明
- 结构化输出：审计范围（数据库 / 时间 / 对象）、用户安全检查表、角色授权检查表、系统权限检查表、对象权限检查表、风险汇总表、整改建议、安全说明，全程仅执行只读查询，不执行任何权限变更操作
