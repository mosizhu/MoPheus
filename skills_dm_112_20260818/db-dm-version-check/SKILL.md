---
name: "db-dm-version-check"
description: "达梦数据库只读版本校验技能。①核心能力：查询数据库版本、构建号(BANNER)、实例状态(STATUS)、实例角色(primary/standby/normal)与兼容模式COMPATIBLE_MODE，并解析产品版本位与构建日期，输出结构化版本信息。②适用场景：交付前版本核对、去O迁移前基线确认、补丁与构建号比对、跨节点版本一致性巡检。③禁用场景：不修改任何配置参数、不启停实例、不执行版本升级，自包含、仅只读查询。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host" type: "string" required: true default: "" desc: "达梦实例地址（host:port）"
  - name: "instance_port" type: "integer" required: false default: 5236 desc: "达梦实例端口"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦数据库只读版本校验

> 以只读方式采集达梦实例的版本、构建号、实例状态/角色与兼容模式，输出结构化版本信息。自包含、仅只读查询。

## 核心能力
- 单一职责：版本校验 + 结构化输出。覆盖版本、构建号、实例状态/角色、COMPATIBLE_MODE 四个维度。

## 禁用场景
- 不修改任何配置参数、不启停实例、不执行版本升级；自包含、仅只读查询、单次执行 ≤3s。

## 版本与构建号采集 SQL

```sql
-- 数据库版本与构建号（BANNER 含主版本、构建号与构建日期）
SELECT BANNER FROM V$VERSION;

-- 实例名称、状态、主机与实例号
SELECT INSTANCE_NAME, STATUS, HOST_NAME, INSTANCE_NUMBER
  FROM V$INSTANCE;

-- 兼容模式 COMPATIBLE_MODE（0=不兼容,1=SQL Server,2=MySQL,3=Oracle,4=PostgreSQL）
SELECT PARA_NAME, PARA_VALUE
  FROM V$DM_INI
 WHERE PARA_NAME = 'COMPATIBLE_MODE';

-- 等价写法（系统函数）
SELECT SF_GET_PARA_VALUE(1, 'COMPATIBLE_MODE') AS COMPATIBLE_MODE;

-- 数据库模式与角色（DATABASE_ROLE：PRIMARY/STANDBY/NORMAL；ARCH_MODE 标识是否开启归档）
SELECT NAME, DATABASE_ROLE, OPEN_MODE, ARCH_MODE, CREATE_TIME
  FROM V$DATABASE;
```

## 集群角色补充查询（按拓扑选查，非必须）

```sql
-- 数据守护：主备角色与守护状态
SELECT GROUP_NAME, INSTANCE_NAME, INSTANCE_ROLE, STATUS, MODE
  FROM V$DMWATCHER;

-- 读写分离：分发节点角色
SELECT GROUP_NAME, INSTANCE_NAME, INSTANCE_ROLE, STATUS
  FROM V$RW_SEPARATE;

-- DSC 共享存储集群：节点角色
SELECT EP_NAME, EP_SEQNO, EP_STATUS, INSTANCE_ROLE
  FROM V$DSC_EP_INFO;

-- MPP 大规模并行集群：节点角色
SELECT N_EP, N_NAME, N_ROLE, N_STATUS
  FROM V$MPP_NODE;
```

## COMPATIBLE_MODE 取值映射

| 取值 | 兼容目标 | 去O 可用性 |
|------|---------|-----------|
| 0 | 不兼容（原生达梦语法） | 不适合 |
| 1 | SQL Server | 不适合 |
| 2 | MySQL | 部分 |
| 3 | Oracle | 推荐（去O首选） |
| 4 | PostgreSQL | 部分 |

## 版本号解析

- DM 版本号形如 `DM Database Server 64 V8.1.3.162-Build(2024.07.15)`，其中：
  - 主版本：DM8
  - 次版本/修正：1.3.162
  - 构建号：162（与补丁级别对应）
  - 构建日期：2024.07.15
- 跨节点一致性：生产集群各节点 `BANNER` 与 `COMPATIBLE_MODE` 必须一致，否则存在版本漂移风险。

## 安全边界
- 安全等级 query，纯只读：仅执行 SELECT 与系统函数（V$VERSION / V$INSTANCE / V$DM_INI / V$DATABASE 及其集群视图），不修改任何数据、配置与实例状态，对业务零影响。
- 不依赖、不调用任何其他 Skill；不触发任何写操作（DDL/DML/参数修改/实例启停）。

## 输出模板

```text
# 达梦版本校验报告
> 实例: {instance_host}:{instance_port} | 时间: {timestamp}
- 数据库版本  : {BANNER}
- 实例状态    : {STATUS}  (OPEN=正常)
- 实例角色    : {INSTANCE_ROLE} (primary/standby/normal)
- 兼容模式    : {COMPATIBLE_MODE}  ({兼容目标})
- 数据库角色  : {DATABASE_ROLE}
- 归档模式    : {ARCH_MODE}
- 一致性结论  : 一致/不一致（跨节点时）
```

## 异常处理
- 单条查询失败标记 unknown 后继续，不输出原始异常堆栈。
- 若 V$VERSION 不可访问，提示检查实例是否 OPEN、连接账号是否具备查询系统视图权限。
