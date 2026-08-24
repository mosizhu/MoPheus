---
name: "db-yashandb-execute"
description: "YashanDB SQL 执行技能（高危执行）。核心能力：执行用户明确提交并确认后的 YashanDB DDL/DML 操作，支持 DDL 执行（CREATE/ALTER/DROP/TRUNCATE/COMMENT）与 DML 执行（INSERT/UPDATE/DELETE/MERGE），输出 SQL 信息、风险等级、用户确认记录、执行结果、影响行数与错误信息。本技能定位为「数据库 SQL 执行」，与 db-yashandb-audit-sql（SQL 文本审核，不执行）严格区分——audit-sql 输入 SQL 文本输出风险审核，本技能输入 SQL 文本 + 执行确认后执行实际 SQL。适用场景：已审核确认的 DDL 上线执行、已确认的 DML 数据订正执行、已确认的表结构变更执行、已确认的数据写入/更新/删除执行。禁用场景：本技能 safe_level=danger，执行真实数据库变更操作，可能影响数据、数据库结构与业务运行；本技能不执行 SELECT 查询（只读查询属于其他只读技能）、不执行 SQL 审核（由 audit-sql 负责）、不执行 SQL 优化（由 plan-tuning 负责）、不执行数据迁移（由 migrate 负责）、不执行备份恢复（由 backup/restore 负责）、不执行主备切换（由 switchover 负责）、不执行权限管理（CREATE/ALTER/DROP USER、GRANT/REVOKE 由 audit-permission 负责审计）；用户未明确确认时禁止执行，须提示「请确认后执行」；不自动修改 SQL、不自动优化 SQL、不自动补充 WHERE、不自动扩大执行范围、不自动重试失败 SQL、不自动提交事务（manual 模式须显式提交）。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "sql_text"
    type: "string"
    required: true
    default: ""
    desc: "待执行的 SQL 文本（DDL/DML，须用户明确确认后执行）"
  - name: "database_info"
    type: "string"
    required: true
    default: ""
    desc: "目标数据库连接与环境信息（实例、服务、环境、连接串、部署模式等，用于确认目标与权限）"
  - name: "transaction_mode"
    type: "string"
    required: false
    default: "manual"
    desc: "事务模式：manual（手动提交，须显式 COMMIT，默认）/ auto（自动提交，须用户明确指定）。不默认提交"
  - name: "confirm_execute"
    type: "boolean"
    required: false
    default: false
    desc: "是否确认执行（必须用户明确确认后才允许 true，禁止默认 true；默认 false 须等待用户确认）"
support_db: yashandb
safe_level: "danger"
author: "出厂预置"
update_time: "2026-08-21"
---

# YashanDB SQL 执行

本技能为**高危执行**技能（safe_level=danger），执行用户明确提交并确认后的 YashanDB DDL/DML 操作，输出 SQL 信息、风险等级、用户确认记录、执行结果、影响行数与错误信息。本技能执行真实数据库变更操作，可能影响数据、数据库结构与业务运行，**必须执行二次确认**，未确认禁止执行。

本技能定位为「数据库 SQL 执行」（真正执行 SQL），与 `db-yashandb-audit-sql`（SQL 文本审核，不执行）、`db-yashandb-plan-tuning`（SQL 优化）、`db-yashandb-migrate`（数据迁移）严格区分，四者职责边界清晰，不可混用。

---

## 核心能力
- **单一职责**：数据库 SQL 执行（输入 SQL 文本 + 执行确认 → 输出执行结果），不审核 SQL、不优化 SQL
- **目标确认**：执行前确认数据库实例、服务、环境，避免误操作生产/测试环境
- **SQL 类型执行**：支持 DDL 执行（CREATE / ALTER / DROP / TRUNCATE / COMMENT）与 DML 执行（INSERT / UPDATE / DELETE / MERGE）
- **禁止范围识别**：识别并拒绝执行 SELECT 查询、权限管理、备份恢复、主备切换、迁移命令等非本技能职责的操作
- **风险评估**：结合 SQL 类型、影响对象与影响范围判断风险等级，输出结构化风险提示
- **二次确认机制**：执行前必须询问「是否确认执行该 SQL 操作？」，未确认禁止执行，`confirm_execute` 不得默认 true
- **事务处理**：根据 `transaction_mode` 处理事务提交/回滚，不默认提交（manual 模式须显式 COMMIT）
- **结果输出**：输出结构化执行报告（SQL 信息/风险评估/用户确认/执行结果/事务状态/异常信息/建议）

