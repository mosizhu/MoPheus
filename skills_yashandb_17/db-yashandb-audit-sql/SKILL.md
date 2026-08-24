---
name: "db-yashandb-audit-sql"
description: "YashanDB SQL 执行前审核技能。核心能力：对用户提交的 SQL 文本进行只读审核，识别 SQL 类型风险、全表扫描风险、大范围数据修改风险、高风险 DDL 操作、事务风险、SQL 注入风险与权限变更风险，输出 SQL 类型、风险等级、风险原因、审核依据与优化建议。适用场景：SQL 上线前审核、DML/DDL 风险识别、无 WHERE 条件检测、SELECT * 全列查询识别、DROP/TRUNCATE 高危操作识别、DELETE/UPDATE 无条件写入风险提示。禁用场景：本技能严格只读，不连接数据库、不执行任何 SQL、不调用 V$/GV$/DV$ 视图、不进行 EXPLAIN/AUTOTRACE 执行计划分析、不分析历史慢 SQL（历史慢 SQL 诊断属于 db-yashandb-diagnose-slow-query）。"
version: "v1.0.0"
tags: db-query
params:
  - name: "sql_text"
    type: "string"
    required: true
    default: ""
    desc: "待审核的 SQL 文本（仅做文本级风险识别，不连接数据库、不执行 SQL）"
support_db: yashandb
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-21"
---

# YashanDB SQL 执行前审核

本技能为严格只读的 **SQL 文本审核** 技能，对用户提交的 SQL 语句进行执行前的风险识别，输出 SQL 类型、风险等级、风险原因、审核依据与优化建议。本技能不连接数据库、不执行任何 SQL、不进行执行计划分析，仅基于 SQL 文本本身进行风险判断。

本技能定位为「SQL 执行前审核」，与 `db-yashandb-diagnose-slow-query`（慢查询诊断）严格区分：本技能不分析已执行的慢 SQL、不查询 `V$SQL` / `V$SQL_PLAN` / 慢日志，仅对用户即将执行的 SQL 文本做静态风险审核。

---

## 核心能力
- 对 SQL 文本进行类型识别（SELECT / INSERT / UPDATE / DELETE / MERGE / DDL）
- 识别查询类风险：`SELECT *` 全列查询、无 WHERE 条件查询、潜在大量数据访问
- 识别 DML 类风险：无 WHERE 条件的 UPDATE / DELETE、TRUNCATE、大范围 MERGE
- 识别 DDL 类风险：DROP TABLE / DROP DATABASE / TRUNCATE TABLE / ALTER TABLE
- 识别事务风险：BEGIN / COMMIT / ROLLBACK / 长事务风险提示
- 识别 SQL 注入风险提示：字符串拼接模式
- 识别权限变更风险：GRANT / REVOKE
- 输出风险审核报告（风险等级 + 风险原因 + 审核依据 + 优化建议）

## 适用场景
- SQL 上线前风险审核（执行前把关）
- DML 写入操作风险识别（UPDATE / DELETE / MERGE 是否带 WHERE 条件）
- DDL 结构变更操作风险识别（DROP / TRUNCATE / ALTER）
- 查询类 SQL 全表扫描 / 全列查询风险识别
- 事务控制语句风险提示
- 权限变更语句（GRANT / REVOKE）风险提示

## 禁用场景 / 安全边界
- **严格只读**：仅做 SQL 文本分析，不执行任何 SQL
- **不连接数据库**：本技能不依赖数据库连接，不获取真实执行结果
- **不执行 SQL**：禁止 SELECT 执行验证、禁止 INSERT / UPDATE / DELETE / DDL 执行
- **不进行执行计划分析**：不执行 EXPLAIN、不执行 AUTOTRACE、不分析执行计划
- **不分析历史 SQL**：不查询 `V$SQL` / `V$SQL_PLAN` / `GV$SQL` / `DV$SQL` / 慢 SQL 日志（这些属于 `db-yashandb-diagnose-slow-query`）
- **不调用 `V$` / `GV$` / `DV$` 视图**
- **不自动阻止**：仅输出风险，不拦截用户执行
- **不进行代码安全扫描**：仅做 SQL 文本级注入风险提示
- 不修改数据、不修改结构、不创建 / 删除对象
- 不调用其它 Skill、仅按需手动触发，单次执行耗时 ≤3s

