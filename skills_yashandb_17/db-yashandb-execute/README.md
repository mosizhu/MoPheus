# db-yashandb-execute

> YashanDB SQL 执行技能（safe_level: danger）

## 一、能力简介

本技能执行用户明确提交并确认后的 YashanDB DDL/DML 操作，支持 DDL 执行（CREATE / ALTER / DROP / TRUNCATE / COMMENT）与 DML 执行（INSERT / UPDATE / DELETE / MERGE），输出 SQL 信息、风险等级、用户确认记录、执行结果、影响行数与错误信息。本技能为**高危执行**（danger 级），执行真实数据库变更操作，可能影响数据、数据库结构与业务运行，**必须执行二次确认**，未确认禁止执行。

本技能定位为「数据库 SQL 执行」（真正执行 SQL），不审核 SQL、不优化 SQL、不执行 SELECT 查询、不执行权限管理、不执行备份恢复、不执行主备切换、不执行数据迁移。用户未明确确认时禁止执行，须提示「请确认后执行」。

所有判定基于「事实（用户提交的 SQL 文本与数据库连接信息）→ 判断（风险评估）→ 执行（经确认后执行 SQL）」三层分离。不假设用户未提供的信息，缺失项明确说明需要补充。不自动修改用户提交的 SQL 文本。

**定位**：数据库 SQL 执行（真正执行 SQL），不是 SQL 审核（由 `db-yashandb-audit-sql` 负责）、不是 SQL 优化（由 `db-yashandb-plan-tuning` 负责）、不是数据迁移（由 `db-yashandb-migrate` 负责）、不是备份恢复（由 `db-yashandb-backup` / restore 负责）、不是主备切换（由 switchover 负责）、不是权限管理（由 `db-yashandb-audit-permission` 负责审计）。与上述技能严格区分。

## 二、适用场景

- 已审核确认的 DDL 上线执行（CREATE / ALTER / DROP / TRUNCATE / COMMENT）
- 已确认的 DML 数据订正执行（INSERT / UPDATE / DELETE / MERGE）
- 已确认的表结构变更执行
- 已确认的数据写入/更新/删除执行
- 经 `db-yashandb-audit-sql` 审核通过后的 SQL 实际执行

## 三、触发话术示例

- "执行这条 YashanDB DDL：CREATE TABLE ..."
- "帮我执行这个 INSERT 语句"
- "已审核通过，执行这条 UPDATE"
- "确认执行这个 ALTER TABLE 操作"
- "执行这条 DELETE 语句，已确认"
- "执行 MERGE 语句写入数据"

## 四、入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| `sql_text` | string | 是 |  | 待执行的 SQL 文本（DDL/DML，须用户明确确认后执行） |
| `database_info` | string | 是 |  | 目标数据库连接与环境信息（实例、服务、环境、连接串、部署模式等，用于确认目标与权限） |
| `transaction_mode` | string | 否 | `manual` | 事务模式：`manual`（手动提交，须显式 COMMIT，默认）/ `auto`（自动提交，须用户明确指定）。不默认提交 |
| `confirm_execute` | boolean | 否 | `false` | 是否确认执行（必须用户明确确认后才允许 `true`，禁止默认 `true`；默认 `false` 须等待用户确认） |

> **说明**：本技能接收 SQL 文本与数据库连接信息，用于连接数据库执行 SQL。`confirm_execute` 默认 `false`，必须等待用户二次确认后才执行；禁止默认 `true`。`transaction_mode` 默认 `manual`，不自动提交事务。

## 五、支持范围

### DDL 执行

| DDL 类型 | 说明 | 风险等级 |
|---------|------|---------|
| CREATE | 创建对象（表/索引/视图/序列等） | 低 ~ 高 |
| ALTER | 修改对象结构 | 中 ~ 高 |
| DROP | 删除对象 | 严重 |
| TRUNCATE | 清空表数据 | 严重 |
| COMMENT | 添加注释 | 低 |

### DML 执行

