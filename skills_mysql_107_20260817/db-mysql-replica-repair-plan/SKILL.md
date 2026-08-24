---
name: "db-mysql-replica-repair-plan"
description: "用于生成 MySQL 从库复制中断修复方案，覆盖 Last_SQL_Error 事务冲突、GTID 间隙、中继日志（relay log）损坏等典型中断场景，产出跳过事务、重建复制、修复中继日志的步骤序列与风险评估。适用场景：当从库复制因报错中断（Replica_SQL_Running=No）、需生成跳过事务/GTID 间隙填补/中继日志修复步骤时触发。禁用场景：本技能为方案/命令生成，严禁实际执行复制修复、不跳过未知事务、不重建实例、不修改业务数据，仅产出修复方案与命令步骤，不调用其他 Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "replica_host"
    type: "string"
    required: true
    default: ""
    desc: "复制中断的从库地址（host:port）"
  - name: "error_info"
    type: "string"
    required: false
    default: ""
    desc: "复制错误信息（如 Last_SQL_Error 内容或错误号，用于精准生成修复方案）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 复制中断修复方案生成

> 本技能为 db-ops 类方案/预案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出复制中断修复的方案与命令步骤，不直接执行。

## 核心能力
- 生成从库复制中断修复方案：Last_SQL_Error 事务冲突处理、GTID 间隙填补、中继日志损坏修复、复制重启与验证步骤，附风险与数据一致性提示。

## 适用场景
- 从库复制因报错中断（Replica_SQL_Running=No）。
- 需生成跳过特定事务、填补 GTID 间隙、修复中继日志的步骤。
- 排查复制中断根因并设计修复路径。

## 禁用场景 / 安全边界
- 不实际执行复制修复、不跳过未知事务、不重建实例。
- 不修改业务数据、不执行破坏性操作。
- 不调用其他 Skill，仅按需手动触发，仅产出方案与命令。

## 执行逻辑（方案生成步骤）
1. 读取 replica_host / error_info，识别中断类型（SQL 线程错/IO 线程错/中继日志损坏/GTID 间隙）。
2. 生成对应诊断命令（SHOW REPLICA STATUS\G 关键字段定位）。
3. 按中断类型生成修复方案：
   - 事务冲突（如 1062 重复键）：GTID 模式用空事务跳过，非 GTID 用特定跳过。
   - GTID 间隙：通过空事务补齐缺失 GTID。
   - 中继日志损坏：重建复制（RESET REPLICA 后重新 CHANGE + START）。
4. 生成修复后验证命令（复制线程恢复、延迟归零、数据一致性建议）。
5. 输出结构化修复方案与风险提示。

## 方案模板输出（命令仅生成，不执行）

### 诊断
```sql
SHOW REPLICA STATUS\G
-- 关注：Last_SQL_Error / Last_SQL_Errorno / Retrieved_Gtid_Set / Executed_Gtid_Set
```

### 场景A：GTID 模式 - 跳过单事务冲突
```sql
-- 在从库注入空事务补齐冲突 GTID（需先确认该事务可安全跳过）
SET GTID_NEXT='<冲突的 GTID>';
BEGIN; COMMIT;
SET GTID_NEXT='AUTOMATIC';
START REPLICA;
```

### 场景B：非 GTID 模式 - 跳过指定事件
```sql
STOP REPLICA;
SET GLOBAL sql_slave_skip_counter = 1;   -- 跳过 1 个事件（谨慎，需确认）
START REPLICA;
```

### 场景C：中继日志损坏 / 复制需重建
```sql
STOP REPLICA;
RESET REPLICA;                            -- 清除中继日志与复制元数据（不删除数据）
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='<source>', SOURCE_AUTO_POSITION=1;
START REPLICA;
```

## 异常处理
- error_info 缺失：给出通用诊断流程，按最常见中断类型（事务冲突）提供默认方案，并提示补充错误号以精准化。
- 涉及数据不一致风险（如跳过事务可能导致主从数据偏差）：明确标注"跳过即可能引入数据差异，修复后需做一致性校验"（一致性校验由复制校验专项技能负责；本技能不调用其他 Skill）。

## 输出格式
结构化修复方案文档，包含：中断类型判定、诊断命令、针对性修复步骤、修复后验证、风险提示（数据一致性）。