---

## 与 db-yashandb-diagnose-slow-query 的边界区分

| 维度 | db-yashandb-audit-sql（本技能） | db-yashandb-diagnose-slow-query |
|------|--------------------------------|--------------------------------|
| 定位 | SQL 执行前审核（事前） | 慢查询诊断（事后） |
| 输入 | SQL 文本 | SQL_ID / SQL 文本 + 数据库连接 |
| 是否连接数据库 | 否 | 是 |
| 是否执行 SQL | 否 | 否（但查询 V$ 视图） |
| 是否调用 V$/GV$/DV$ | 否 | 是（V$SQLAREA / V$SQL_PLAN 等） |
| 是否分析执行计划 | 否（不 EXPLAIN / 不 AUTOTRACE） | 是（EXPLAIN / V$SQL_PLAN / AUTOTRACE 解读） |
| 是否分析历史慢 SQL | 否 | 是（SLOW_LOG$ / V$SQLAREA） |
| 产出 | 风险审核报告 | 诊断结论与优化方向 |

> 本技能专注于 SQL 文本的静态风险识别，不涉及运行时执行表现。若需诊断已执行的慢 SQL 根因，请使用 `db-yashandb-diagnose-slow-query`。

---

## 审核维度

### 一、SQL 类型识别

对 SQL 文本进行类型识别，输出 SQL 类型。

| SQL 类型 | 识别关键词 | 说明 |
|---------|-----------|------|
| SELECT | `SELECT` | 查询语句 |
| INSERT | `INSERT` | 插入语句 |
| UPDATE | `UPDATE` | 更新语句 |
| DELETE | `DELETE` | 删除语句 |
| MERGE | `MERGE` | 合并语句 |
| CREATE | `CREATE` | 创建对象（DDL） |
| ALTER | `ALTER` | 修改对象（DDL） |
| DROP | `DROP` | 删除对象（DDL） |
| TRUNCATE | `TRUNCATE` | 清空表（DDL） |
| GRANT | `GRANT` | 授权（DCL） |
| REVOKE | `REVOKE` | 收回权限（DCL） |
| 事务控制 | `BEGIN` / `COMMIT` / `ROLLBACK` / `SET TRANSACTION` | 事务控制语句 |

> **事实 / 判断 / 建议分离**：
> - **事实**：SQL 文本中匹配到上述关键词（客观）
> - **判断**：基于类型推断的潜在风险（如 DELETE 类型存在数据修改风险）
> - **建议**：针对风险给出的优化方向（不自动执行）

---

### 二、查询风险

检查 SELECT 类语句的潜在数据访问风险。

**1. `SELECT *` 全列查询**

- **事实**：SQL 中存在 `SELECT *`
- **判断**：存在全列查询风险
- **依据**：返回无必要字段、增加网络传输、可能访问大量数据
- **风险等级**：关注
- **建议**：明确列出所需字段，避免 `SELECT *`

**2. 无 WHERE 条件查询**

例如：`SELECT * FROM table;` 或 `SELECT col1, col2 FROM table;`

- **事实**：SELECT 语句无 WHERE 子句
- **判断**：存在大量数据访问风险
- **依据**：可能触发全表扫描、可能返回大量数据
- **风险等级**：关注
- **建议**：补充 WHERE 条件限制返回范围

> **注意**：不要直接判断一定慢。应描述为「存在大量数据访问风险」，实际性能取决于表规模与数据分布，本技能不连接数据库无法确认。

---

### 三、DML 风险

检查数据修改类语句的风险。

**1. UPDATE 无 WHERE 条件**

