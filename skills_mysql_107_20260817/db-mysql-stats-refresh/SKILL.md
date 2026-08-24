---
name: "db-mysql-stats-refresh"
description: "MySQL 统计信息刷新与直方图维护技能。核心能力：执行 ANALYZE TABLE 刷新表统计信息、创建/删除列直方图（CREATE/DROP HISTOGRAM），低峰期运行、非破坏性、可回滚。适用场景：优化器因统计信息过期导致选错执行计划时刷新、为倾斜列建立直方图提升基数估算。安全边界：本技能为可控轻量变更，内置变更前检查清单与回滚方案；不修改表结构、不修改数据、不重建表、不执行 OPTIMIZE/碎片整理。禁用场景：不在业务高峰期对大表执行 ANALYZE TABLE；不执行 OPTIMIZE TABLE/碎片整理；不修改表结构与数据。"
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
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 统计信息刷新与直方图维护

本技能刷新表统计信息、维护列直方图，帮助优化器获得准确基数估算；非破坏性、可回滚、低峰期执行。

---

## 核心能力
- `ANALYZE TABLE` 刷新表/索引统计信息
- `CREATE HISTOGRAM` / `DROP HISTOGRAM` 维护列直方图
- 判断统计信息是否过期、是否需要直方图

## 适用场景
- 优化器因统计过期选错索引/执行计划
- 倾斜分布列基数估算偏差大，建立直方图提升估算精度
- 大批量数据导入/删除后校准统计

## 禁用场景 / 安全边界
- 不修改表结构、不修改数据
- 不重建表、不执行 OPTIMIZE/碎片整理
- 不调用其它 Skill、仅按需手动触发、低峰期执行

---

## 操作清单（modify，必须前置）

### 变更前检查清单
1. 实例状态：`SHOW STATUS LIKE 'Uptime'` → Uptime > 0
2. 当前统计：`SHOW INDEX FROM <table>`、`information_schema.COLUMN_STATISTICS` → 记录现状
3. 负载：`SHOW STATUS LIKE 'Threads_running'` → 低峰期（< 阈值）
4. 复制：主从无大延迟或已暂停复制（ANALYZE 在从库可能阻塞）
5. 备份：24h 内有有效备份

### 执行（非破坏性）
```sql
-- 刷新表统计信息（默认采样子表，轻量）
ANALYZE TABLE <schema>.<table>;

-- 刷新并写入持久统计（可选，避免重启后失效）
ANALYZE TABLE <schema>.<table> UPDATE HISTOGRAM ON <col> WITH 100 BUCKETS;

-- 为倾斜列建立直方图（100 桶）
ANALYZE TABLE <schema>.<table> UPDATE HISTOGRAM ON <col> WITH 100 BUCKETS;

-- 查看直方图
SELECT COLUMN_NAME,
       HISTOGRAM->>'$.data-type' AS data_type,
       HISTOGRAM->>'$.last-updated' AS last_updated
FROM information_schema.COLUMN_STATISTICS
WHERE SCHEMA_NAME = '<schema>' AND TABLE_NAME = '<table>';
```

### 回滚方案
```sql
-- 直方图可随时删除回滚（不影响数据）
ANALYZE TABLE <schema>.<table> DROP HISTOGRAM ON <col>;

-- 统计信息刷新本身非破坏性，无需回滚；如估算变差可重新 ANALYZE
```

### 变更后验证
```sql
-- 对比刷新前后同一慢查询的执行计划是否改善
EXPLAIN <原慢查询>;
-- 确认直方图存在
SELECT * FROM information_schema.COLUMN_STATISTICS
WHERE SCHEMA_NAME = '<schema>' AND TABLE_NAME = '<table>';
```

---

## 注意事项
- `ANALYZE TABLE` 在 InnoDB 上对大表会触发少量采样，建议在低峰执行。
- 直方图针对单列、对 `=`/`IN`/范围估算有效；联合分布仍需索引。
- 持久统计（`innodb_stats_persistent=ON`）下统计不会因重启丢失。

---

## 异常处理
- 刷新失败返回结构化错误提示，不暴露原始异常栈。
- 大表 ANALYZE 超时提示低峰重试，不自动循环。
- 仅按需手动触发，无常驻逻辑。

## 输出格式
- 输出：执行的 ANALYZE/HISTOGRAM 语句、是否低峰、回滚语句、验证方式。
