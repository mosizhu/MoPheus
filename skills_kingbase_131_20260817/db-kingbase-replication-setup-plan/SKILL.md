---
name: "db-kingbase-replication-setup-plan"
description: "Kingbase流复制搭建方案生成技能。核心能力：生成sys_basebackup命令、主库sys_hba.conf配置、备库kingbase.conf standby配置、复制槽创建、启动序列，含同步vs异步模式选择。适用场景：规划在主库与备库之间搭建流复制、选择同步或异步模式、生成标准化部署命令。禁用场景：不实际执行复制搭建、不修改线上实例配置。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase主库地址（host:port）"
  - name: "standby_host"
    type: "string"
    required: false
    default: ""
    desc: "备库地址（host:port）"
  - name: "sync_mode"
    type: "string"
    required: false
    default: "async"
    desc: "同步模式：sync/async"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 流复制搭建方案生成

> 生成 sys_basebackup 命令、主库 sys_hba.conf 配置、备库 kingbase.conf standby 配置、复制槽创建、启动序列，含同步 vs 异步模式选择。仅产出方案与命令步骤，不实际执行复制搭建。

---

## 一、流复制搭建推理框架

```
需要搭建流复制
        |
    确定同步模式
    /           \
  同步(sync)     异步(async)
  |               |
  零数据丢失      允许少量丢失
  性能影响大      性能影响小
  |               |
  适用金融场景    适用一般场景
  |               |
  配置synchronous_standby_names
  |               |
生成主库配置 + 备库配置 + 复制账号 + sys_basebackup命令
  |
输出完整搭建方案
```

### 1.1 同步模式对比矩阵

| 维度 | 同步模式(sync) | 异步模式(async) |
|------|----------------|-----------------|
| 数据丢失 | 零丢失(RPO=0) | 可能丢失部分数据 |
| 写入性能 | 有影响（等备库确认） | 无影响 |
| 适用场景 | 金融/核心交易 | 一般业务/报表 |
| 配置参数 | synchronous_standby_names | 不需要配置 |
| 可用性要求 | 备库故障主库阻塞 | 备库故障主库不受影响 |
| 复制槽 | 可选 | 推荐 |

---

## 二、主库配置方案

### 2.1 创建复制专用账号

```sql
-- 创建流复制专用账号
CREATE ROLE repl_user REPLICATION LOGIN PASSWORD '{repl_password}';

-- 限制连接来源（安全最佳实践）
-- 在sys_hba.conf中配置replication条目

-- 验证账号
SELECT rolname, rolreplication, rolcanlogin
FROM sys_roles
WHERE rolname = 'repl_user';
```

### 2.2 sys_hba.conf配置

```bash
# 主库sys_hba.conf添加复制条目
# 格式：type  database  user  address  method
host    replication    repl_user    {standby_ip}/32    scram-sha-256

# 或使用CIDR格式
host    replication    repl_user    192.168.1.0/24    scram-sha-256

# 重载配置
sys_ctl reload -D $PRIMARY_DATA
```

### 2.3 kingbase.conf主库参数

```bash
# 主库kingbase.conf关键参数
wal_level = replica                   # 流复制必须
max_wal_senders = 10                  # WAL发送进程数
max_replication_slots = 10            # 复制槽数量
wal_keep_size = '1GB'                 # 保留WAL大小
hot_standby = on                      # 允许备库查询

# 同步模式额外配置（如选择sync）
# synchronous_standby_names = 'FIRST 1 (standby1)'
# synchronous_commit = on

# 重载配置
sys_ctl reload -D $PRIMARY_DATA
```

### 2.4 创建复制槽（推荐）

```sql
-- 创建物理复制槽
SELECT sys_create_physical_replication_slot('standby1_slot');

-- 验证复制槽
SELECT slot_name, slot_type, active, restart_lsn
FROM sys_replication_slots
WHERE slot_name = 'standby1_slot';
```

---