例如：`UPDATE table SET col = value;`

- **事实**：UPDATE 语句无 WHERE 子句
- **判断**：存在全表更新风险
- **依据**：将更新表中所有行，可能造成大范围数据修改
- **风险等级**：严重
- **建议**：补充 WHERE 条件限定更新范围

**2. DELETE 无 WHERE 条件**

例如：`DELETE FROM table;`

- **事实**：DELETE 语句无 WHERE 子句
- **判断**：存在全表删除风险
- **依据**：将删除表中所有行，数据不可恢复
- **风险等级**：严重
- **建议**：补充 WHERE 条件限定删除范围，建议先 SELECT 确认范围

**3. TRUNCATE TABLE**

- **事实**：SQL 为 TRUNCATE TABLE 语句
- **判断**：存在清空表数据风险
- **依据**：TRUNCATE 将清空整表数据，不可回滚
- **风险等级**：高风险
- **建议**：确认目标表，建议先备份

**4. MERGE 大范围写入**

- **事实**：MERGE 语句无 WHERE 条件限制或涉及大表
- **判断**：存在大范围写入风险
- **依据**：MERGE 涉及 INSERT + UPDATE，可能影响大量行
- **风险等级**：高风险
- **建议**：确认 MERGE 范围，建议先 SELECT 验证匹配范围

> **注意**：本技能不自动阻止 DML 执行，仅输出风险提示。

---

### 四、DDL 风险

识别结构变更类语句的风险。

| DDL 类型 | 风险等级 | 依据 |
|---------|---------|------|
| DROP TABLE | 严重 | 删除表结构与数据，不可恢复 |
| DROP DATABASE | 严重 | 删除整个数据库，不可恢复 |
| TRUNCATE TABLE | 高风险 | 清空表数据，不可回滚 |
| ALTER TABLE | 高风险 | 可能影响表结构或数据 |
| CREATE TABLE / INDEX | 低风险 | 创建对象（一般低风险） |

- **事实**：SQL 为 DDL 语句（DROP / TRUNCATE / ALTER 等）
- **判断**：存在结构或数据变更风险
- **依据**：DDL 可能影响表结构、数据或依赖对象
- **建议**：高风险 DDL 建议人工审核后执行

---

### 五、事务风险

检查事务控制语句的风险。

| 事务语句 | 风险提示 |
|---------|---------|
| BEGIN / START TRANSACTION | 开启事务，需关注后续是否及时提交 |
| COMMIT | 提交事务，确认提交范围 |
| ROLLBACK | 回滚事务 |
| SET TRANSACTION | 设置事务属性 |

- **事实**：SQL 包含事务控制语句
- **判断**：可能存在长事务风险（如 BEGIN 后未及时 COMMIT）
- **依据**：长事务可能持有锁资源、占用 UNDO 空间
- **风险等级**：关注
- **建议**：关注事务持续时间，避免长事务

> **注意**：本技能不执行事务控制语句，仅做风险提示。

---

### 六、SQL 注入风险提示

识别 SQL 文本中的字符串拼接模式。

**识别模式**：
- SQL 中存在字符串拼接，例如 `'where name=' + input`
- SQL 中存在动态拼接变量，例如 `'||variable||'`
- SQL 中存在未参数化的用户输入直接拼接

- **事实**：SQL 文本中检测到字符串拼接模式
- **判断**：可能存在 SQL 注入风险
- **依据**：直接拼接用户输入可能导致注入
- **风险等级**：高风险
- **建议**：使用绑定变量 / 参数化查询，避免字符串拼接

> **注意**：本技能仅做 SQL 文本级注入风险提示，不进行应用代码安全扫描。

---

### 七、权限风险提示

识别权限变更类语句的风险。

**识别语句**：
- `GRANT ... TO ...`
- `REVOKE ... FROM ...`

