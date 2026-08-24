---
name: "db-kingbase-sql-rewrite"
description: "Kingbase SQL审查与重写技能。检查SELECT *、隐式类型转换、LIKE前导%、列上函数、缺失WHERE等SQL规范问题，生成优化后的SQL文本。注意Kingbase的Oracle兼容模式特性。适用场景：日常运维与故障排查中对应场景的查询/分析与方案输出。禁用场景：仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据"
version: "v1.0.0"
tags:
  - "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标Kingbase实例地址"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---

# Kingbase SQL 审查与重写

## 一、审查规则矩阵

| 规则编号 | 规则名称 | 风险等级 | 说明 |
|---------|---------|---------|------|
| R001 | SELECT * 使用 | WARNING | 查询不必要列，增加IO与内存消耗 |
| R002 | 隐式类型转换 | WARNING | 导致索引失效，可能产生错误结果 |
| R003 | LIKE前导% | WARNING | 无法使用索引，全表扫描 |
| R004 | 列上使用函数 | WARNING | 索引失效，需建函数索引或改写 |
| R005 | 缺失WHERE条件 | CRITICAL | 全表扫描/全表更新，高风险 |
| R006 | OR条件替代UNION | INFO | 可能影响优化器选择 |
| R007 | NOT IN使用 | WARNING | NULL值处理问题，建议NOT EXISTS |
| R008 | DISTINCT滥用 | INFO | 可能掩盖JOIN逻辑问题 |
| R009 | 子查询未展开 | WARNING | 影响优化器选择JOIN策略 |
| R010 | ROWNUM误用(Oracle模式) | WARNING | Oracle兼容模式下的分页问题 |
| R011 | 未使用绑定变量 | WARNING | 硬解析开销 |
| R012 | 大表无分页 | WARNING | 内存溢出风险 |

## 二、规则详解与重写示例

### R001: SELECT * 使用

```sql
-- 问题SQL
SELECT * FROM orders WHERE order_date >= '2026-01-01';

-- 重写后（仅查询必要列）
SELECT order_id, customer_id, order_date, total_amount
FROM orders
WHERE order_date >= '2026-01-01';
```

### R002: 隐式类型转换

```sql
-- 问题SQL：order_no为VARCHAR类型，传入数值导致隐式转换
SELECT * FROM orders WHERE order_no = 10086;

-- 重写后（使用字符串字面量）
SELECT * FROM orders WHERE order_no = '10086';

-- 问题SQL：status为INT类型，传入字符串
SELECT * FROM orders WHERE status = '1';

-- 重写后
SELECT * FROM orders WHERE status = 1;
```

### R003: LIKE前导%

```sql
-- 问题SQL：前导%无法使用索引
SELECT * FROM customers WHERE customer_name LIKE '%张';

-- 重写方案1：如有后缀索引需求，创建反转函数索引
CREATE INDEX idx_customer_name_reverse ON customers (reverse(customer_name));
SELECT * FROM customers WHERE reverse(customer_name) LIKE reverse('张') || '%';

-- 重写方案2：使用全文检索（Kingbase支持）
SELECT * FROM customers WHERE to_tsvector('simple', customer_name) @@ to_tsquery('simple', '张');
```

### R004: 列上使用函数

```sql
-- 问题SQL：函数操作列导致索引失效
SELECT * FROM orders WHERE EXTRACT(YEAR FROM order_date) = 2026;

-- 重写后（使用范围查询）
SELECT * FROM orders
WHERE order_date >= '2026-01-01' AND order_date < '2027-01-01';

-- 问题SQL：UPPER函数
SELECT * FROM users WHERE UPPER(username) = 'ADMIN';

-- 重写方案1：创建函数索引
CREATE INDEX idx_users_username_upper ON users (UPPER(username));

-- 重写方案2：使用COLLATE（如排序规则支持大小写不敏感）
```

### R005: 缺失WHERE条件

```sql
-- 问题SQL：无WHERE全表更新/删除
DELETE FROM orders;  -- CRITICAL!
UPDATE orders SET status = 1;  -- CRITICAL!

-- 重写后（必须加WHERE条件）
DELETE FROM orders WHERE order_date < '2025-01-01' AND status = 'cancelled';
UPDATE orders SET status = 1 WHERE order_date = CURRENT_DATE;
```

