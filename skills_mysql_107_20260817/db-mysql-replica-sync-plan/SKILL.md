---
name: "db-mysql-replica-sync-plan"
description: "用于生成 MySQL 主从数据补偿方案，产出 pt-table-sync 执行步骤，将主从不一致的数据差异回放补偿到从库。适用场景：当主从数据不一致、需生成 pt-table-sync 补偿步骤、回放差异数据到从库时触发。禁用场景：本技能为方案/命令生成，严禁实际执行 pt-table-sync、不修改主库数据、不在线直跑修复、不破坏从库业务，仅产出补偿方案与命令步骤，不调用其他 Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "master_host"
    type: "string"
    required: true
    default: ""
    desc: "主库地址（host:port，作为差异数据源）"
  - name: "replica_host"
    type: "string"
    required: true
    default: ""
    desc: "从库地址（host:port，待补偿目标）"
  - name: "table_name"
    type: "string"
    required: false
    default: ""
    desc: "目标表名（格式 db.table，不填表示根据校验结果全量补偿）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 主从数据补偿方案生成

> 本技能为 db-ops 类方案/预案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出 pt-table-sync 数据补偿的方案与命令步骤，不直接执行。

## 核心能力
- 生成主从数据补偿方案：基于 pt-table-checksum 差异结果，产出 pt-table-sync 执行命令，将差异数据从主库回放补偿到从库，附执行前检查与回滚建议。

## 适用场景
- 主从数据不一致需补偿修复。
- 生成 pt-table-sync 执行步骤、回放差异数据到从库。
- 在一致性校验发现差异后的修复环节（一致性校验由复制校验专项技能负责；本技能不调用其他 Skill）。

## 禁用场景 / 安全边界
- 不实际执行 pt-table-sync、不修改主库数据。
- 不在线直跑修复、不破坏从库业务数据。
- 不调用其他 Skill，仅按需手动触发，仅产出补偿方案与命令。

## 执行逻辑（方案生成步骤）
1. 读取 master_host / replica_host / table_name，确认补偿范围（建议先执行一致性校验得到差异清单；校验由复制校验专项技能负责，本技能不调用其他 Skill）。
2. 生成执行前检查清单（从库复制已停或锁定、确认差异表、业务低峰窗口）。
3. 生成 pt-table-sync 命令（连接主库、指定从库、库表过滤、--print 预演优先）。
4. 生成执行与验证步骤（仅在从库补偿、校验追平）。
5. 输出结构化补偿方案与回退建议。

## 方案模板输出（命令仅生成，不执行）

### 执行前检查
```sql
-- 从库：建议先停止复制以避免补偿期间复制冲突
STOP REPLICA;   -- 仅补偿阶段，完成后恢复
```

### 生成补偿命令（建议先 --print 预演）
```bash
# 预演（仅打印将执行的 REPLACE/DELETE，不实际执行）
pt-table-sync --print \
  h=<master_host>,P=<master_port>,u=<sync_user>,p=<pwd> \
  h=<replica_host>,P=<replica_port>,u=<sync_user>,p=<pwd> \
  --databases=<db> --tables=<table>

# 实际执行（在主库侧指定，工具将变更仅应用到从库）
pt-table-sync \
  h=<master_host>,P=<master_port>,u=<sync_user>,p=<pwd> \
  h=<replica_host>,P=<replica_port>,u=<sync_user>,p=<pwd> \
  --databases=<db> --tables=<table> \
  --execute
```

### 验证
```sql
-- 补偿后重新执行一致性校验（由复制校验专项技能负责）确认 DIFFS=0；本技能不调用其他 Skill。
-- 从库恢复复制
START REPLICA;
```

## 异常处理
- 未提供差异来源（未先校验）：建议先执行一致性校验获得精确差异，避免全表误补偿；校验由复制校验专项技能负责，本技能不调用其他 Skill。
- table_name 缺失：默认按校验差异全量补偿，并提示大表需在业务低峰、分批执行。

## 输出格式
结构化补偿方案文档，包含：执行前检查、pt-table-sync 预演/执行命令、验证步骤、回退建议（STOP REPLICA 期间可中断）。
