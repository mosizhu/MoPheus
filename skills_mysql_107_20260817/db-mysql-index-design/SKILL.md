---
name: "db-mysql-index-design"
description: "MySQL 索引设计与创建技能（索引创建唯一 owner）。核心能力：依据查询模式设计联合/覆盖索引、函数索引、隐藏（INVISIBLE）索引、降序索引，利用 ICP/MRR 优化，提供 INVISIBLE 切换与回滚方案；大表创建建议采用 pt-osc/gh-ost 在线变更。适用场景：为慢查询补齐缺失索引、A/B 测试索引（INVISIBLE）、优化联合索引顺序、消除回表。安全边界：本技能为可控轻量变更，内置变更前检查清单与回滚方案；不删除业务关键索引、不执行数据销毁；与 db-mysql-ddl-simple-modify 去重（结构类 DDL 由其负责，索引创建归本技能唯一负责）。禁用场景：不执行数据销毁、不删除业务关键索引；大表加索引须走 pt-osc/gh-ost 在线变更；索引创建不替代表结构重构（归 db-mysql-schema-refactor-design）。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL 实例地址（host:port）"
  - name: "table_name"
    type: "string"
    required: true
    default: ""
    desc: "目标表名，建议 schema.table 格式"
  - name: "query_pattern"
    type: "string"
    required: true
    default: ""
    desc: "典型查询模式描述或 SQL，用于索引设计依据（如 WHERE a=? AND b>? ORDER BY c）"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 索引设计与创建

本技能依据查询模式设计索引并执行创建，是**索引创建的唯一 owner**；与 db-mysql-ddl-simple-modify 去重（结构类 DDL 归其负责）。所有变更可控、可逆、可回滚。

---

## 核心能力
- 联合索引设计（最左匹配原则）、覆盖索引消除回表
- 函数索引、隐藏（INVISIBLE）索引、降序索引
- 利用索引下推（ICP）、Multi-Range Read（MRR）优化
- INVISIBLE 切换做 A/B 测试，提供回滚方案
- 大表在线变更建议（pt-osc / gh-ost）

## 适用场景
- 为慢查询补齐缺失索引
- A/B 测试新索引（INVISIBLE 先行，验证后再 VISIBLE）
- 优化联合索引列顺序、扩展为覆盖索引
- 为表达式查询建立函数索引

## 禁用场景 / 安全边界
- 不删除业务关键索引（删除须单独评估与双重确认）
- 不执行数据销毁、不重建全表
- 大表在线 DDL 不在此技能执行：大表加索引仅产出方案，交由 db-mysql-online-ddl-plan 技能负责，本技能不直接 ALTER 大表
- 不调用其它 Skill、仅按需手动触发、低峰期执行

---

## 操作清单（modify，必须前置）

### 变更前检查清单
1. 实例状态：`SHOW STATUS LIKE 'Uptime'` → Uptime > 0
2. 表大小：`SELECT ROUND((data_length+index_length)/1024/1024,2) FROM information_schema.tables WHERE ...` → 记录大小用于选择算法
3. 现有索引：`SHOW INDEX FROM <table>` → 确认无重复/冗余索引
4. 活跃事务：`SELECT COUNT(*) FROM information_schema.innodb_trx` → 接近 0
5. 复制状态：主从无大延迟或已暂停复制
6. 备份：24h 内有有效备份

### 执行（小表可直接 INPLACE；大表仅出方案，不在此技能执行）

> **大表在线 DDL 边界（Moclaw 铁律）**：本技能 `safe_level=modify` 仅覆盖**小表**索引创建的直接执行（INPLACE，不锁表）。当目标表为**大表**（数据量大、在线变更风险高）时，本技能**仅产出索引 DDL 方案 / 命令文本，不直接执行**任何 `ALTER TABLE ... ADD INDEX` 在线变更，须交由 `db-mysql-online-ddl-plan` 技能负责出方案，再由在线变更流程（pt-osc / gh-ost）实施。下方小表命令可直接执行；大表命令仅作方案文本，不得在本技能内直接运行。

**小表（可直接执行，INPLACE 不锁表）**：
```sql
-- 联合/覆盖索引（小表，INPLACE 不锁表，可直接执行）
ALTER TABLE <schema>.<table>
  ADD INDEX idx_ab_c (a, b, c),
  ALGORITHM=INPLACE, LOCK=NONE;

-- 函数索引
ALTER TABLE <schema>.<table>
  ADD INDEX idx_lower_email ((LOWER(email))),
  ALGORITHM=INPLACE, LOCK=NONE;

-- 降序索引
ALTER TABLE <schema>.<table>
  ADD INDEX idx_created_desc (created_at DESC, status ASC),
  ALGORITHM=INPLACE, LOCK=NONE;

-- A/B 测试：先建不可见索引
ALTER TABLE <schema>.<table>
  ADD INDEX idx_test (a, b) INVISIBLE,
  ALGORITHM=INPLACE, LOCK=NONE;

-- 会话级验证（仅验证，不全局生效）
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN SELECT ...;

-- 确认有效后启用 / 无效则删除
ALTER TABLE <schema>.<table> ALTER INDEX idx_test VISIBLE;
-- 或：ALTER TABLE <schema>.<table> DROP INDEX idx_test;
```

**大表（仅出方案，不在此技能执行，转交 `db-mysql-online-ddl-plan`）**：
```
-- 以下为方案文本示例：本技能不直接执行，交由 db-mysql-online-ddl-plan 出方案后由 pt-osc/gh-ost 实施
-- pt-osc: pt-online-schema-change --alter "ADD INDEX idx_ab_c (a,b,c)" D=<schema>,t=<table> --execute
-- gh-ost: gh-ost --database=<schema> --table=<table> --alter="ADD INDEX idx_ab_c (a,b,c)" --execute
```

### 回滚方案
```sql
-- 任一新建索引均可直接删除回滚
ALTER TABLE <schema>.<table> DROP INDEX idx_ab_c;
ALTER TABLE <schema>.<table> DROP INDEX idx_test;
```
- INVISIBLE 索引可先 `ALTER INDEX ... INVISIBLE` 退回不可见，再择机 DROP，风险最低。

### 变更后验证
```sql
SHOW INDEX FROM <schema>.<table>;
EXPLAIN <原慢查询>;   -- 确认命中新索引
```

---

## 设计原则速查
- **最左匹配**：联合索引 (a,b,c) 支持 a / (a,b) / (a,b,c) 前缀查询，跳过中间列则失效。
- **覆盖索引**：将查询所需列纳入索引，避免回表（Extra: Using index）。
- **ICP**：索引条件下推到存储引擎层过滤，减少回表（Extra: Using index condition）。
- **MRR**：将随机 IO 转为顺序 IO，提升范围查询效率（optimizer_switch='mrr=on'）。
- **选择性**：高区分度列放联合索引前面。

---

## 异常处理
- 变更失败（如锁等待超时、Duplicate key）立即回滚，输出结构化错误提示，不暴露原始异常栈。
- 大表 DDL 请求一律拒绝在本技能直接执行，提示转交 db-mysql-online-ddl-plan 出方案，再由 pt-osc/gh-ost 在线实施。
- 单次执行耗时受表大小影响，但仅按需手动触发，无循环轮询、无常驻逻辑。

## 输出格式
- 输出：推荐的索引 DDL、依据（查询模式）、算法选择（INPLACE / pt-osc）、回滚 DDL、验证方式。
