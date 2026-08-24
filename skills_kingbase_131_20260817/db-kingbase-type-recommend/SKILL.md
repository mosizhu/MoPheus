---
name: db-kingbase-type-recommend
description: "字段类型选型建议：依据业务语义与数据特征推荐 Kingbase 最适字段类型（数值精度、时间带时区、文本、JSON、大对象）并给出长度/精度/字符集配置。适用场景：新建表字段类型决策、存量表类型膨胀或不当选型审查、Oracle/PG 迁移到 Kingbase 的类型映射核对。禁用场景：不执行 ALTER TABLE 改类型、不改表结构、不重建索引、不迁移数据。"
version: v1.0.0
tags:
  - "db-query"
params:
  - name: instance_host
    type: string
    description: "目标 Kingbase 实例主机"
    required: false
  - name: db_name
    type: string
    description: "目标数据库名"
    required: false
  - name: port
    type: int
    description: "端口，默认 54321"
    required: false
support_db: kingbase
safe_level: query
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 字段类型选型建议

## 一、选型决策框架

```
业务语义 → 值域与精度 → 查询/写入模式 → 类型候选 → 存储与索引代价 → 最终类型
   │            │              │              │            │
 金额/计数   范围/小数位    等值/范围/全文   numeric/text  行宽/索引   text vs varchar(n)
 时间事件   时区要求       排序/区间        timestamp/tz  toast/io   带时区与否
 半结构     读写比        键值查询         json vs jsonb gin索引   写入/查询取舍
```

## 二、数值类型选型

| 类型 | 存储 | 范围 | 适用 | 反例 |
|------|------|------|------|------|
| SMALLINT | 2B | -32768~32767 | 状态码/枚举 | 大计数 |
| INTEGER | 4B | ±21亿 | 行数/外键 | 金额（精度丢失） |
| BIGINT | 8B | ±9E18 | 自增主键/流水号 | 小值域浪费 |
| NUMERIC(p,s) | 变长 | 自定义 | 金额/利率/精确小数 | 仅整数计数 |
| REAL/DOUBLE | 4B/8B | 浮点 | 度量/统计 | 金额（舍入误差） |

```sql
-- 金额必须 NUMERIC 固定精度，禁止用 FLOAT/DOUBLE
amount            NUMERIC(12,2) NOT NULL CHECK (amount >= 0);
-- 比例/利率若需精确用 NUMERIC，统计聚合可用 REAL
interest_rate     NUMERIC(8,6);
-- 自增主键推荐 BIGINT IDENTITY（见 sequence-strategy-advisor）
order_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY;
```

## 三、字符类型选型

| 类型 | 上限 | 适用 | 说明 |
|------|------|------|------|
| CHAR(n) | 定长 | 定长码（如国标码） | 不足补空格，少用 |
| VARCHAR(n) | 1GB | 有长度约束的字段 | n 是约束非存储上限 |
| TEXT | 1GB | 长文本/备注/JSON 原文 | 与 VARCHAR 性能无差 |

```sql
username    VARCHAR(50)  NOT NULL;   -- 有业务长度约束
remark      TEXT;                    -- 无约束长文本
-- Kingbase VARCHAR 无 4KB 限制（区别于 Oracle VARCHAR2 默认 4000）
```

## 四、时间类型选型

| 类型 | 带时区 | 适用 | 注意 |
|------|--------|------|------|
| DATE | 否 | 生日/账期 | 仅日期 |
| TIMESTAMP | 否 | 业务发生时间（本地时区统一） | 不存时区 |
| TIMESTAMPTZ | 是 | 跨时区事件/审计 | 存 UTC，读时转换 |
| TIME | 否 | 时刻（如营业时间） | - |

```sql
created_at   TIMESTAMP    DEFAULT CURRENT_TIMESTAMP;     -- 本地统一时区场景
login_at     TIMESTAMPTZ  DEFAULT CURRENT_TIMESTAMP;     -- 多时区/全球化
order_date   DATE         NOT NULL;                      -- 仅日期
```

## 五、布尔 / UUID / 枚举

```sql
is_deleted   BOOLEAN      NOT NULL DEFAULT FALSE;
tenant_uuid  UUID         NOT NULL DEFAULT gen_random_uuid();
-- 枚举推荐“码表 + CHECK”而非 PG enum 类型（易扩展、易迁移）
status       VARCHAR(20)  NOT NULL CHECK (status IN ('pending','paid','closed'));
```

## 六、JSON 类型（概览，详见 jsonb-usage-advisor）

| 类型 | 存储 | 索引 | 写入 | 查询 |
|------|------|------|------|------|
| JSON | 文本原样 | 仅表达式索引 | 快 | 慢（须解析） |
| JSONB | 拆解二进制 | 支持 GIN | 略慢 | 快（免解析） |

```sql
ext_attr     JSONB;        -- 推荐：需键值查询/包含判断
raw_payload  JSON;         -- 仅存储回放、不查询
```

## 七、二进制 / 大对象

```sql
avatar       BYTEA;        -- 小文件（<1MB 推荐），随行存储
-- 大文件（>数 MB）建议存对象存储，库内仅存 URL；
-- 历史 Oracle BLOB/CLOB 迁移到 Kingbase 用 BYTEA/TEXT 替代，避免 OID 大对象维护成本
```

## 八、与 Oracle / PostgreSQL 关键差异

| 维度 | Oracle | Kingbase(PG 兼容) | Kingbase(Oracle 兼容模式) |
|------|--------|-------------------|---------------------------|
| 数值 | NUMBER(p,s) | NUMERIC(p,s) | NUMBER(p,s) 兼容 |
| 字符 | VARCHAR2(4000) 默认 | VARCHAR/TEXT 最大 1GB | VARCHAR2 兼容 |
| 日期 | DATE 含时分秒 | DATE 仅日期；用 TIMESTAMP | DATE 含时分秒（兼容） |
| 布尔 | 无（NUMBER(1)） | BOOLEAN 原生 | BOOLEAN 原生 |
| 自增 | SEQUENCE/IDENTITY(12c) | IDENTITY/SERIAL | IDENTITY/SEQUENCE |
| 大对象 | BLOB/CLOB | BYTEA/TEXT | BYTEA/TEXT |
| 当前时间 | SYSDATE | CURRENT_TIMESTAMP | SYSDATE 兼容 |
| 系统视图 | DBA_* | sys_* 前缀 | sys_* 前缀 |

> 注意：Kingbase 系统视图/函数为 `sys_` 前缀（等同 PG 的 `pg_`），如 `sys_tables`、`sys_indexes`。Oracle 兼容模式下可使用 VARCHAR2、NUMBER、SYSDATE、DUAL。

## 九、不当选型反模式

| 反模式 | 风险 | 建议 |
|--------|------|------|
| 金额用 DOUBLE | 舍入误差、对账不平 | NUMERIC(p,s) |
| 所有字符串用 TEXT 无长度 | 失去约束、脏数据 | 有界字段用 VARCHAR(n) |
| 时间用 DATE 存“下单时刻” | 丢失时分秒 | TIMESTAMP |
| 全局用 VARCHAR(4000) | 失去语义约束 | 按业务长度定 n |
| 大文件塞 BYTEA | TOAST 膨胀、备份慢 | 存对象存储 + URL |
