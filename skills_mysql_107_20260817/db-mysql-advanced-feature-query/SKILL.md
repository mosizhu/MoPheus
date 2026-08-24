---
name: "db-mysql-advanced-feature-query"
description: "MySQL 8.0 高级 SQL 特性只读参考技能。核心能力：窗口函数、CTE/递归查询、JSON 函数、高级索引（函数/不可见/降序索引）查询用法与版本兼容性检查、角色与权限查询。适用场景：查询高级 SQL 写法示例、确认特性版本兼容性、获取窗口函数/CTE/JSON 用法参考、查看索引可见性与角色授权情况。禁用场景：本技能仅做语法展示与只读查询，不执行任何 DDL（不创建函数/隐藏索引、不建表）、不执行 DML、不进行角色授权（CREATE ROLE/GRANT）、不改隔离级别、不升级版本；索引写操作请使用 db-mysql-index-design，角色授权请使用安全域角色管理类技能。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL 实例地址（host:port），仅用于报告上下文标识，本技能不发起连接"
  - name: "feature_type"
    type: "string"
    required: false
    default: ""
    desc: "特性类型：window/cte/json/index/role，可选，用于聚焦某类特性"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 8.0 高级特性查询与参考

本技能为纯只读高级 SQL 语法参考，提供窗口函数、CTE、JSON、高级索引及角色权限的**查询用法**与版本兼容性说明，不发起任何数据库写操作。

---

## 核心能力
- 窗口函数 / CTE（含递归）/ JSON 函数的查询写法参考
- 高级索引（函数索引、不可见索引、降序索引）的**查询与可见性查看**及语法展示
- 角色与权限的只读查询（SHOW GRANTS、角色映射）
- 各特性的最低版本与兼容性核对

## 适用场景
- 需要窗口函数、CTE、JSON 等高级 SQL 写法示例
- 确认某特性在当前 MySQL 版本是否可用
- 查看表的索引可见性、查询用户/角色授权情况

## 禁用场景 / 安全边界
- 仅做语法展示与只读查询，**不执行任何 DDL**（不创建函数索引/隐藏索引、不建表）
- **不执行 DML**（不 UPDATE/DELETE 数据）
- **不进行角色授权**（不执行 CREATE ROLE / GRANT / REVOKE）
- 不改事务隔离级别、不执行版本升级
- 不调用其它 Skill、不自动修复、仅按需手动触发

---

## 一、特性选择推理链

```
用户需要复杂查询/数据处理
    |
    v
[1] 判断需求类型
    | 排名/累计/移动平均      → 窗口函数
    | 层级/树形查询           → 递归 CTE
    | 半结构化数据处理        → JSON 函数
    | 优化表达式查询          → 函数索引（语法展示）
    | A/B 测试索引            → 不可见索引（查询可见性）
    | 权限分组管理查询        → 角色查询（仅查，不授权）
    v
[2] 确认版本兼容性（见第七节）
    v
[3] 给出查询用法参考（下文）
```

---

## 二、窗口函数（查询用法）

```sql
-- ROW_NUMBER() — 行号分配
SELECT employee_id, department_id, salary,
       ROW_NUMBER() OVER (PARTITION BY department_id ORDER BY salary DESC) AS rn
FROM employees;

-- 取每个部门薪资前 3
SELECT * FROM (
    SELECT employee_id, department_id, salary,
           ROW_NUMBER() OVER (PARTITION BY department_id ORDER BY salary DESC) AS rn
    FROM employees
) t WHERE rn <= 3;

-- RANK() / DENSE_RANK()
SELECT employee_id, salary,
       RANK() OVER (ORDER BY salary DESC) AS rank_num,
       DENSE_RANK() OVER (ORDER BY salary DESC) AS dense_num
FROM employees;

-- LEAD() / LAG() — 环比
SELECT month, sales_amount,
       LAG(sales_amount, 1) OVER (ORDER BY month) AS prev_month,
       ROUND((sales_amount - LAG(sales_amount, 1) OVER (ORDER BY month))
             / LAG(sales_amount, 1) OVER (ORDER BY month) * 100, 2) AS growth_rate
FROM monthly_sales;

-- 累计和 / 移动平均
SELECT month, sales_amount,
       SUM(sales_amount) OVER (ORDER BY month) AS cumulative,
       AVG(sales_amount) OVER (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS moving_avg_3m
FROM monthly_sales;
```

---

## 三、CTE 递归查询（查询用法）

