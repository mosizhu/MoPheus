---
name: "db-dm-oracle-compat-check"
description: "达梦去O(Oracle)兼容性检查技能（只读）。①核心能力：核查COMPATIBLE_MODE是否置为Oracle(3)、PL/SQL存储过程/函数/包/触发器、序列、分区表、闪回、物化视图、同义词、DBLINK等Oracle对象兼容能力，比对系统函数与SQL语法差异（NVL/SYSDATE/DECODE/ROWNUM/CONNECT BY/MERGE等），核查字符集，输出兼容矩阵与迁移风险等级。②适用场景：去Oracle国产化替代前的兼容性评估、PL/SQL对象盘点、迁移改造量评估、去O可行性(Go/No-Go)判断。③禁用场景：不执行结构迁移与数据搬迁、不修改源库或目标库任何配置、不启停实例、不破坏业务数据，自包含、仅只读查询。"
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
# 达梦去O(Oracle)兼容性检查

> 以只读方式评估达梦对 Oracle 的兼容基线，盘点 Oracle 特有对象、比对函数/语法差异、核查字符集，输出兼容矩阵与迁移风险等级。自包含、仅只读查询。

## 核心能力
- 单一职责：去O兼容性评估 + 风险分级。覆盖兼容模式、对象兼容、函数/语法差异、字符集四大维度。

## 禁用场景
- 不执行结构迁移与数据搬迁、不修改源库或目标库任何配置、不启停实例、不破坏业务数据；自包含、仅只读查询、单次执行 ≤5s。

## 一、兼容模式与字符集检查

```sql
-- 兼容模式（必须=3 Oracle 才能平滑去O）
SELECT SF_GET_PARA_VALUE(1, 'COMPATIBLE_MODE') AS COMPATIBLE_MODE;

-- 字符集相关参数（CHARSET: 0=GB18030,1=UTF-8,2=国标；UNICODE_FLAG 同义）
SELECT PARA_NAME, PARA_VALUE
  FROM V$DM_INI
 WHERE PARA_NAME IN ('CHARSET', 'UNICODE_FLAG', 'LENGTH_IN_CHAR', 'COMPATIBLE_MODE');
```

> 注意：COMPATIBLE_MODE 与 CHARSET 在建库后不可改，必须建库前定稿；去O务必 COMPATIBLE_MODE=3 且字符集与源 Oracle 一致（通常 UTF-8 / AL32UTF8）。

## 二、Oracle 特有对象盘点（在 COMPATIBLE_MODE=3 下可用 user_*/dba_* 视图）

```sql
-- PL/SQL 存储过程/函数/包/触发器/物化视图/同义词等对象计数
SELECT OBJECT_TYPE, COUNT(*) AS CNT
  FROM USER_OBJECTS
 WHERE OBJECT_TYPE IN ('PROCEDURE','FUNCTION','PACKAGE','PACKAGE BODY',
                       'TRIGGER','MATERIALIZED VIEW','SYNONYM','TYPE')
 GROUP BY OBJECT_TYPE
 ORDER BY OBJECT_TYPE;

-- 序列
SELECT SEQUENCE_NAME, MIN_VALUE, MAX_VALUE, INCREMENT_BY, LAST_NUMBER
  FROM USER_SEQUENCES
 ORDER BY SEQUENCE_NAME;

-- 分区表清单
SELECT TABLE_NAME, PARTITIONING_TYPE
  FROM USER_PART_TABLES
 ORDER BY TABLE_NAME;

-- 闪回能力开关（ENABLE_FLASHBACK=1 且 UNDO_RETENTION>0 才可用）
SELECT PARA_NAME, PARA_VALUE
  FROM V$DM_INI
 WHERE PARA_NAME IN ('ENABLE_FLASHBACK', 'UNDO_RETENTION');

-- DBLINK
SELECT OWNER, DB_LINK, USERNAME, HOST
  FROM DBA_DB_LINKS;
```

## 三、系统函数与 SQL 语法差异（Oracle → 达梦，COMPATIBLE_MODE=3）

| Oracle | 达梦(COMPATIBLE_MODE=3) | 备注 |
|--------|------------------------|------|
| NVL(a,b) | NVL(a,b) / COALESCE(a,b) | 直接兼容 |
| SYSDATE | SYSDATE / SYSTIMESTAMP | 直接兼容 |
| DECODE(...) | DECODE(...) / CASE WHEN | 直接兼容 |
| ROWNUM 伪列分页 | ROWNUM / LIMIT..OFFSET / row_number() | 直接兼容 |
| START WITH..CONNECT BY | 支持层次查询 | 直接兼容 |
| MERGE INTO | MERGE INTO | 直接兼容 |
| DUAL 表 | 支持 | 直接兼容 |
| ADD_MONTHS | 支持 | 直接兼容 |
| 外连接 a.id(+)=b.id | 支持 (+) 语法 / LEFT JOIN | 直接兼容 |
| 空串=NULL 语义 | 与 Oracle 一致（需确认 LENGTH_IN_CHAR） | 需验证 |
| ROWID | 不原生支持 | 用主键替代 |
| 专有包 DBMS_* | 部分支持 | 高危差异点 |

## 四、兼容矩阵与迁移风险等级

| 维度 | 检测项 | 风险等级 | 结论 |
|------|--------|---------|------|
| 兼容模式 | COMPATIBLE_MODE=3 | 低 | 通过/不通过 |
| 字符集 | 与源 Oracle 一致 | 低 | 通过/不通过 |
| PL/SQL | 过程/函数/包/触发器 | 中 | 语法适配量 |
| 对象 | 序列/分区/物化视图/同义词 | 中 | 转换量 |
| 闪回 | ENABLE_FLASHBACK | 中 | 能力核对 |
| 函数 | 差异函数改写 | 中 | 改写量 |
| DBLINK | 异构链接 | 高 | 重改造 |
| 专有包 | DBMS_* 差异 | 高 | 人工重写 |

## 五、安全边界
- 安全等级 query，纯只读：仅执行 SELECT 与系统函数读取（V$DM_INI / USER_OBJECTS / USER_SEQUENCES / USER_PART_TABLES / DBA_DB_LINKS 等），不修改任何数据、配置与实例状态，对源库/目标库零影响。
- 不依赖、不调用任何其他 Skill；任何结构迁移/数据搬迁/配置修改均超出本技能范围。

## 六、迁移风险总评输出模板

```text
# 达梦去O兼容性评估报告
> 实例: {instance_host}:{instance_port} | 时间: {timestamp}
- 兼容模式     : {COMPATIBLE_MODE} (3=Oracle 推荐)
- 字符集       : {CHARSET}
- 自动兼容对象 : {cnt} (普通表/视图/索引)
- 轻改造对象   : {cnt} (序列/分区/物化视图)
- 中改造对象   : {cnt} (过程/函数/触发器/包)
- 重改造对象   : {cnt} (DBLINK/专有包/ROWID)
- 总体风险等级 : 低 / 中 / 高
- Go/No-Go    : 可迁移 / 需评估 / 暂缓
```

## 异常处理
- 单条查询失败标记 unknown 后继续，不输出原始异常堆栈。
- 若 USER_OBJECTS / USER_SEQUENCES 等视图不可用，先确认 COMPATIBLE_MODE=3 与当前用户是否已授权查询相应数据字典。
