---
name: "db-kingbase-dr-drill-plan"
description: "Kingbase容灾切换演练方案技能。覆盖流复制主备切换演练、repmgr failover演练、应用连接切换（VIP/路由）、业务验证与回退步骤，产出故障注入、切换执行、业务验证与回退的步骤序列与演练SOP。注意Kingbase使用sys_前缀系统视图。适用场景：日常运维与故障排查中对应场景的查询/分析与方案输出。禁用场景：仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据"
version: "v1.0.0"
tags:
  - "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标Kingbase实例地址"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---

# Kingbase 容灾切换演练方案

## 一、演练场景矩阵

| 场景 | 演练类型 | 预期RTO | 预期RPO | 适用架构 |
|------|---------|--------|---------|---------|
| 主节点宕机 | 自动故障转移 | <60s | 0/秒级 | repmgr/Patroni |
| 主节点宕机 | 手动故障转移 | <5min | 0/秒级 | 流复制 |
| 机房级故障 | 跨地域切换 | <10min | 秒级 | 异步流复制 |
| 网络分区 | 仲裁触发转移 | <60s | 取决于模式 | repmgr+witness |
| 备库故障 | 单备降级 | N/A | 0 | 1主多备 |

## 二、演练前检查清单

### 2.1 流复制状态检查

```sql
-- 主库：检查复制连接状态
SELECT application_name,
       client_addr,
       state,
       sync_state,
       sent_lsn,
       write_lsn,
       flush_lsn,
       replay_lsn,
       write_lag,
       flush_lag,
       replay_lag,
       sys_wal_lsn_diff(sent_lsn, replay_lsn) AS lag_bytes
FROM sys_stat_replication;

-- 备库：检查WAL接收状态
SELECT status,
       sender_host,
       sender_port,
       slot_name,
       receive_start_lsn,
       written_lsn,
       flushed_lsn,
       latest_end_lsn,
       latest_end_time,
       EXTRACT(EPOCH FROM (now() - latest_end_time)) AS lag_seconds
FROM sys_stat_wal_receiver;

-- 检查复制槽状态
SELECT slot_name,
       plugin,
       slot_type,
       active,
       restart_lsn,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS retained_bytes
FROM sys_replication_slots;

-- 检查实例恢复状态（备库执行）
SELECT sys_is_in_recovery();
SELECT now() - sys_last_wal_receive_lsn() AS receive_lag;
```

### 2.2 repmgr 集群状态检查

```bash
# 查看repmgr集群拓扑
repmgr cluster show

# 查看集群事件历史
repmgr cluster event --limit=20

# 查看节点信息
repmgr node status

# 验证repmgrd守护进程
systemctl status repmgrd
```

## 三、流复制主备切换演练SOP

### 3.1 计划内切换（Switchover）

```
演练步骤：
┌─────────────────────────────────────────────────┐
│ T-30min: 演练前通知、应用准备维护窗口            │
│ T-15min: 执行前置检查（复制状态/延迟/集群健康）   │
│ T-5min:  暂停应用写入                             │
│ T-0:     执行主备切换                             │
│ T+1min:  验证新主库                               │
│ T+3min:  恢复应用连接                             │
│ T+5min:  业务功能验证                             │
│ T+30min: 观察期结束                               │
│ T+60min: 如需回退执行反向切换                     │
└─────────────────────────────────────────────────┘
```

```bash
# 流复制手动切换步骤

# 步骤1：在主库执行CHECKPOINT并切换WAL
su - kingbase
sys_ctl -D /data/kingbase/primary checkpoint
sys_switch_wal()

# 步骤2：在备库确认已追平主库
# 备库执行
SELECT sys_wal_lsn_diff(sys_last_wal_receive_lsn(), sys_last_wal_replay_lsn()) AS apply_lag;

# 步骤3：停止旧主库
sys_ctl -D /data/kingbase/primary stop -m fast

# 步骤4：提升备库为主库
sys_ctl -D /data/kingbase/standby promote

# 步骤5：旧主库配置为新备库
# 修改旧主库的kingbase.conf
# primary_conninfo = 'host=new_primary_ip port=54321'
# touch recovery.signal

# 步骤6：启动旧主库（现为备库）
sys_ctl -D /data/kingbase/primary start

# 步骤7：验证复制恢复
# 在新主库执行
SELECT application_name, state, sync_state
FROM sys_stat_replication;
```

### 3.2 模拟主节点宕机（故障转移）

```bash
# 方式1：停止Kingbase进程
sys_ctl -D /data/kingbase/primary stop -m immediate

# 方式2：杀进程模拟崩溃
kill -9 $(head -1 /data/kingbase/primary/kingbase.pid)

# 方式3：关闭服务器
shutdown -h now
```

### 3.3 repmgr 自动故障转移演练