### R007: NOT IN 使用

```sql
-- 问题SQL：NOT IN遇到NULL值会返回空结果
SELECT * FROM orders
WHERE customer_id NOT IN (SELECT customer_id FROM blacklist);

-- 重写后（使用NOT EXISTS，正确处理NULL）
SELECT * FROM orders o
WHERE NOT EXISTS (
    SELECT 1 FROM blacklist b WHERE b.customer_id = o.customer_id
);
```

### R009: 子查询未展开

```sql
-- 问题SQL：子查询可能影响优化器选择
SELECT * FROM orders o
WHERE o.customer_id IN (
    SELECT customer_id FROM customers WHERE status = 'active'
);

-- 重写后（使用JOIN，优化器更灵活）
SELECT o.*
FROM orders o
INNER JOIN customers c ON o.customer_id = c.customer_id
WHERE c.status = 'active';
```

### R010: Oracle兼容模式下的ROWNUM

```sql
-- Oracle兼容模式下的分页问题
-- 问题SQL：ROWNUM可能产生错误结果
SELECT * FROM orders WHERE ROWNUM <= 10 ORDER BY order_date DESC;

-- 重写后（先排序再分页）
SELECT * FROM (
    SELECT * FROM orders ORDER BY order_date DESC
) WHERE ROWNUM <= 10;

-- 或使用标准SQL分页（推荐）
SELECT * FROM orders ORDER BY order_date DESC LIMIT 10 OFFSET 0;
```

### R011: 未使用绑定变量

```sql
-- 问题SQL：硬编码值导致每次硬解析
SELECT * FROM orders WHERE order_no = 'ORD20260815001';

-- 重写后（使用参数化查询/绑定变量）
-- 应用层使用参数化查询:
-- PREPARE get_order AS SELECT * FROM orders WHERE order_no = $1;
-- EXECUTE get_order('ORD20260815001');
```

## 三、Oracle兼容模式特殊审查

Kingbase在Oracle兼容模式下有以下特殊注意事项：

### 3.1 DUAL表使用

```sql
-- Oracle兼容模式支持DUAL伪表
SELECT sysdate FROM DUAL;  -- OK in Oracle mode
SELECT CURRENT_DATE;       -- 标准SQL写法（推荐）
```

### 3.2 字符串连接

```sql
-- Oracle兼容模式支持||和CONCAT
SELECT first_name || ' ' || last_name AS full_name FROM users;  -- Oracle style
SELECT CONCAT(first_name, ' ', last_name) AS full_name FROM users;  -- Standard
```

### 3.3 NVL vs COALESCE

```sql
-- Oracle兼容模式支持NVL
SELECT NVL(nick_name, real_name) FROM users;  -- Oracle style
SELECT COALESCE(nick_name, real_name) FROM users;  -- Standard（推荐）
```

### 3.4 空字符串与NULL

```sql
-- 注意：Oracle模式下空字符串等价于NULL
SHOW ora_input_emptystr_isnull;
-- 开启时: '' IS NULL 返回 true
-- 关闭时: '' IS NULL 返回 false
```

## 四、审查输出模板

```markdown
## SQL审查报告

**原始SQL:**
```sql
SELECT * FROM orders WHERE UPPER(order_no) LIKE '%2026' AND status = 1
```

**发现问题:**
| 规则 | 风险等级 | 问题描述 |
|------|---------|---------|
| R001 | WARNING | 使用SELECT *，建议指定列 |
| R003 | WARNING | LIKE前导%，无法使用索引 |
| R004 | WARNING | UPPER函数操作列，索引失效 |

**重写SQL:**
```sql
SELECT order_id, order_no, order_date, total_amount, status
FROM orders
WHERE order_no LIKE '2026%'
  AND status = 1
```

**优化建议:**
1. 查询仅返回必要列
2. 如需大小写不敏感，创建函数索引: CREATE INDEX idx_order_no_upper ON orders (UPPER(order_no))
3. 检查status列数据类型，确保与查询值类型一致
```