## 适用场景
- 已审核确认的 DDL 上线执行（CREATE / ALTER / DROP / TRUNCATE / COMMENT）
- 已确认的 DML 数据订正执行（INSERT / UPDATE / DELETE / MERGE）
- 已确认的表结构变更执行
- 已确认的数据写入/更新/删除执行
- 经 `db-yashandb-audit-sql` 审核通过后的 SQL 实际执行

## 禁用场景 / 安全边界
- **不执行 SELECT 查询**：SELECT 默认不属于本技能，查询属于只读能力（由只读查询类技能负责）
- **不审核 SQL**：不进行 SQL 文本风险审核（由 `db-yashandb-audit-sql` 负责）
- **不优化 SQL**：不进行 SQL 执行计划优化、重写（由 `db-yashandb-plan-tuning` 负责）
- **不执行权限管理**：不执行 CREATE USER / ALTER USER / DROP USER / GRANT / REVOKE（由 `db-yashandb-audit-permission` 负责审计）
- **不执行备份恢复**：不执行 BACKUP / RESTORE / RECOVER（由 `db-yashandb-backup` / restore 负责）
- **不执行主备切换**：不执行 SWITCHOVER / FAILOVER（由 switchover 负责）
- **不执行数据迁移**：不执行迁移命令（由 `db-yashandb-migrate` 负责）
- **不执行数据库级高危操作**：不执行 DROP DATABASE / ALTER DATABASE
- **不自动修改 SQL**：不自动优化、不自动补充 WHERE、不自动删除限制条件
- **不自动扩大执行范围**：严格按用户提交的 SQL 文本执行
- **不自动重试失败 SQL**：执行失败仅输出错误原因，不自动重试
- **不自动提交事务**：manual 模式须显式 COMMIT，不默认提交
- **不自动回滚**：仅事务异常时回滚并记录
- **不自动选择目标数据库**：必须用户明确提供数据库连接信息，禁止自动选择
- **不假设缺失信息**：未提供 SQL 文本/数据库连接信息时禁止执行，须提示补充
- 不调用其它 Skill、仅按需手动触发

---

## 与 db-yashandb-audit-sql / db-yashandb-plan-tuning / db-yashandb-migrate 的边界区分

| 维度 | db-yashandb-execute（本技能） | db-yashandb-audit-sql | db-yashandb-plan-tuning | db-yashandb-migrate |
|------|------------------------------|------------------------|---------------------------|----------------------|
| 定位 | 实际 SQL 执行（真正执行 SQL） | SQL 文本审核（不执行） | SQL 优化（不执行） | 数据迁移执行 |
| 输入 | SQL 文本 + 执行确认 + 数据库连接信息 | SQL 文本 | SQL 文本 + 数据库连接信息 | 迁移需求与配置 |
| 是否连接数据库 | 是（连接数据库执行 SQL） | 否（不连接数据库） | 是（连接数据库做执行计划分析） | 是 |
| 是否执行 SQL | 是（执行 DDL/DML） | 否（仅审核文本） | 否（仅 EXPLAIN/AUTOTRACE 分析） | 否（执行迁移工具命令） |
| 是否审核 SQL 风险 | 否（仅做执行前风险评估） | 是（输出风险审核报告） | 否 | 否 |
| 是否优化 SQL | 否（不修改 SQL） | 否（仅给建议） | 是（输出优化方案） | 否 |
| 安全等级 | danger（高危执行） | query（只读审核） | query（只读分析） | danger（高危执行） |
| 产出 | 执行报告（执行结果/影响行数/事务状态） | 风险审核报告 | 优化方案 | 迁移执行报告 |
| 执行表述 | 「执行 SQL」「执行成功/失败」 | 「存在风险」「不建议执行」 | 「建议优化」「建议改写」 | 「执行迁移」「迁移已完成」 |

> `db-yashandb-audit-sql` 负责「SQL 是否有风险」，`db-yashandb-plan-tuning` 负责「SQL 如何优化」，`db-yashandb-migrate` 负责「数据迁移」，本技能负责「实际执行 SQL」。audit-sql 不执行，本技能执行。

---

## 支持范围

### 一、DDL 执行

| DDL 类型 | 说明 | 风险等级 |
|---------|------|---------|
| CREATE | 创建对象（表/索引/视图/序列等） | 低 ~ 高 |
| ALTER | 修改对象结构 | 中 ~ 高 |
| DROP | 删除对象 | 严重 |
| TRUNCATE | 清空表数据 | 严重 |
| COMMENT | 添加注释 | 低 |

### 二、DML 执行

