---
name: "db-mysql-sql-rewrite"
description: "MySQL SQL 审查与重写技能。核心能力：对给定 SQL 做规范检查（禁止 SELECT *、避免隐式类型转换、避免前导%模糊匹配、避免对列使用函数、检查缺失 WHERE 等）并生成优化后的 SQL 文本。适用场景：开发提交 SQL 前的合规审查、性能敏感 SQL 的等价重写建议、索引友好改写。禁用场景：本技能仅产出改写后的 SQL 文本与建议，不连接数据库执行、不创建/删除索引、不改表结构、不修改数据、不刷新统计信息。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL 实例地址（host:port），用于上下文与可选的对象探查"
  - name: "sql_text"
    type: "string"
    required: true
    default: ""
    desc: "待审查/重写的 SQL 语句"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL SQL 审查与重写

本技能对给定 SQL 做规范检查并产出等价重写后的 SQL 文本，仅输出建议、不连接数据库执行任何操作。

---

## 核心能力
- SQL 规范检查清单（SELECT *、隐式类型转换、前导%、列上函数、缺失 WHERE、OR 滥用等）
- 等价重写建议，生成索引友好的优化后 SQL 文本

## 适用场景
- 开发提交 SQL 前的合规审查
- 性能敏感 SQL 的等价重写建议
- 将非索引友好的写法改写为可利用索引的写法

## 禁用场景 / 安全边界
- 仅产出改写后的 SQL 文本与建议
- 不连接数据库执行、不创建/删除索引
- 不改表结构、不修改数据、不刷新统计信息
- 不调用其它 Skill、不自动修复、仅按需手动触发

---

## 一、规范检查清单

| 检查项 | 问题 | 重写方向 |
|--------|------|---------|
| SELECT * | 返回冗余列、无法覆盖索引 | 显式列出所需列 |
| 隐式类型转换 | WHERE int_col = '123' 导致索引失效 | 保持类型一致 |
| 前导 % | LIKE '%abc' 无法用索引 | 全文索引 / 反向索引 / 后缀存储 |
| 列上函数 | WHERE YEAR(created_at)=2024 失效 | 改为范围查询或函数索引 |
| 缺失 WHERE | 全表扫描 | 补充过滤条件 |
| OR 滥用 | 导致索引失效 | 改为 UNION ALL |
| NOT IN 大集 | 性能差 | NOT EXISTS / LEFT JOIN ... IS NULL |
| 大偏移分页 | LIMIT 100000,10 | 延迟关联 / keyset（复杂查询优化由专项技能负责） |

---

## 二、执行逻辑

1. 解析 SQL，逐项套用规范检查清单，标记命中项与原因。
2. 对命中项给出等价改写，保持结果集一致。
3. 输出：原 SQL、问题清单、改写后 SQL、预期收益说明。

---

## 三、重写示例

```sql
-- 原 SQL：隐式转换 + 列上函数 + SELECT *
SELECT * FROM orders WHERE user_id = '1001' AND YEAR(create_time) = 2024;

-- 改写后：类型一致 + 范围查询 + 显式列
SELECT id, user_id, amount, create_time
FROM orders
WHERE user_id = 1001
  AND create_time >= '2024-01-01' AND create_time < '2025-01-01';
```

```sql
-- 原 SQL：OR 导致索引失效
SELECT id FROM t WHERE a = 1 OR b = 2;

-- 改写后：UNION ALL
SELECT id FROM t WHERE a = 1
UNION ALL
SELECT id FROM t WHERE b = 2 AND a <> 1;
```

---

## 异常处理
- SQL 解析失败时返回明确的结构化错误提示，不暴露底层异常栈。
- 仅产出文本，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式
```
【规范问题】
1. 隐式类型转换：user_id 列与字符串比较 → 索引失效
2. 列上函数：YEAR(create_time) → 索引失效

【改写后 SQL】
SELECT id, user_id, amount, create_time
FROM orders
WHERE user_id = 1001
  AND create_time >= '2024-01-01' AND create_time < '2025-01-01';

【预期收益】消除隐式转换与列上函数，可命中 (user_id, create_time) 复合索引，避免全表扫描。
```
