---
name: "db-mysql-complex-query-optimize"
description: "MySQL 大分页与复杂查询优化建议技能。核心能力：大偏移分页优化（延迟关联/覆盖索引 keyset 游标分页）、JOIN 顺序与连接算法（NLJ/BKA/Hash Join）建议、聚合与 GROUP BY 优化、CTE 与窗口函数优化建议。适用场景：LIMIT 大偏移慢查询、多表 JOIN 性能差、GROUP BY/DISTINCT 慢、复杂分析 SQL 性能调优。禁用场景：本技能仅产出优化方案与改写建议，不连接数据库执行、不创建索引、不修改数据、不刷新统计信息、不杀会话。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: false
    default: ""
    desc: "MySQL 实例地址（host:port），可选，用于上下文"
  - name: "sql_text"
    type: "string"
    required: true
    default: ""
    desc: "待优化的复杂/大分页 SQL 语句"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 大分页与复杂查询优化

本技能针对大分页与多表复杂查询给出优化方案与等价改写建议，仅产出建议、不执行任何操作。

---

## 核心能力
- 大偏移分页优化：延迟关联（deferred join）、覆盖索引 keyset 游标分页
- JOIN 优化：连接顺序、NLJ/BKA/Hash Join 选择建议
- 聚合优化：GROUP BY / DISTINCT 消除临时表与文件排序
- CTE / 窗口函数优化建议

## 适用场景
- `LIMIT 100000, 10` 类大偏移慢查询
- 多表 JOIN 性能差、驱动表选择不当
- GROUP BY / DISTINCT 触发临时表或文件排序
- 复杂分析 SQL（含 CTE、窗口函数）性能调优

## 禁用场景 / 安全边界
- 仅产出优化方案与改写建议
- 不连接数据库执行、不创建索引、不修改数据
- 不刷新统计信息、不杀会话
- 不调用其它 Skill、仅按需手动触发

---

## 一、大分页优化

```sql
-- 原 SQL：大偏移全表回表
SELECT * FROM orders ORDER BY id LIMIT 100000, 10;

-- 方案A：延迟关联（先通过覆盖索引定位主键，再回表）
SELECT o.* FROM orders o
JOIN (SELECT id FROM orders ORDER BY id LIMIT 100000, 10) t ON o.id = t.id;

-- 方案B：keyset 游标分页（基于上一页最大 id，避免 OFFSET）
SELECT * FROM orders WHERE id > <last_id> ORDER BY id LIMIT 10;
```

## 二、JOIN 优化

```
原则：
- 小表/选择性高的表作驱动表，减少被驱动表扫描次数
- 被驱动表连接列必须有索引（NLJ 才能高效）
- MySQL 8.0 大表 JOIN 可用 Hash Join（EXPLAIN 出现 hash join）
- 开启 BKA：SET optimizer_switch='mrr=on,batched_key_access=on'（需 MRR）
```

```sql
-- 强制连接顺序（仅在优化器选错时谨慎使用）
SELECT /*+ STRAIGHT_JOIN */ ... FROM small s JOIN large l ON s.id = l.s_id;
```

## 三、聚合优化（GROUP BY / DISTINCT）

```sql
-- 避免 filesort：GROUP BY 列与 ORDER BY 列一致且命中索引
-- 冗余排序可去掉 ORDER BY（与 GROUP BY 同序时）
SELECT user_id, COUNT(*) FROM orders GROUP BY user_id;  -- 依赖 (user_id) 索引

-- 用派生表预聚合减少外层计算
SELECT d.user_id, d.cnt, u.name
FROM (SELECT user_id, COUNT(*) cnt FROM orders GROUP BY user_id) d
JOIN users u ON u.id = d.user_id;
```

## 四、CTE / 窗口函数优化

```
- 物化 CTE：MySQL 8.0 默认可能多次物化，重复引用时考虑落地临时表
- 窗口函数避免嵌套，分区/排序列加索引可减少排序开销
- 大结果集排名优先用覆盖索引 + 变量，或限制窗口范围
```

---

## 异常处理
- SQL 解析失败返回结构化错误提示，不暴露底层异常栈。
- 仅产出建议，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式
- 输出：原 SQL、命中瓶颈类型、改写后 SQL（大分页/JOIN/聚合）、预期收益说明。