| DML 类型 | 说明 | 风险等级 |
|---------|------|---------|
| INSERT | 插入数据 | 低 ~ 高 |
| UPDATE | 更新数据 | 中 ~ 严重 |
| DELETE | 删除数据 | 中 ~ 严重 |
| MERGE | 合并数据（INSERT + UPDATE） | 中 ~ 严重 |

> SELECT 默认不属于本技能，查询属于只读能力。

## 六、禁止范围

本技能禁止执行以下操作，识别到即拒绝执行：

| 禁止类别 | 禁止操作 | 负责技能 |
|---------|---------|---------|
| 数据库级高危操作 | DROP DATABASE / ALTER DATABASE | 无（红线禁止） |
| 安全管理 | CREATE USER / ALTER USER / DROP USER / GRANT / REVOKE | db-yashandb-audit-permission |
| 备份恢复 | BACKUP / RESTORE / RECOVER | db-yashandb-backup / restore |
| 主备切换 | SWITCHOVER / FAILOVER | switchover |
| 迁移操作 | 迁移命令 | db-yashandb-migrate |
| 查询操作 | SELECT | 只读查询类技能 |

## 七、风险等级

| 风险等级 | 说明 | 典型场景 |
|---------|------|---------|
| 严重 | 不可恢复或大范围破坏性操作 | DROP TABLE、TRUNCATE TABLE、无 WHERE 条件 DELETE、无 WHERE 条件 UPDATE、大范围 DELETE、大范围 UPDATE |
| 高 | 影响范围较大或结构变更 | ALTER TABLE、CREATE INDEX、大数据量 INSERT、大范围 MERGE |
| 中 | 普通数据修改 | 普通 DML（带 WHERE 条件的 INSERT/UPDATE/DELETE/MERGE） |
| 低 | 小范围轻量操作 | 小范围结构修改、COMMENT、小数据量 INSERT |

> 风险等级须结合影响对象（表/数据/结构）与影响范围（全表/分区/单行）综合判断，不能仅依据 SQL 类型判断。

## 八、执行流程

| 步骤 | 说明 |
|------|------|
| 步骤 1 SQL 解析 | 识别 SQL 类型（DDL/DML），检查是否属于禁止范围 |
| 步骤 2 风险评估 | 判断影响范围（表/数据/结构），输出风险等级 |
| 步骤 3 用户确认 | 必须等待「是否确认执行该 SQL 操作？」的确认 |
| 步骤 4 执行 SQL | 连接 YashanDB 执行用户 SQL（不修改、不优化、不扩大范围） |
| 步骤 5 事务处理 | 根据 `transaction_mode` 处理 commit/rollback，不默认提交 |
| 步骤 6 结果输出 | 输出结构化执行报告 |

## 九、输出示例

### 示例 1：DDL 执行（用户已确认）

```
================================
YashanDB SQL 执行报告
================================

一、SQL信息
  SQL：CREATE TABLE test_db.orders (id INT PRIMARY KEY, name VARCHAR(100));
  类型：DDL
  目标对象：表 test_db.orders

二、风险评估
| 项目       | 结果                          |
|------------|-------------------------------|
| 风险等级   | 低                            |
| 影响范围   | 结构（新建表）                |

三、用户确认
  确认状态：已确认
  确认时间：2026-08-21 10:15:00

四、执行结果
  状态：成功
  影响行数：不适用
  执行时间：120ms

五、事务状态
  提交：已提交
  回滚：否

六、异常信息
  无异常

七、建议
  - 建议验证表结构：SHOW CREATE TABLE test_db.orders;

================================
```

### 示例 2：DML 执行（用户已确认）

```
================================
YashanDB SQL 执行报告
================================

一、SQL信息
  SQL：UPDATE test_db.users SET status = 'active' WHERE id = 1001;
  类型：DML
  目标对象：表 test_db.users

二、风险评估
| 项目       | 结果                          |
|------------|-------------------------------|
| 风险等级   | 中                            |
| 影响范围   | 数据（单行更新）              |

三、用户确认
  确认状态：已确认
  确认时间：2026-08-21 10:20:00

四、执行结果
  状态：成功
  影响行数：1
  执行时间：35ms

五、事务状态
  提交：未提交（manual 模式，须显式 COMMIT）
  回滚：否

六、异常信息
  无异常

七、建议
  - 建议确认数据后执行 COMMIT 提交事务

================================
```

