# OceanBase Oracle 租户 SQL 审核 说明文档

## 能力简介
本技能为只读 SQL 审核技能，覆盖 SQL 规范性、性能、安全三大维度，对 SQL 进行多维度审核评估（31+ 审核项），输出结构化审核报告（评级 + 风险项 + 优化建议）。仅适用于 Oracle 租户模式。

## 适用场景
- SQL 上线前审核（开发提交 SQL 的合规性与性能检查）
- 代码 Review 中的 SQL 质量评估（Oracle 模式）
- 慢 SQL 深度分析与优化方向定位
- 定期 SQL 质量巡检（从审计日志中筛查问题 SQL）
- SQL 规范培训与反模式识别
- Oracle 迁移到 OceanBase 的 SQL 兼容性审核

## 触发话术
- "审核一下 OceanBase Oracle 租户的 SQL 质量"
- "帮我做 SQL 审核，检查 OceanBase Oracle 租户的 SQL 规范性"
- "OceanBase Oracle 租户 SQL 上线审核"
- "检查这段 Oracle 模式的 SQL 有没有性能问题"
- "分析 OceanBase Oracle 租户的 TOP 慢 SQL 并给出优化建议"
- "OceanBase Oracle 租户 SQL 安全审核"
- "帮我审查一下 OceanBase Oracle 租户中是否有危险的 SQL 操作"
- "OceanBase Oracle 租户 SQL 质量巡检"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | OceanBase 实例地址（host:port） |
| audit_mode | string | 否 | full | 审核模式：full（全维度）/ standard（规范性）/ performance（性能）/ security（安全）/ sql_text（指定 SQL 文本审核） |
| sql_text | string | 否 | | 待审核的 SQL 文本（audit_mode=sql_text 时必填） |
| time_range_minutes | integer | 否 | 60 | SQL 审计分析时间范围（分钟） |
| top_n | integer | 否 | 20 | TOP N SQL 数量 |

## 审核维度

| 维度 | 审核项数 | 核心检查内容 |
|------|---------|------------|
| SQL 规范性 | 14 项 | SELECT *、缺少 WHERE、NULL 比较、INSERT 无字段、CONNECT BY 规范、MERGE 规范等 |
| SQL 性能 | 11 项 | 全表扫描、计划缓存命中率、高耗时、大结果集、隐式转换、ROWNUM 分页、HINT 滥用、CONNECT BY 深度等 |
| SQL 安全 | 12 项 | DROP/TRUNCATE 操作、无条件写操作、SQL 注入、EXECUTE IMMEDIATE、DBMS_ 包调用、系统 Schema 操作等 |

## 审核评级

| 评级 | 含义 | 判定标准 |
|------|------|---------|
| PASS | 通过 | 无 FAIL 项，WARN 项 ≤ 2 |
| WARN | 警告 | 无 FAIL 项，WARN 项 > 2；或含 1 个 FAIL 但非严重 |
| FAIL | 不通过 | 含 2 个及以上 FAIL 项；或含严重 FAIL（无 WHERE 写操作、DROP、SQL 注入） |

## 输出示例

```text
=== OceanBase Oracle 租户 SQL 审核报告 ===
审核时间: 2026-08-20 15:30:00
审核模式: full
分析范围: 最近 60 分钟
审核 SQL 总数: 132

--- 整体评估 ---
审核总分: 68/100
整体评级: WARN
PASS: 105 条 | WARN: 21 条 | FAIL: 6 条

--- 审核维度汇总 ---
[!] SQL 规范性: WARN (FAIL 2 项, WARN 9 项)
[!] SQL 性能:   WARN (FAIL 3 项, WARN 8 项)
[✓] SQL 安全:   PASS (FAIL 1 项, WARN 4 项)

--- FAIL 项详情 ---
| # | SQL_ID | 审核维度 | 审核项 | 风险描述 | SQL 预览 |
|---|--------|---------|--------|---------|---------|
| 1 | a1b2c3d4 | 安全 | 无条件 DELETE | 缺少 WHERE 子句 | DELETE FROM temp_logs |
| 2 | e5f6g7h8 | 规范 | NULL 比较 | 使用 = NULL | SELECT * FROM t WHERE name = NULL |
| 3 | i9j0k1l2 | 性能 | 高耗时 | 平均耗时 18.5s | SELECT /*+ PARALLEL(8) */ ... |

--- WARN 项详情 ---
| # | SQL_ID | 审核维度 | 审核项 | 风险描述 | 优化建议 |
|---|--------|---------|--------|---------|---------|
| 1 | m3n4o5p6 | 规范性 | SELECT * | 使用通配符查询 | 明确指定所需字段 |
| 2 | q7r8s9t0 | 性能 | CONNECT BY 深度 | 层级查询深度 15 层 | 添加 LEVEL <= 10 限制 |

--- TOP 问题 SQL 排行 ---
| 排名 | SQL_ID | 审核分数 | 执行次数 | 平均耗时(s) | 主要问题 |
|------|--------|---------|---------|------------|---------|
| 1 | i9j0k1l2 | 30 | 2500 | 18.5 | 全表扫描/PARALLEL 滥用/高耗时 |
| 2 | a1b2c3d4 | 45 | 420 | 0.3 | 无条件 DELETE |

--- 优化建议汇总 ---
1. 索引建议：
   - orders 表的 customer_id 字段建议创建全局索引（当前全表扫描，影响 2500 次/小时）
2. SQL 改写建议：
   - SQL_ID m3n4o5p6: 将 SELECT * 改为指定字段列表
   - SQL_ID q7r8s9t0: CONNECT BY 添加 LEVEL <= 10 限制递归深度
   - SQL_ID u1v2w3x4: ROWNUM 多层嵌套分页改为 FETCH FIRST N ROWS ONLY
3. 安全加固：
   - SQL_ID a1b2c3d4: 禁止无条件 DELETE，建议增加 WHERE 条件确认删除范围
   - SQL_ID y5z6a7b8: 避免 EXECUTE IMMEDIATE 拼接用户输入，使用绑定变量
4. 性能优化：
   - SQL_ID i9j0k1l2: 评估 PARALLEL(8) 是否合理，建议降低并行度或改用索引
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询、分析与建议。
- 不执行任何 DDL/DML、不创建索引、不修改系统参数、不终止会话，全程可追溯、无高危。

## 功能限制
- 不执行任何 DDL/DML（不创建索引、不修改表结构、不执行 SQL）
- 不修改系统参数（不执行 ALTER SYSTEM SET）
- 不终止会话（不执行 KILL）
- 不刷新统计信息（不执行 DBMS_STATS.GATHER_TABLE_STATS）
- 不清理缓存（不执行 ALTER SYSTEM FLUSH PLAN CACHE）
- 不调用其它 Skill、不自动修复
- 仅适用于 Oracle 租户模式，MySQL 租户请使用 `db-oceanbase-audit-sql-mysql`

## 版本兼容性
- 支持 OceanBase 4.x Oracle 租户模式
- 视图前缀：`SYS.GV$OB_*`
- 使用 `ROWNUM` 限制行数，`SYSDATE - N / 1440` 计算时间范围，`SUBSTR()` 截取字符串
- 3.x 版本部分视图名称有差异，不在本技能支持范围内

## 版本记录
- v1.0.0（2026-08-20）：初始版本，基于 OceanBase 4.x Oracle 租户的 SYS.GV$OB_* 系列视图进行 SQL 审核（规范性/性能/安全 37 项审核），含 Oracle 特有语法检查（CONNECT BY、MERGE、EXECUTE IMMEDIATE、DBMS_*、HINT 审核），输出结构化审核报告与优化建议。