| DML 类型 | 说明 | 风险等级 |
|---------|------|---------|
| INSERT | 插入数据 | 低 ~ 高 |
| UPDATE | 更新数据 | 中 ~ 严重 |
| DELETE | 删除数据 | 中 ~ 严重 |
| MERGE | 合并数据（INSERT + UPDATE） | 中 ~ 严重 |

> SELECT 默认不属于本技能，查询属于只读能力。

---

## 禁止范围

本技能禁止执行以下操作，识别到即拒绝执行：

### 一、数据库级高危操作
- `DROP DATABASE`
- `ALTER DATABASE`

### 二、安全管理操作（由 db-yashandb-audit-permission 负责审计）
- `CREATE USER`
- `ALTER USER`
- `DROP USER`
- `GRANT`
- `REVOKE`

### 三、备份恢复操作（由 backup / restore 负责）
- `BACKUP`
- `RESTORE`
- `RECOVER`

### 四、主备切换操作（由 switchover 负责）
- `SWITCHOVER`
- `FAILOVER`

### 五、迁移操作（由 migrate 负责）
- 迁移命令

### 六、查询操作
- `SELECT`（属于只读查询能力，不在本技能执行范围）

---

## 风险等级

风险等级判断不能仅依据 SQL 类型，必须结合**影响对象**与**影响范围**综合判断：

| 风险等级 | 说明 | 典型场景 |
|---------|------|---------|
| 严重 | 不可恢复或大范围破坏性操作 | DROP TABLE、TRUNCATE TABLE、无 WHERE 条件 DELETE、无 WHERE 条件 UPDATE、大范围 DELETE、大范围 UPDATE |
| 高 | 影响范围较大或结构变更 | ALTER TABLE、CREATE INDEX、大数据量 INSERT、大范围 MERGE |
| 中 | 普通数据修改 | 普通 DML（带 WHERE 条件的 INSERT/UPDATE/DELETE/MERGE） |
| 低 | 小范围轻量操作 | 小范围结构修改、COMMENT、小数据量 INSERT |

> **判断规则**：风险等级须结合影响对象（表/数据/结构）与影响范围（全表/分区/单行）综合判断。无 WHERE 条件的 DELETE/UPDATE 一律为严重；大范围 DML 须升级风险等级。

---

## 执行前检查

执行 SQL 前必须完成以下检查，任一不通过则停止执行：

### 一、SQL 解析（识别类型与禁止范围）
- 识别 SQL 类型（DDL / DML）
- 检查是否属于禁止范围（SELECT / 权限管理 / 备份恢复 / 主备切换 / 迁移 / 数据库级高危操作）
- 属于禁止范围则拒绝执行

### 二、目标确认（避免误操作环境）
- 确认数据库实例（实例名/实例 ID）
- 确认服务（服务名/服务标识）
- 确认环境（生产/测试/开发）
- 明确告知用户当前目标数据库环境，避免误操作生产/测试

### 三、风险评估
- 判断影响范围：表、数据、结构
- 结合影响对象与影响范围输出风险等级
- 大范围 DML 须明确提示影响行数预估

### 四、用户权限确认
- 执行用户具备相应 SQL 操作权限
- 数据库连接信息完整（实例/服务/连接串/凭据）

### 五、事务模式确认
- 确认 `transaction_mode`（manual / auto）
- manual 模式须明确不自动提交，须显式 COMMIT
- auto 模式须用户明确指定，不默认 auto

---

## 执行流程

必须严格按以下 6 个步骤执行，禁止跳过任何步骤：

### 步骤 1：SQL 解析
- 解析 SQL 文本，识别 SQL 类型（DDL / DML）
- 检查是否属于禁止范围（SELECT / 权限管理 / 备份恢复 / 主备切换 / 迁移 / 数据库级高危操作）
- 属于禁止范围则拒绝执行，输出拒绝原因

### 步骤 2：风险评估
- 判断影响范围：表、数据、结构
- 结合影响对象与影响范围输出风险等级
- 输出结构化风险提示

### 步骤 3：用户确认
- 必须询问：「是否确认执行该 SQL 操作？」
- 输出 SQL、风险、影响对象、预计影响
- 等待用户明确确认（确认状态 + 确认时间）
- 未确认时禁止执行，输出：「检测到 SQL 执行属于高风险操作，需要用户确认后执行。」
- `confirm_execute=true` 仅表示用户已确认意图，仍须输出确认记录
- `confirm_execute` 不得默认 true

### 步骤 4：执行 SQL
- 连接 YashanDB
- 执行用户 SQL（严格按提交的 SQL 文本执行，不修改、不优化、不扩大范围）
- 不自动补充 WHERE 条件
- 不自动删除限制条件

