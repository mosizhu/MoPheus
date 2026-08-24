---
name: "db-kingbase-replication-slot-manage"
description: "Kingbase复制槽专项管理技能。核心能力：物理/逻辑复制槽创建、删除、监控、故障处理；主备库复制槽关联诊断；WAL保留策略调整。适用场景：复制槽生命周期管理、备库激活复制槽、复制槽异常排查、max_replication_slots参数调整。禁用场景：不执行主从切换、不修改流复制拓扑。"
version: "v1.0.0"
tags:
  - "db-modify"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
  - name: "slot_name"
    type: "string"
    required: false
    default: ""
    desc: "复制槽名称（可选）"
  - name: "slot_type"
    type: "string"
    required: false
    default: "physical"
    desc: "复制槽类型：physical/logical（默认physical）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 复制槽专项管理技能

> 负责Kingbase复制槽的全生命周期管理。Kingbase V8R6和V9均完全支持物理和逻辑复制槽。本技能提供复制槽创建、删除、监控、故障处理的可控轻量变更能力。

---

## 〇、Kingbase配置文件与复制槽命名

> ⚠️ **重要**: Kingbase与PostgreSQL配置文件命名不同！

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |

**备库激活复制槽的关键配置**（在备库 `kingbase.auto.conf`）：

```ini
primary_conninfo = 'user=repl_user password=<密码> host=<主库IP> port=54321 application_name=standby01'
primary_slot_name = 'standby_slot_01'  # 关键：激活复制槽
```

---

## 一、推理框架：复制槽管理决策链

```
需要管理复制槽
    |
    v
[步骤1] 版本与能力确认
    | V8R6 ✅ / V9 ✅ 均支持
    v
[步骤2] 资源评估
    | max_replication_slots / 已使用数量
    v
[步骤3] 根据意图路由
    | 创建 → sys_create_*_replication_slot
    | 删除 → sys_drop_replication_slot
    | 监控 → sys_replication_slots + sys_stat_replication
    | 故障 → 诊断表 + 异常处理
    v
[步骤4] 执行轻量变更
```

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 实例版本 | SELECT version(); | V8R6或V9 |
| 当前复制槽数量 | SELECT count(*) FROM sys_replication_slots; | 低于 max_replication_slots |
| max_replication_slots值 | SHOW max_replication_slots; | 记录当前值 |
| 目标slot是否已存在 | SELECT * FROM sys_replication_slots WHERE slot_name='<name>'; | 不存在 |
| 当前WAL位置 | SELECT sys_current_wal_lsn(); | 记录基线 |

### 2.2 物理复制槽管理

#### 2.2.1 创建物理复制槽

```sql
-- 创建物理复制槽（用于流复制备库）
SELECT sys_create_physical_replication_slot('standby_slot_01');

-- 创建时立即预留位点（V9+支持）
-- SELECT sys_create_physical_replication_slot('standby_slot_01', true);

-- 验证创建结果
SELECT slot_name, slot_type, active, restart_lsn
FROM sys_replication_slots
WHERE slot_name = 'standby_slot_01';
```

**回滚**：
```sql
SELECT sys_drop_replication_slot('standby_slot_01');
```

#### 2.2.2 删除物理复制槽

> ⚠️ **危险操作**: 删除前必须确认无备库正在使用！

```sql
-- 删除前检查：确认无活跃连接
SELECT slot_name, active, restart_lsn
FROM sys_replication_slots
WHERE slot_name = '<slot_name>';

-- 若active=true，需先停备库或切换复制槽
-- 若active=false，删除前确认无业务影响

-- 执行删除
SELECT sys_drop_replication_slot('<slot_name>');

-- 验证删除
SELECT count(*) FROM sys_replication_slots WHERE slot_name = '<slot_name>';
-- 预期: 0
```

**回滚**: 物理复制槽删除后无法恢复，需重新创建（`sys_create_physical_replication_slot`）。

### 2.3 逻辑复制槽管理

#### 2.3.1 创建逻辑复制槽

```sql
-- 创建逻辑复制槽（需指定输出插件）
SELECT sys_create_logical_replication_slot(
    'logical_slot_01',
    'test_decoding'  -- 输出插件，Kingbase常用mpp_decoding
);

-- 验证
SELECT slot_name, slot_type, plugin, database
FROM sys_replication_slots
WHERE slot_name = 'logical_slot_01';
```

**回滚**：
```sql
SELECT sys_drop_replication_slot('logical_slot_01');
```

#### 2.3.2 推进逻辑复制槽位点

```sql
-- 查看当前confirmed_flush_lsn
SELECT slot_name, confirmed_flush_lsn
FROM sys_replication_slots
WHERE slot_name = 'logical_slot_01';

-- 手动推进（需谨慎，可能导致数据丢失）
-- SELECT sys_replication_slot_advance('logical_slot_01', '0/1A2B3C4D');
```