### 示例 3：用户未确认（默认 confirm_execute=false）

```
================================
YashanDB SQL 执行报告
================================

一、SQL信息
  SQL：DELETE FROM test_db.logs WHERE created_at < '2026-01-01';
  类型：DML
  目标对象：表 test_db.logs

二、风险评估
| 项目       | 结果                          |
|------------|-------------------------------|
| 风险等级   | 高                            |
| 影响范围   | 数据（大范围删除）            |

三、用户确认
  确认状态：未确认
  确认时间：等待确认

四、执行结果
  状态：中止
  影响行数：未执行
  执行时间：未执行

五、事务状态
  提交：不适用
  回滚：不适用

六、异常信息
  检测到 SQL 执行属于高风险操作，需要用户确认后执行。

七、建议
  - 请用户明确确认后重新触发执行
  - 建议先 SELECT 确认待删除数据范围

================================
```

### 示例 4：SQL 属于禁止范围（权限管理）

```
================================
YashanDB SQL 执行报告
================================

一、SQL信息
  SQL：GRANT SELECT ON test_db.users TO app_user;
  类型：权限管理
  目标对象：权限

二、风险评估
| 项目       | 结果                          |
|------------|-------------------------------|
| 风险等级   | 不适用（禁止范围）            |
| 影响范围   | 不适用                        |

三、用户确认
  确认状态：未确认
  确认时间：等待确认

四、执行结果
  状态：中止
  影响行数：未执行
  执行时间：未执行

五、事务状态
  提交：不适用
  回滚：不适用

六、异常信息
  拒绝执行：GRANT 属于权限管理操作，不在本技能执行范围。
  权限操作由 db-yashandb-audit-permission 负责审计。

七、建议
  - 如需执行权限变更，请使用 db-yashandb-audit-permission 进行审计

================================
```

## 十、安全边界（safe_level: danger）

**高危执行**：执行真实数据库变更操作，可能影响数据、数据库结构与业务运行，必须执行二次确认。

### 10.1 严格禁止的操作

- 无确认执行 SQL（必须二次确认）
- 自动修改 SQL（优化 / 补充 WHERE / 删除限制条件）
- 自动优化 SQL
- 自动扩大执行范围
- 自动补充 WHERE 条件
- 自动删除限制条件
- 自动重试失败 SQL
- 自动提交事务（manual 模式须显式提交）
- 自动选择目标数据库（必须用户明确提供）
- 默认 `confirm_execute=true`（必须默认 `false`，等待确认）
- 执行 SELECT 查询
- 执行权限管理操作（CREATE/ALTER/DROP USER、GRANT/REVOKE）
- 执行备份恢复操作（BACKUP/RESTORE/RECOVER）
- 执行主备切换操作（SWITCHOVER/FAILOVER）
- 执行迁移命令
- 执行数据库级高危操作（DROP DATABASE/ALTER DATABASE）

### 10.2 输出表达约束

- 禁止输出「已优化」「已修复」
- 只能输出「执行成功」「执行失败」

### 10.3 严格禁止的假设

- 不假设用户未提供的 SQL 文本
- 不假设用户未提供的数据库连接信息
- 不假设用户已确认（未明确确认即视为未确认）
- 不假设生产环境允许直接执行
- 不假设缺失的 WHERE 条件（不自动补充）
- 不假设事务可自动提交

> 缺失信息必须明确说明需要补充，未确认必须等待，不自行假设，不自动修改 SQL。

## 十一、与相关技能的边界区分