## 三、备库配置方案

### 3.1 sys_basebackup初始化

```bash
# 步骤1：使用sys_basebackup从主库初始化备库
sys_basebackup \
    -h {primary_host} -p {primary_port} \
    -U repl_user -D $STANDBY_DATA \
    -Fp -Xs -P -R \
    --slot=standby1_slot

# 参数说明：
# -Fp: 以plain格式备份
# -Xs: 使用stream方式传输WAL
# -P: 显示进度
# -R: 自动生成standby配置
# --slot: 使用复制槽

# 步骤2：验证standby.signal文件已生成
ls -la $STANDBY_DATA/standby.signal
```

### 3.2 备库kingbase.conf配置

```bash
# 备库kingbase.conf关键参数
hot_standby = on                      # 允许备库查询
hot_standby_feedback = on             # 备库反馈给主库
max_wal_senders = 0                   # 备库不作为WAL发送者
wal_receiver_status_interval = 10s    # 状态上报间隔

# sys_basebackup -R 自动生成的连接配置
# cat $STANDBY_DATA/kingbase.auto.conf
# primary_conninfo = 'host={primary_host} port={primary_port} user=repl_user password={repl_password}'
# primary_slot_name = 'standby1_slot'

# 如使用复制槽，确认配置
# primary_slot_name = 'standby1_slot'
```

### 3.3 备库sys_hba.conf

```bash
# 备库sys_hba.conf允许应用只读查询
host    all    all    0.0.0.0/0    scram-sha-256

# 但禁止写入（备库本身就是只读的）
```

---

## 四、启动与验证

### 4.1 启动序列

```bash
# 步骤1：确认主库配置已生效
sys_ctl status -D $PRIMARY_DATA
sys_ctl reload -D $PRIMARY_DATA  # 确保配置重载

# 步骤2：启动备库
sys_ctl start -D $STANDBY_DATA

# 步骤3：等待备库连接主库
sleep 5

# 步骤4：验证复制状态（主库执行）
```

### 4.2 验证复制状态

```sql
-- 主库：查看复制连接
SELECT
    application_name,
    client_addr,
    state,
    sync_state,
    sent_lsn,
    write_lsn,
    flush_lsn,
    replay_lsn,
    sent_lsn - replay_lsn AS lag_bytes
FROM sys_stat_replication;

-- 主库：查看复制槽状态
SELECT
    slot_name,
    active,
    restart_lsn,
    wal_status
FROM sys_replication_slots;

-- 备库：查看WAL接收状态
SELECT
    status,
    sender_host,
    sender_port,
    slot_name,
    conninfo
FROM sys_stat_wal_receiver;

-- 备库：查看恢复状态
SELECT
    sys_is_in_recovery() AS in_recovery,
    sys_last_wal_replay_lsn() AS replay_lsn,
    sys_last_xact_replay_timestamp() AS last_replay_time;
```

### 4.3 数据一致性验证

```sql
-- 主库创建测试表
CREATE TABLE repl_test (id int, msg text);
INSERT INTO repl_test VALUES (1, 'replication test');

-- 备库查询（确认数据已同步）
SELECT * FROM repl_test;

-- 清理测试表
DROP TABLE repl_test;
```

---

## 五、同步模式配置（可选）

```bash
# 如选择同步复制，在主库kingbase.conf中配置
synchronous_standby_names = 'FIRST 1 (standby1)'
synchronous_commit = on

# 重载配置
sys_ctl reload -D $PRIMARY_DATA

# 验证同步状态
SELECT application_name, sync_state
FROM sys_stat_replication;
-- sync_state应显示为sync
```

---

## 六、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-replication-setup-plan:
- "流复制" / "主从复制" / "搭建备库" / "streaming replication"
- "sys_basebackup" / "物理复制" / "备库初始化"
- "同步复制" / "异步复制" / "synchronous_standby_names"
- "复制槽" / "replication slot" / "搭建主备"
```