### 2.4 复制槽参数调整

#### 2.4.1 max_replication_slots 调整

```sql
-- 查看当前值
SHOW max_replication_slots;

-- 调整（需重启实例生效，仅提供方案）
-- ALTER SYSTEM SET max_replication_slots = 20;
-- SELECT sys_reload_conf();
-- 注意: 需重启实例生效
```

**回滚**：
```sql
-- ALTER SYSTEM SET max_replication_slots = <原值>;
-- SELECT sys_reload_conf();
```

#### 2.4.2 WAL保留策略调整

```sql
-- 查看当前WAL保留策略
SHOW wal_keep_size;
SHOW max_slot_wal_keep_size;

-- 调整（V8R6及以下使用wal_keep_segments，V9使用wal_keep_size）
-- ALTER SYSTEM SET wal_keep_size = '2GB';
-- ALTER SYSTEM SET max_slot_wal_keep_size = '10GB';
-- SELECT sys_reload_conf();
```

**回滚**：
```sql
-- ALTER SYSTEM SET wal_keep_size = '<原值>';
-- ALTER SYSTEM SET max_slot_wal_keep_size = '<原值>';
-- SELECT sys_reload_conf();
```

### 2.5 变更后验证

| 验证项 | 验证SQL | 预期结果 |
|--------|--------|---------|
| 复制槽存在 | SELECT * FROM sys_replication_slots WHERE slot_name='<name>'; | 返回记录 |
| 复制槽活跃 | 检查active字段 | 与备库连接状态一致 |
| 备库关联 | sys_replication_slots LEFT JOIN sys_stat_replication | 备库application_name匹配 |
| 参数生效 | SHOW max_replication_slots; | 显示新值 |

---

## 三、查询/操作SQL章节

### 3.1 复制槽全量状态查询

```sql
-- 复制槽详细状态
SELECT slot_name,
       plugin,
       slot_type,
       database,
       active,
       restart_lsn,
       confirmed_flush_lsn,
       xmin,
       catalog_xmin,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS restart_lag_bytes,
       sys_size_pretty(sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn)) AS restart_lag_pretty,
       sys_wal_lsn_diff(sys_current_wal_lsn(), confirmed_flush_lsn) AS confirmed_lag_bytes
FROM sys_replication_slots
ORDER BY slot_name;

-- 复制槽资源使用汇总
SELECT
    count(*) AS total_slots,
    count(*) FILTER (WHERE active) AS active_slots,
    count(*) FILTER (WHERE NOT active) AS inactive_slots,
    count(*) FILTER (WHERE slot_type = 'physical') AS physical_slots,
    count(*) FILTER (WHERE slot_type = 'logical') AS logical_slots,
    (SELECT setting::int FROM sys_settings WHERE name='max_replication_slots') AS max_slots
FROM sys_replication_slots;
```

### 3.2 复制槽与备库关联诊断

```sql
-- 主库：复制槽与流复制连接关联
SELECT s.slot_name,
       s.slot_type,
       s.active AS slot_active,
       s.restart_lsn,
       r.pid AS replica_pid,
       r.client_addr AS standby_ip,
       r.application_name,
       r.state AS replication_state,
       r.sent_lsn,
       r.write_lsn,
       r.flush_lsn,
       r.replay_lsn,
       sys_wal_lsn_diff(r.sent_lsn, r.replay_lsn) AS replay_lag_bytes
FROM sys_replication_slots s
LEFT JOIN sys_stat_replication r ON s.slot_name = r.application_name
ORDER BY s.slot_name;

-- 备库：验证 primary_slot_name 配置
-- 在备库执行：SHOW primary_slot_name;
-- 或查询kingbase.auto.conf中primary_slot_name配置
```

### 3.3 复制槽WAL堆积诊断

```sql
-- 复制槽WAL堆积（inactive或未被消费）
SELECT slot_name,
       slot_type,
       active,
       restart_lsn,
       confirmed_flush_lsn,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS restart_lag_bytes,
       sys_wal_lsn_diff(sys_current_wal_lsn(), confirmed_flush_lsn) AS confirmed_lag_bytes,
       sys_size_pretty(sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn)) AS restart_lag_pretty
FROM sys_replication_slots
WHERE sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) > 1073741824  -- 1GB
ORDER BY restart_lag_bytes DESC;
```

### 3.4 复制槽资源预警

```sql
-- 资源预警查询
SELECT
    (SELECT setting::int FROM sys_settings WHERE name='max_replication_slots') AS max_slots,
    count(*) AS used_slots,
    (SELECT setting::int FROM sys_settings WHERE name='max_replication_slots') - count(*) AS remaining_slots,
    ROUND(count(*)::numeric / (SELECT setting::int FROM sys_settings WHERE name='max_replication_slots') * 100, 2) AS usage_pct
FROM sys_replication_slots;
```