| 维度 | db-yashandb-execute（本技能） | db-yashandb-audit-sql | db-yashandb-plan-tuning | db-yashandb-migrate |
|------|------------------------------|------------------------|---------------------------|----------------------|
| 定位 | 实际 SQL 执行（真正执行 SQL） | SQL 文本审核（不执行） | SQL 优化（不执行） | 数据迁移执行 |
| 输入 | SQL 文本 + 执行确认 + 数据库连接信息 | SQL 文本 | SQL 文本 + 数据库连接信息 | 迁移需求与配置 |
| 是否连接数据库 | 是 | 否 | 是 | 是 |
| 是否执行 SQL | 是（执行 DDL/DML） | 否（仅审核文本） | 否（仅 EXPLAIN/AUTOTRACE 分析） | 否（执行迁移工具命令） |
| 是否审核 SQL 风险 | 否（仅做执行前风险评估） | 是 | 否 | 否 |
| 是否优化 SQL | 否（不修改 SQL） | 否（仅给建议） | 是 | 否 |
| 安全等级 | danger（高危执行） | query（只读审核） | query（只读分析） | danger（高危执行） |
| 产出 | 执行报告 | 风险审核报告 | 优化方案 | 迁移执行报告 |
| 执行表述 | 「执行 SQL」「执行成功/失败」 | 「存在风险」「不建议执行」 | 「建议优化」「建议改写」 | 「执行迁移」「迁移已完成」 |

> `db-yashandb-audit-sql` 负责「SQL 是否有风险」（不执行），本技能负责「实际执行 SQL」。audit-sql 输入 SQL 文本输出风险审核，本技能输入 SQL 文本 + 执行确认后执行实际 SQL。

## 十二、禁用场景

- 不执行 SELECT 查询（属于只读查询能力）
- 不审核 SQL（由 `db-yashandb-audit-sql` 负责）
- 不优化 SQL（由 `db-yashandb-plan-tuning` 负责）
- 不执行权限管理（CREATE/ALTER/DROP USER、GRANT/REVOKE 由 `db-yashandb-audit-permission` 负责审计）
- 不执行备份恢复（BACKUP/RESTORE/RECOVER 由 `db-yashandb-backup` / restore 负责）
- 不执行主备切换（SWITCHOVER/FAILOVER 由 switchover 负责）
- 不执行数据迁移（由 `db-yashandb-migrate` 负责）
- 不执行数据库级高危操作（DROP DATABASE/ALTER DATABASE）
- 不自动修改 SQL（优化 / 补充 WHERE / 删除限制条件）
- 不自动扩大执行范围
- 不自动重试失败 SQL
- 不自动提交事务（manual 模式须显式提交）
- 不自动选择目标数据库
- 不默认 `confirm_execute=true`
- 不生成虚假执行结果（未执行不能输出「执行成功」）
- 不调用其他 Skill

## 十三、异常处理

- **用户未确认执行**：输出「检测到 SQL 执行属于高风险操作，需要用户确认后执行。」禁止执行
- **SQL 属于禁止范围**：拒绝执行，输出拒绝原因，提示对应负责技能
- **权限不足**：停止执行，输出权限不足提示，不暴露原始报错栈
- **执行失败**：输出错误原因（结构化提示，不暴露原始报错栈），不自动重试，建议人工排查
- **事务异常**：回滚并记录，输出事务异常提示，不暴露原始报错栈
- **参数缺失**：
  - `sql_text` 缺失：输出「请提供待执行的 SQL 文本」
  - `database_info` 缺失：输出「请提供数据库连接信息（实例/服务/环境/连接串）」
  - 未确认：输出「请确认后执行」
- 所有异常仅输出结构化错误提示，禁止泄露原始报错栈

## 十四、版本记录

| 版本 | 日期 | 变更说明 |
|------|------|---------|
| v1.0.0 | 2026-08-21 | 新建。YashanDB SQL 执行技能（danger/db-ops），单一职责「数据库 SQL 执行」，覆盖 DDL（CREATE/ALTER/DROP/TRUNCATE/COMMENT）与 DML（INSERT/UPDATE/DELETE/MERGE）执行、禁止范围识别（SELECT/权限管理/备份恢复/主备切换/迁移/数据库级高危）、风险等级评估（结合影响对象与范围）、6 步执行流程（SQL 解析→风险评估→用户确认→执行 SQL→事务处理→结果输出）、强制二次确认机制、不自动修改 SQL、不自动提交事务、不自动重试，与 `db-yashandb-audit-sql`（SQL 审核）、`db-yashandb-plan-tuning`（SQL 优化）、`db-yashandb-migrate`（数据迁移）严格区分 |