```bash
# repmgr.conf关键配置
# failover=automatic
# promote_command='/opt/kingbase/bin/repmgr standby promote'
# follow_command='/opt/kingbase/bin/repmgr standby follow'

# 模拟主节点故障后，repmgrd自动执行故障转移
# 1) repmgrd检测到主库不可达
# 2) witness节点参与仲裁投票
# 3) 选举新主库（优先级最高或LSN最新的备库）
# 4) 新主库执行promote
# 5) 其他备库follow新主库

# 验证故障转移结果
repmgr cluster show
```

## 四、机房级故障演练

```bash
# 模拟异地容灾切换
# 前提：异地有异步备库

# 步骤1：在灾备节点执行强制提升
sys_ctl -D /data/kingbase/dr_standby promote

# 步骤2：验证灾备节点已成为主库
SELECT sys_is_in_recovery();  -- 应返回false
SELECT application_name, state
FROM sys_stat_replication;  -- 应显示新的复制连接

# 步骤3：评估数据丢失范围
SELECT sys_current_wal_lsn();  -- 灾备节点最后的LSN
-- 与原主库最后的LSN对比，差值即为数据丢失量

# 步骤4：应用切换到灾备节点
# 更新VIP/DNS/连接字符串指向灾备节点IP
```

## 五、应用连接切换

### 5.1 VIP 自动切换

```bash
# 使用repmgr的VIP管理
# repmgr.conf配置
# failover_script='/usr/local/bin/failover_vip.sh %n %p'

# failover_vip.sh示例
#!/bin/bash
NEW_PRIMARY_NODE=$1
OLD_PRIMARY_NODE=$2
VIP="10.0.0.100"

# 在新主库上绑定VIP
ssh kingbase@node${NEW_PRIMARY_NODE} "ip addr add ${VIP}/24 dev eth0"

# 在旧主库上移除VIP
ssh kingbase@node${OLD_PRIMARY_NODE} "ip addr del ${VIP}/24 dev eth0"
```

### 5.2 连接字符串配置

```
# 应用连接字符串（使用VIP）
jdbc:kingbase://10.0.0.100:54321/prod?connectTimeout=10&loginTimeout=10

# 连接重试参数
# connectTimeout=10: 连接超时10秒
# loginTimeout=10: 登录超时10秒
# 建议配置连接池的重试机制
```

## 六、业务验证清单

| 验证项 | 验证方法 | 预期结果 |
|--------|---------|---------|
| 连接可用 | 应用连接测试 | 成功连接 |
| 数据完整性 | 核心表行数比对 | 行数一致 |
| 读写功能 | 插入测试记录 | 写入成功 |
| 复制状态 | 检查备库同步 | streaming状态 |
| WAL状态 | 检查WAL应用 | 无积压 |
| 作业状态 | 检查定时任务 | 正常运行 |
| 监控告警 | 检查监控恢复 | 无异常告警 |

```sql
-- 验证新主库状态
SELECT sys_is_in_recovery();  -- false
SELECT now() - sys_postmaster_start_time() AS uptime;

-- 验证复制恢复
SELECT application_name, state, sync_state,
       sys_wal_lsn_diff(sent_lsn, replay_lsn) AS lag_bytes
FROM sys_stat_replication;

-- 验证数据完整性
SELECT 'orders' AS tbl, count(*) FROM orders
UNION ALL
SELECT 'users', count(*) FROM users;
```

## 七、回退方案

### 7.1 计划内切换回退

```bash
# 反向切换回原主库
# 确保原主库已重新加入流复制且追平
sys_ctl -D /data/kingbase/new_primary stop -m fast
sys_ctl -D /data/kingbase/old_primary promote
# 重新配置new_primary为备库
```

### 7.2 强制故障转移后回退

```bash
# 原主库恢复后需重新建立流复制
# 步骤1：在原主库执行
sys_ctl -D /data/kingbase/old_primary stop -m fast

# 步骤2：使用sys_rewind同步数据差异
sys_rewind -D /data/kingbase/old_primary \
  --source-server='host=new_primary_ip port=54321 user=replica'

# 步骤3：配置recovery并启动
cat > /data/kingbase/old_primary/recovery.signal
echo "primary_conninfo='host=new_primary_ip port=54321'" >> \
  /data/kingbase/old_primary/kingbase.auto.conf

sys_ctl -D /data/kingbase/old_primary start

# 步骤4：验证同步恢复后可执行反向切换
```

## 八、演练报告模板

```
演练名称：Kingbase容灾切换演练
演练日期：YYYY-MM-DD
演练场景：主节点宕机自动故障转移

执行结果：
- 故障注入时间：HH:MM:SS
- 自动检测时间：HH:MM:SS（检测耗时XX秒）
- 故障转移完成时间：HH:MM:SS（转移耗时XX秒）
- 应用恢复时间：HH:MM:SS（重连耗时XX秒）
- 总RTO：XX秒
- RPO：0秒（同步）/ XX秒（异步）

验证结果：
- [✓] 连接可用
- [✓] 数据完整
- [✓] 读写正常
- [✓] 复制恢复
- [✓] 监控恢复

问题记录：
（记录演练中发现的问题与改进项）
```