---

## 四、备库激活复制槽完整操作流程

### 4.1 主库侧操作

```sql
-- 1. 创建复制用户（如不存在）
--    ⚠️ 安全红线：严禁在 SKILL.md 中硬编码明文口令。
--       复制用户口令必须从密钥管理系统 / 环境变量注入，或要求用户以参数传入，
--       例如通过 psql 变量 :'repl_password' 传入，绝不以明文写死。
CREATE USER repl_user WITH REPLICATION PASSWORD :'repl_password' LOGIN;

-- 2. 配置流复制权限（修改sys_hba.conf）
-- 在 kingbase.conf 同目录的 sys_hba.conf 添加：
-- host replication repl_user <备库IP>/32 md5

-- 3. 创建物理复制槽
SELECT sys_create_physical_replication_slot('standby_slot_01');

-- 4. 验证
SELECT slot_name, slot_type, active, restart_lsn
FROM sys_replication_slots
WHERE slot_name = 'standby_slot_01';
```

### 4.2 备库侧操作（需由DBA在维护窗口执行）

```bash
# 1. 使用 sys_basebackup 初始化备库（-R 参数自动生成 kingbase.auto.conf）
sys_basebackup -h <主库IP> -p 54321 -U repl_user \
    -D /data/standby01 \
    -Xs -P -v \
    -S standby_slot_01 \
    -R

# -R 自动在 kingbase.auto.conf 中生成：
# primary_conninfo = '...'
# primary_slot_name = 'standby_slot_01'

# 2. 启动备库
sys_ctl start -D /data/standby01

# 3. 验证备库启动并使用复制槽
ksql -h <备库IP> -p 54321 -U system -c "SELECT sys_is_in_recovery();"
```

### 4.3 主库侧验证

```sql
-- 确认备库已连接且使用复制槽
SELECT s.slot_name, s.active,
       r.client_addr, r.application_name, r.state,
       r.sent_lsn, r.replay_lsn
FROM sys_replication_slots s
LEFT JOIN sys_stat_replication r ON s.slot_name = r.application_name
WHERE s.slot_name = 'standby_slot_01';
```

---

## 五、常见问题排查

| 问题现象 | 可能原因 | 排查方向 |
|---------|---------|---------|
| 复制槽创建失败: `ERROR: all replication slots are in use` | max_replication_slots已达上限 | 清理无用复制槽或增大`max_replication_slots` |
| 复制槽创建失败: 权限不足 | 当前用户无REPLICATION权限 | 使用超级用户或授予REPLICATION权限 |
| 复制槽active=false | 备库未连接或`primary_slot_name`配置错误 | 检查备库`kingbase.auto.conf` |
| 复制槽WAL无限堆积 | 备库长时间未消费 | 修复备库连接或清理inactive复制槽 |
| 备库无法启动 | `primary_slot_name`与主库slot_name不匹配 | 对比主备配置 |
| 复制槽误删 | 无备份直接drop | 重新创建（同名） |

---

## 六、版本兼容性说明（V8R6 vs V9）

| 项目 | V8R6 | V9 | 说明 |
|-----|-----|-----|------|
| 物理复制槽 | ✅ 支持 | ✅ 支持 | 两版本均完整支持 |
| 逻辑复制槽 | ✅ 支持 | ✅ 支持 | 插件名可能略有不同 |
| sys_create_physical_replication_slot | 支持 | 支持+增强 | V9支持预留位点参数 |
| wal_keep_segments / wal_keep_size | 使用wal_keep_segments | 使用wal_keep_size | V9重命名了保留参数 |
| max_slot_wal_keep_size | 部分支持 | 完整支持 | V9支持单slot级WAL保留 |

**V8R6 → V9 升级注意**：
- 升级后需将 `wal_keep_segments` 转换为 `wal_keep_size`（GB单位）
- V9的逻辑复制插件名可能变化，需参考Kingbase V9插件列表

---

## 七、推理总结

本技能聚焦Kingbase复制槽的完整生命周期管理。核心能力：

1. **物理复制槽**：创建/删除/监控（`sys_create_physical_replication_slot` / `sys_drop_replication_slot`）
2. **逻辑复制槽**：创建/删除/推进位点（`sys_create_logical_replication_slot`）
3. **参数管理**：`max_replication_slots`、`wal_keep_size`、`max_slot_wal_keep_size`
4. **诊断监控**：复制槽健康状态、WAL堆积、资源使用率
5. **备库激活**：完整的主备配置流程与验证

**变更能力边界**：
- ✅ 可执行：创建/删除复制槽（需REPLICATION权限）、调整相关参数
- ❌ 不执行：主从切换、故障转移、修改流复制拓扑

> **适用场景**: 备库激活复制槽、复制槽异常排查、复制槽清理、参数扩容
