---

name: "db-dm-sequence-manage"
description: "达梦序列管理技能。核心能力：CREATE SEQUENCE创建序列、ALTER SEQUENCE调整步长/缓存(MINVALUE/MAXVALUE/CYCLE/CACHE)、当前值与下一值查询(CURRVAL/NEXTVAL)、轻量变更(可回滚DROP SEQUENCE)。适用场景：主键自增生成、分布式ID发号、批量导入序号、多表统一序号。禁用场景：不修改业务表数据、不修改序列所属表结构、不使用NOCACHE承载大并发、不赋予SYSDBA等高危权限、不执行DROP业务对象。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 5236
    desc: "达梦实例端口"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 序列管理

管理达梦序列（SEQUENCE），用于主键自增、分布式 ID 发号与批量导入序号。仅执行轻量、可回滚的序列创建与调整，不修改业务表数据。

## 核心能力
- CREATE SEQUENCE 创建序列
- ALTER SEQUENCE 调整步长/缓存/边界
- 当前值与下一值查询（CURRVAL / NEXTVAL）
- CACHE 设置与并发性能权衡
- 轻量变更，可回滚（DROP SEQUENCE）

## 适用场景
- 主键/唯一键自增生成
- 分布式或批量导入的统一序号发号
- 多表共享序号域
- 替代应用层 UUID、降低冲突

## 禁用场景
- 不修改业务表数据
- 不修改序列所属表结构
- 不使用 NOCACHE 承载大并发（频繁刷盘、性能差）
- 不赋予 SYSDBA / DBA 等高危权限
- 不执行 DROP 业务对象
- 仅建序列/调整序列等轻量可控变更，自包含、单一职责

## 查询现有序列

```sql
-- 查询序列定义
SELECT SEQUENCE_OWNER,
       SEQUENCE_NAME,
       MIN_VALUE,
       MAX_VALUE,
       INCREMENT_BY,
       CYCLE_FLAG,
       CACHE_SIZE,
       LAST_NUMBER
  FROM DBA_SEQUENCES
 WHERE SEQUENCE_OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
 ORDER BY SEQUENCE_OWNER, SEQUENCE_NAME;

-- 查询某 SCHEMA 下序列
SELECT SEQUENCE_NAME,
       INCREMENT_BY,
       CACHE_SIZE,
       LAST_NUMBER
  FROM DBA_SEQUENCES
 WHERE SEQUENCE_OWNER = UPPER('&schema_name')
 ORDER BY SEQUENCE_NAME;
```

## 创建序列

```sql
-- 创建并发友好的自增序列（CACHE 提升并发、减少字典竞争）
CREATE SEQUENCE seq_order_id
  START WITH 1
  INCREMENT BY 1
  MINVALUE 1
  MAXVALUE 999999999999
  NOCYCLE
  CACHE 100;
```

```sql
-- 大步长发号（如每实例错峰，避免多节点冲突）
CREATE SEQUENCE seq_biz_no
  START WITH 1000000
  INCREMENT BY 100
  MINVALUE 1
  MAXVALUE 999999999999
  CYCLE
  CACHE 200;
```

> 说明：CACHE 越大并发性能越好，但实例异常重启会丢失缓存段（序号出现空洞，不保证连续）；若业务强要求连续不可空洞，才考虑 NOCACHE（牺牲并发）。

## 查询当前值 / 下一值

```sql
-- 取下一值（每次调用自增，注意会改变序列状态）
SELECT seq_order_id.NEXTVAL FROM DUAL;

-- 查看当前值（需本会话已调用过 NEXTVAL）
SELECT seq_order_id.CURRVAL FROM DUAL;

-- 查看已分配到的水位（LAST_NUMBER，含缓存）
SELECT SEQUENCE_NAME, LAST_NUMBER, CACHE_SIZE
  FROM DBA_SEQUENCES
 WHERE SEQUENCE_NAME = UPPER('&seq_name');
```

## 调整序列

```sql
-- 调整步长与缓存（ALTER 不可改 START WITH，仅改运行参数）
ALTER SEQUENCE seq_order_id
  INCREMENT BY 2
  CACHE 200;

-- 调整边界与循环
-- ALTER SEQUENCE seq_biz_no MAXVALUE 9999999999999 CYCLE;
```

## 变更前检查清单
1. 确认序列名称与 SCHEMA 不冲突
2. 确认用途（自增主键 / 发号），据此选 CACHE 与步长
3. 确认业务是否可接受序号空洞（决定 CACHE vs NOCACHE）
4. 确认 MAXVALUE 足够、避免溢出
5. 确认不改动任何业务表数据/结构
6. 确认回滚语句（DROP SEQUENCE）已备好
7. 确认不赋予任何高危权限

## 回滚方案

```sql
-- 回滚：删除序列（不影响任何表数据）
-- DROP SEQUENCE &schema_name..&seq_name;
```

## 安全边界
- 安全等级 modify，仅 CREATE/ALTER SEQUENCE 等轻量变更
- 禁止修改业务表数据/结构、禁止 DROP 业务对象
- 禁止授予 SYSDBA/DBA 等高危权限
- 任何变更均提供可回滚 DROP SEQUENCE 方案

## 异常处理
- 序列已存在（-2103）：先校验 DBA_SEQUENCES，确认非误建后再决定重命名或放弃
- CURRVAL 报未初始化：本会话需先调用一次 NEXTVAL
- CACHE 调整后并发仍高：继续上调 CACHE，或评估应用层批量取号
- MAXVALUE 溢出：ALTER 上调 MAXVALUE（NOCYCLE 时）或启用 CYCLE
- 任何异常中止时，以回滚方案 DROP SEQUENCE 恢复初始态

## 输出模板

```json
{
  "skill": "db-dm-sequence-manage",
  "instance": "<instance_host>:<instance_port>",
  "action": "create_sequence",
  "status": "ok",
  "result": {
    "sequence_name": "<schema>.<seq_name>",
    "start_with": 1,
    "increment_by": 1,
    "cache": 100,
    "cycle": "NOCYCLE",
    "rollback_sql": "DROP SEQUENCE <schema>.<seq_name>;"
  }
}
```
