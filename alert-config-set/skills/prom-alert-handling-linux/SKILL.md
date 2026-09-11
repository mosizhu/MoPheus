# prom-alert-handling-linux

Linux 主机 Prometheus 告警处理规则。定义主机类告警触发后的采集项、阈值判定、真实性校验方法与诊断要点，供告警调度智能体在降噪、真实性校验、诊断阶段引用。

---
name: prom-alert-handling-linux
description: Linux 主机 Prometheus 告警处理规则。定义主机类告警触发后的采集项、阈值判定、真实性校验方法与诊断要点，供告警调度智能体在降噪、真实性校验、诊断阶段引用。
---

# Linux 主机告警处理规则

## 适用范围

本技能定义 Linux 主机（category=infra，component=host/disk/memory/cpu/network/process）的 Prometheus 告警处理规则。供告警调度智能体在**多层级降噪**、**告警真实性校验**、**诊断**阶段引用。

## 降噪规则（L1/L2）

### 测试/演练告警过滤
- 识别指纹: alertname 含 `Test`、instance/标签含 `drill-*` / `test-*`、fingerprint 含 `drill-*` / `test-*` 前缀、或告警标签标记为测试/演练（如 `source=prometheus-test`）
- 处理: 标记为测试告警，仅记录，不创建真实工单
- 风险等级: L1（只读规则）

## 规则结构说明（可拓展）

每条规则遵循统一 schema，便于新增告警类型：

```
alertname: 告警名称
采集项:    用于校验/诊断的指标或命令
阈值判定:  判定为真实告警的量化条件
校验方法:  真实性校验的具体动作
诊断要点:  根因分析关注点
风险等级:  L1只读 / L2安全修复 / L3高危
```

## 告警规则表

### 1. HostDown（主机不可达）
- 采集项: Prometheus `up{job="node_exporter"}`；ssh `ping` / `uname -a`
- 阈值判定: `up == 0` 持续 ≥ 2 分钟
- 校验方法: 二次查询 `up` 确认；尝试 ssh 连通性；检查网络设备告警是否同源
- 诊断要点: 区分主机宕机 vs 网络分区 vs exporter 进程退出；检查同网段其他主机是否同时不可达（判断机房/网络故障）
- 风险等级: L1（诊断）/ L3（若需重启主机）

### 2. CPUUsageHigh（CPU 使用率高）
- 采集项: `100 - avg(rate(node_cpu_seconds_total{mode="idle"}[5m]))*100`
- 阈值判定: 持续 ≥ 90% 超过 10 分钟
- 校验方法: 查询 5m/15m 均值对比；若 5m/15m 均值远低于阈值（如 < 60%）判为误报；`top -bn1` 确认；检查是否瞬时尖峰
- 诊断要点: 定位高 CPU 进程（top）；区分用户态/内核态/IO wait；检查是否与业务高峰相关
- 风险等级: L1

### 3. MemoryUsageHigh（内存使用率高）
- 采集项: `(1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)*100`
- 阈值判定: 持续 ≥ 90% 超过 10 分钟
- 校验方法: `free -m` 确认；检查 cache/buffer 占比（cache 高不一定是问题）
- 诊断要点: 区分真实内存不足 vs cache 占用；定位高内存进程；检查是否触发 OOM
- 风险等级: L1

### 4. DiskUsageHigh（磁盘使用率高）
- 采集项: `(1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"})*100`
- 阈值判定: 持续 ≥ 85% 超过 15 分钟
- 校验方法: `df -h` 确认；检查各挂载点；区分数据盘/系统盘
- 诊断要点: 定位大文件/日志增长；检查是否有清理空间的操作空间；评估扩容需求
- 风险等级: L1（诊断）/ L2（清理日志）

### 5. DiskInodeHigh（inode 耗尽）
- 采集项: `node_filesystem_files_free / node_filesystem_files`
- 阈值判定: inode 使用率 ≥ 90%
- 校验方法: `df -i` 确认
- 诊断要点: 小文件过多（如 /tmp、容器 overlay）；定位 inode 占用目录
- 风险等级: L1

### 6. LoadHigh（系统负载高）
- 采集项: `node_load1` / `node_load5` / `node_load15`
- 阈值判定: load1 持续 ≥ CPU 核数 2 倍超过 10 分钟
- 校验方法: `uptime` 确认；对比 load1/5/15 趋势
- 诊断要点: 区分 CPU 密集 vs IO 等待 vs 进程阻塞；结合 CPU/磁盘/网络综合判断
- 风险等级: L1

### 7. NetworkDown（网络中断）
- 采集项: `node_network_up` / `node_network_receive_bytes_total` 速率
- 阈值判定: 网卡 `up == 0` 或流量骤降
- 校验方法: `ip link` / `ethtool` 确认；检查对端连通性
- 诊断要点: 区分物理链路 vs 配置错误 vs 对端故障
- 风险等级: L1

### 8. ProcessDown（关键进程退出）
- 采集项: `process_up{job=~"..."}` 或 systemd 单元状态
- 阈值判定: 关键进程 `up == 0`
- 校验方法: `systemctl status` / `ps aux` 确认
- 诊断要点: 检查进程崩溃原因（日志）；区分主动停止 vs 异常退出
- 风险等级: L1（诊断）/ L2（重启服务）

### 9. OOMKill（内存溢出被杀）
- 采集项: `node_vmstat_oom_kill` 增量
- 阈值判定: oom_kill 计数增加
- 校验方法: `dmesg | grep -i oom` 确认
- 诊断要点: 定位被杀进程；分析内存泄漏；评估是否需要调整内存限制
- 风险等级: L1

## 升级与闭环规则

### P0 长时间未恢复升级
- 适用范围: P0 告警（如 MemoryCritical、TargetInstanceDown）持续 firing 超 24h 仍未恢复
- 处理: 升级需人工确认；涉及重启服务/资源配置变更等 L2/L3 操作不得自动执行，须人工审批
- 风险等级: L2/L3（需人工审批）

## 差异化适配要点

- **瞬时尖峰 vs 持续异常**：主机指标波动大，必须用持续时长（≥ 阈值时长）判定，避免误报
- **多指标联动**：CPU/内存/磁盘/负载常联动，聚合判断根因而非孤立看单指标
- **同源告警合并**：同一主机多个指标同时告警时，合并为一个工单，避免告警风暴

## 可拓展说明

新增主机告警类型时，按上述 schema 追加规则即可。新增监控对象类型（如新数据库）时，参照 `prom-alert-handling-dm` / `prom-alert-handling-ob` 创建对应处理技能，并在告警调度智能体中注册 category/component → 处理技能的映射。