```sql
-- 层级查询（组织结构）
WITH RECURSIVE org_tree AS (
    SELECT employee_id, manager_id, employee_name, 1 AS level
    FROM employees WHERE manager_id IS NULL
    UNION ALL
    SELECT e.employee_id, e.manager_id, e.employee_name, ot.level + 1
    FROM employees e JOIN org_tree ot ON e.manager_id = ot.employee_id
)
SELECT employee_id, employee_name, level, REPEAT('  ', level - 1) AS indent
FROM org_tree ORDER BY level, employee_id;

-- 路径查询
WITH RECURSIVE category_path AS (
    SELECT id, parent_id, name, CAST(name AS CHAR(1000)) AS path
    FROM categories WHERE parent_id IS NULL
    UNION ALL
    SELECT c.id, c.parent_id, c.name, CONCAT(cp.path, ' > ', c.name)
    FROM categories c JOIN category_path cp ON c.parent_id = cp.id
)
SELECT * FROM category_path;
```

---

## 四、JSON 操作（查询用法）

```sql
-- 查询 JSON 字段
SELECT id,
       profile->>'$.name' AS name,
       profile->>'$.age'  AS age
FROM users_json;

-- JSON 条件查询
SELECT * FROM users_json WHERE profile->>'$.name' = '张三';
SELECT * FROM users_json WHERE JSON_CONTAINS(profile, '"developer"', '$.tags');

-- JSON 聚合
SELECT department_id, JSON_ARRAYAGG(employee_name) AS employees
FROM employees GROUP BY department_id;

-- JSON_TABLE 遍历
SELECT id, jt.*
FROM users_json,
     JSON_TABLE(profile, '$.tags[*]' COLUMNS (tag VARCHAR(50) PATH '$')) AS jt;

-- 说明：JSON 更新（JSON_SET/JSON_REPLACE 等）为 DML 写操作，不在本技能范围。
```

---

## 五、高级索引（查询为主，写语法仅展示）

```sql
-- 查看隐藏/不可见索引
SELECT index_name, is_visible
FROM information_schema.statistics
WHERE is_visible = 'NO';

-- 查看某表全部索引及可见性
SELECT index_name, non_unique, column_name, index_type, is_visible
FROM information_schema.statistics
WHERE table_schema = '<db>' AND table_name = '<table>'
ORDER BY index_name, seq_in_index;

-- 函数索引/表达式索引语法展示（本技能仅展示，不执行 CREATE INDEX）：
--   CREATE INDEX idx_lower_email ON users((LOWER(email)));
--   CREATE INDEX idx_total ON orders((price * quantity));
-- 使用函数索引的查询：
SELECT * FROM users WHERE LOWER(email) = 'user@example.com';

-- 不可见索引语法展示（本技能仅展示，不执行 ALTER）：
--   ALTER TABLE employees ALTER INDEX idx_name INVISIBLE;
--   ALTER TABLE employees ALTER INDEX idx_name VISIBLE;
-- 强制使用隐藏索引（会话级，语法展示，不执行）：
--   SET SESSION optimizer_switch='use_invisible_indexes=on';

-- 降序索引语法展示（本技能仅展示，不执行 CREATE INDEX）：
--   CREATE INDEX idx_created_desc ON orders(created_at DESC, status ASC);
```

> 索引的**创建、开关、删除**属写操作，归 db-mysql-index-design 负责；本技能仅展示语法并提供查询视图。

---

## 六、角色与权限（仅查询）

```sql
-- 查询角色映射
SELECT * FROM mysql.role_edges;

-- 查询某用户的授权
SHOW GRANTS FOR '<user>'@'<host>';

-- 查询默认角色
SELECT * FROM mysql.default_roles;

-- 说明：角色的创建（CREATE ROLE）与授权（GRANT）属安全合规类写操作，
--       超出本查询技能范围，本技能不执行任何授权操作。
```

---

## 七、特性版本兼容性

| 特性 | 最低版本 | 说明 |
|------|---------|------|
| 窗口函数 | 8.0 | 5.7 不支持 |
| CTE | 8.0 | 5.7 不支持 |
| 递归 CTE | 8.0 | 5.7 不支持 |
| JSON 增强 | 5.7.8+ | 8.0 进一步优化 |
| 函数索引 | 8.0.13+ | 5.7 不支持 |
| 不可见索引 | 8.0 | 5.7 不支持 |
| 降序索引 | 8.0 | 5.7 语法支持但忽略 DESC |
| 角色管理 | 8.0 | 5.7 部分支持但功能有限 |
| JSON_TABLE | 8.0 | 5.7 不支持 |

---

## 异常处理
- 本技能为纯知识参考，不发起任何数据库调用，无原始异常栈泄漏风险。
- 若用户提供外部查询结果异常，仅做结构化提示，不暴露底层错误细节。
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用、无常驻逻辑。

## 输出格式
- 按请求的特性类型返回对应 SQL 写法示例与版本兼容性结论。
- 若特性在当前版本不可用，给出替代写法建议。
