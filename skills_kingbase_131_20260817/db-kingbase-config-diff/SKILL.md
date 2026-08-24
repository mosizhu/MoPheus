---
name: "db-kingbase-config-diff"
description: "Kingbase主备/双实例GUC配置比对技能。核心能力：导出标准化配置快照、比对HA关键参数集、识别pending_restart与配置文件来源差异。适用场景：主备配置一致性检查、参数变更前后比对、升级前后差异核对。禁用场景：不修改任何参数、不执行ALTER SYSTEM、不重启实例。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "实例A地址（如主库）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "实例A端口（默认54321）"
  - name: "instance_host_b"
    type: "string"
    required: true
    default: ""
    desc: "实例B地址（如备库/对比实例）"
  - name: "instance_port_b"
    type: "integer"
    required: false
    default: 54321
    desc: "实例B端口（默认54321）"
  - name: "compare_scope"
    type: "string"
    required: false
    default: "ha"
    desc: "比对范围：ha(HA关键参数集) / all(全量GUC)"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# db-kingbase-config-diff

## 一、推理框架

```text
[用户请求]
    |
    +-- 主备配置一致性检查? --> 分别导出A/B实例配置快照后比对
    +-- 比对HA关键参数? --> 执行HA关键参数集查询(compare_scope=ha)
    +-- 全量GUC比对? --> 执行全量sys_settings导出(compare_scope=all)
    +-- 识别待重启差异? --> 关注 pending_restart = true 的项
    +-- 定位来源差异? --> 关注 sourcefile / sourceline 不一致
    +-- 修改参数以消除差异? --> 超出范围，仅输出比对报告
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- 单条数据库连接只能查询一个实例，本技能提供"标准化配置快照导出"SQL，需在 A、B 两实例分别执行后由 DBA 比对（或借助 diff 工具）
- 主备配置不一致是复制中断、切换失败的隐性根因，HA 关键参数集比对优先
- 本技能仅做导出与差异识别，不执行任何 ALTER SYSTEM / 重启

## 二、查询/操作SQL章节

### 2.1 标准化配置快照导出（在 A、B 两实例分别执行）

```sql
-- 全量 GUC 导出（compare_scope=all）：输出可用于 diff 的稳定文本
SELECT name || '=' || setting AS guc_line
FROM sys_settings
ORDER BY name;

-- 带来源信息的全量导出（用于定位不一致根因）
SELECT name, setting, unit, source, sourcefile, sourceline, pending_restart
FROM sys_settings
ORDER BY name;
```

### 2.2 HA 关键参数集比对（compare_scope=ha，推荐）

```sql
-- 在主、备分别执行，比对输出是否一致
SELECT name, setting, unit, pending_restart
FROM sys_settings
WHERE name IN (
  'shared_buffers', 'max_connections', 'wal_level', 'synchronous_commit',
  'archive_mode', 'archive_command', 'hot_standby', 'max_wal_senders',
  'max_replication_slots', 'wal_keep_size', 'wal_keep_segments',
  'timezone', 'server_encoding', 'client_encoding', 'data_checksums',
  'full_page_writes', 'checkpoint_timeout', 'checkpoint_completion_target',
  'max_prepared_transactions', 'max_locks_per_transaction', 'dynamic_library_path'
)
ORDER BY name;
```

### 2.3 待重启 / 配置来源差异识别

```sql
-- 查找需要重启才能生效的差异项（pending_restart = true）
SELECT name, setting, pending_restart, sourcefile
FROM sys_settings
WHERE pending_restart = true
ORDER BY name;

-- 查找由配置文件显式设置的参数及其来源文件与行号
SELECT name, setting, sourcefile, sourceline
FROM sys_settings
WHERE sourcefile IS NOT NULL
ORDER BY name;
```

### 2.4 比对方法论（差异报告生成）

```text
步骤1：在实例A执行 2.1/2.2，保存为 a.txt
步骤2：在实例B执行 2.1/2.2，保存为 b.txt
步骤3：执行 diff a.txt b.txt，列出所有不一致行
步骤4：聚焦 HA 关键参数集的不一致项，以及 pending_restart 差异
步骤5：输出差异报告（参数名 / A值 / B值 / 是否需重启 / 来源文件）
```

## 三、版本兼容性说明（V8R6 vs V9）

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_settings 视图 | 支持 | 支持 | 两版本兼容 |
| pending_restart 列 | 支持 | 支持 | reload 后仍待重启的参数 |
| sourcefile/sourceline | 支持 | 支持 | 定位 kingbase.conf / kingbase.auto.conf |
| HA 关键参数名 | 基本一致 | 基本一致 | V9 新增部分 WAL 参数 |

**适配策略**：
- 主备版本应保持一致；若主备版本不同，部分参数名（如 wal_keep_size vs wal_keep_segments）需按版本分别比对
- V9 使用 wal_keep_size，V8R6 使用 wal_keep_segments，比对时需识别等价参数

## 四、能力边界与关联技能定位

### 本技能定位
Kingbase 配置比对专项技能。负责在双实例（主备、双活、升级前后）间导出标准化 GUC 快照并识别差异，聚焦 HA 关键参数一致性。

### 与关联技能的边界划分
- 与 config-show：config-show 查询单实例配置，本技能侧重双实例差异比对
- 与 config-simple-modify：参数修改属变更操作，超出本技能范围
- 与 ha-status-query：ha-status-query 关注复制运行状态，本技能关注配置一致性根因

## 五、推理总结

本技能聚焦 Kingbase 主备/双实例 GUC 配置比对。核心覆盖维度：
- 标准化快照：sys_settings 全量导出，可 diff
- HA 关键集：shared_buffers / wal_level / synchronous_commit 等一致性
- 待重启差异：pending_restart 标记
- 来源定位：sourcefile / sourceline 定位配置文件

本技能严格为"查询/比对"定位能力：
- 不执行 ALTER SYSTEM、不重启实例
- 差异消除由 DBA 在变更窗口执行，本技能仅输出比对报告