### 步骤 5：事务处理
- 根据 `transaction_mode` 处理事务
- manual 模式：执行后不自动提交，须用户显式 COMMIT
- auto 模式：执行后自动提交
- 事务异常时回滚并记录
- 不默认提交

### 步骤 6：结果输出
- 输出结构化执行报告（见「执行结果格式」）
- 包含：SQL 信息、风险评估、用户确认、执行结果、事务状态、异常信息、建议

---

## 执行结果格式

```
================================
YashanDB SQL 执行报告
================================

一、SQL信息
  SQL：<用户提交的 SQL 文本>
  类型：<DDL / DML>
  目标对象：<表/索引/视图/序列等>

二、风险评估
| 项目       | 结果                          |
|------------|-------------------------------|
| 风险等级   | <严重 / 高 / 中 / 低>         |
| 影响范围   | <表 / 数据 / 结构 + 范围说明> |

三、用户确认
  确认状态：<已确认 / 未确认>
  确认时间：<确认时间，未确认则标注「等待确认」>

四、执行结果
  状态：<成功 / 失败 / 中止>
  影响行数：<影响行数，DDL 或未执行则标注「不适用」>
  执行时间：<执行耗时>

五、事务状态
  提交：<已提交 / 未提交 / 不适用>
  回滚：<已回滚 / 否>

六、异常信息
  <无异常 / 错误码 + 错误原因，不暴露原始报错栈>

七、建议
  - <成功：建议验证执行结果>
  - <失败：建议人工排查原因，不自动重试>
  - <其他建议>

================================
```

---

## 异常处理

- **情况 1：用户未确认执行**
  - 输出：「检测到 SQL 执行属于高风险操作，需要用户确认后执行。」
  - 禁止执行，等待确认

- **情况 2：SQL 属于禁止范围**
  - 拒绝执行
  - 输出拒绝原因（SELECT / 权限管理 / 备份恢复 / 主备切换 / 迁移 / 数据库级高危操作）
  - 提示对应负责技能（如「权限操作由 db-yashandb-audit-permission 负责审计」）

- **情况 3：权限不足**
  - 停止执行
  - 输出权限不足提示，不暴露原始报错栈

- **情况 4：执行失败**
  - 输出错误原因（结构化提示，禁止泄露原始报错栈）
  - 不自动重试，建议人工排查

- **情况 5：事务异常**
  - 回滚并记录
  - 输出事务异常提示，不暴露原始报错栈

- **情况 6：参数缺失或不合法**
  - `sql_text` 缺失：输出「请提供待执行的 SQL 文本」
  - `database_info` 缺失：输出「请提供数据库连接信息（实例/服务/环境/连接串）」
  - 未确认：输出「请确认后执行」

- 所有异常仅输出结构化错误提示，**禁止泄露原始报错栈**

---

## 安全要求（safe_level: danger）

本技能执行真实数据库变更操作，可能影响数据、数据库结构与业务运行，**必须执行二次确认**。

### 严格禁止
- 无确认执行 SQL
- 自动修改 SQL（优化 / 补充 WHERE / 删除限制条件）
- 自动优化 SQL
- 自动扩大执行范围
- 自动补充 WHERE
- 自动删除限制条件
- 自动重试失败 SQL
- 自动提交事务（manual 模式须显式提交）
- 自动选择目标数据库（必须用户明确提供）
- 默认 `confirm_execute=true`（必须默认 false，等待确认）
- 执行 SELECT 查询
- 执行权限管理操作（CREATE/ALTER/DROP USER、GRANT/REVOKE）
- 执行备份恢复操作（BACKUP/RESTORE/RECOVER）
- 执行主备切换操作（SWITCHOVER/FAILOVER）
- 执行迁移命令
- 执行数据库级高危操作（DROP DATABASE/ALTER DATABASE）

### 输出表达约束
- 禁止输出「已优化」「已修复」
- 只能输出「执行成功」「执行失败」

### 表达方式（事实 / 判断 / 执行）

所有结论统一采用「事实 → 判断 → 执行」三层分离：

- **事实**：用户提交的 SQL 文本与数据库连接信息（SQL 类型、目标对象、影响范围）
- **判断**：基于事实的风险评估（如「UPDATE 语句无 WHERE 条件，存在全表更新风险，风险等级严重」、「DROP TABLE 将删除表结构与数据，不可恢复」）
- **执行**：经用户二次确认后执行 SQL（如「已确认，执行 SQL」、「执行成功，影响行数 N」）

> 不能假设用户未提供的信息。未提供的 SQL 文本/数据库连接信息必须明确说明需要补充，不自行假设。不能在没有用户确认的情况下执行 SQL。不能自动修改用户提交的 SQL 文本。