- **事实**：SQL 为权限变更语句（GRANT / REVOKE）
- **判断**：存在权限变更风险
- **依据**：权限变更可能影响数据库访问控制
- **风险等级**：高风险
- **建议**：确认权限变更范围，建议人工审核

> **注意**：本技能不执行权限变更语句，仅做风险提示。

---

## 风险等级

统一采用四级风险等级：

| 风险等级 | 说明 | 典型场景 |
|---------|------|---------|
| 严重 | 不可恢复的高危操作 | DROP TABLE、DROP DATABASE、无 WHERE 条件 DELETE、无 WHERE 条件 UPDATE |
| 高风险 | 影响范围较大的操作 | TRUNCATE、大范围 DML（MERGE）、权限变更（GRANT/REVOKE）、SQL 注入风险 |
| 关注 | 潜在性能或数据访问风险 | SELECT * 全列查询、无 WHERE 查询、潜在大量数据扫描、事务风险 |
| 低风险 | 普通操作 | 普通 SELECT 查询、CREATE 对象 |

> **规则**：以风险最高的一项作为整体风险等级。如一条 SQL 同时存在多个风险项，整体风险等级取最高级。

---

## 输出格式

```
================================
YashanDB SQL 审核报告
================================

一、SQL 信息
SQL 类型：<SELECT / INSERT / UPDATE / DELETE / MERGE / CREATE / ALTER / DROP / TRUNCATE / GRANT / REVOKE / 事务控制 / 无法识别>
SQL：<用户提交的 SQL 文本>

二、风险汇总
| 风险项 | 等级 | 依据 | 建议 |
|--------|------|------|------|
| <风险项名称> | <风险等级> | <审核依据> | <优化建议> |

整体风险等级：<严重 / 高风险 / 关注 / 低风险>

三、详细审核

1. SQL 类型分析
<SQL 类型识别结果与类型说明>

2. 数据访问风险
<SELECT * / 无 WHERE 等查询风险，无则标注"未检测到查询风险">

3. DML 风险
<UPDATE / DELETE / TRUNCATE / MERGE 风险，无则标注"未检测到 DML 风险">

4. DDL 风险
<DROP / ALTER / TRUNCATE 等 DDL 风险，无则标注"未检测到 DDL 风险">

5. 事务风险
<BEGIN / COMMIT / ROLLBACK 等事务风险，无则标注"未检测到事务风险">

6. 权限风险
<GRANT / REVOKE 权限变更风险，无则标注"未检测到权限风险">

7. SQL 注入风险
<字符串拼接注入风险提示，无则标注"未检测到注入风险">

四、建议
- 是否建议执行：<建议执行 / 谨慎执行 / 不建议执行 / 需人工审核>
- 是否需要人工审核：<是 / 否>
<优化建议明细>

五、安全说明
本审核：仅分析 SQL 文本，未连接数据库，未执行任何 SQL。
================================
```

---

## 异常处理
- **SQL 语法无法完整解析**：输出「无法完整解析，仅进行文本级风险识别」，基于已识别的关键词进行风险提示，不假设 SQL 一定有效。
- **SQL 文本为空**：返回明确提示「SQL 文本为空，请提供待审核的 SQL」，不进行审核。
- **SQL 包含多条语句**：逐条识别类型与风险，分别输出风险项，整体风险等级取最高级。
- **SQL 类型无法识别**：标注「SQL 类型：无法识别」，仍尝试进行关键词级风险扫描。
- **注释与字符串干扰**：识别 SQL 关键词时注意区分注释（`--` / `/* */`）与字符串字面量，避免误判。
- 单条 SQL 审核失败不影响整体，标记该语句异常后继续其余审核。
- 本技能仅做文本级分析，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式说明
- 结构化输出：SQL 信息（类型 + 文本）、风险汇总表（风险项 + 等级 + 依据 + 建议）、详细审核（7 个维度逐项分析）、执行建议（是否建议执行 + 是否需人工审核）、安全说明（仅文本分析未执行 SQL），全程不连接数据库、不执行任何 SQL。
