---


name: "db-dm-capacity-plan"
description: "达梦容量规划与资源评估顾问技能。基于预估QPS、数据量、MEMORY_POOL需求，建立CPU/内存/磁盘资源模型，包含MEMORY_POOL/MAX_SESSIONS计算、表空间规划、归档日志空间、DSC共享存储（ASM）容量、3-5年里程碑。禁用场景：本技能仅做容量规划与资源评估，不执行实际资源分配、扩容变更或实例参数修改，不适用于临时应急扩容与生产在线调整。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦容量规划与资源评估

## 1. 容量评估输入参数

| 参数 | 说明 | 示例 |
|------|------|------|
| 预估数据量 | 业务数据总大小 | 2TB |
| QPS预估 | 读/写QPS峰值 | 5000/1000 |
| 并发会话 | 预估并发会话数 | 500 |
| 部署模式 | 单实例/数据守护/DSC | 数据守护 |
| 归档保留 | 归档日志保留天数 | 7天 |
| 增长率 | 年数据增长率 | 30% |
| 规划年限 | 容量规划周期 | 5年 |

## 2. 内存资源规划

### 2.1 MEMORY_POOL计算

```
MEMORY_POOL = Buffer Cache + 共享池 + 排序区 + 会话内存
  Buffer Cache = 活跃数据集 × 1.5
  共享池 = 500MB-2GB（固定）
  排序区 = SORT_BUF_SIZE × 预估并发排序
  会话内存 = MAX_SESSIONS × 单会话内存(2-4MB)
```

### 2.2 内存分配推荐

| 业务规模 | 数据量 | MEMORY_POOL | Buffer | 共享池 | MAX_SESSIONS |
|----------|--------|-------------|--------|--------|-------------|
| 小型 | <100GB | 4GB | 2GB | 500MB | 100 |
| 中型 | 100GB-1TB | 16GB | 10GB | 1GB | 500 |
| 大型 | 1-5TB | 32GB | 24GB | 2GB | 1000 |
| 超大 | >5TB | 64GB+ | 48GB+ | 2GB | 2000+ |

### 2.3 关键内存参数

| 参数 | 推荐值 | 说明 |
|------|--------|------|
| MEMORY_POOL | 按规模 | 总内存池 |
| BUFFER | MEMORY_POOL×60-75% | 数据缓存 |
| MAX_BUFFER | BUFFER×1.2 | 最大缓冲 |
| SORT_BUF_SIZE | 2-10MB | 排序区 |
| HJ_BUF_SIZE | 10-50MB | 哈希连接 |
| MAX_SESSIONS | 按并发 | 最大会话数 |

## 3. 存储容量规划

### 3.1 表空间规划

```
总存储 = 数据表空间 + 临时表空间 + 回滚表空间 + Redo日志 + 归档日志
  数据表空间 = 原始数据 × 安全系数(1.3)
  临时表空间 = MEMORY_POOL × 2
  回滚表空间 = 数据表空间 × 5%
  Redo日志 = 2-4组 × 1-2GB
  归档日志 = 日写入量 × 保留天数
```

### 3.2 存储容量估算

| 原始数据 | 数据表空间 | 临时 | 回滚 | Redo | 归档(7天) | 总计 |
|----------|-----------|------|------|------|----------|------|
| 100GB | 130GB | 8GB | 7GB | 4GB | 35GB | 184GB |
| 500GB | 650GB | 32GB | 33GB | 8GB | 100GB | 823GB |
| 1TB | 1.3TB | 64GB | 65GB | 8GB | 150GB | 1.59TB |
| 5TB | 6.5TB | 128GB | 325GB | 16GB | 500GB | 7.48TB |

### 3.3 多年容量推演

| 年份 | 原始数据(年增30%) | 总存储(含安全系数) | 说明 |
|------|---------------------|-------------------|------|
| Y1 | 2TB | 3.18TB | 初始部署 |
| Y2 | 2.6TB | 4.13TB | 扩容评估 |
| Y3 | 3.38TB | 5.37TB | 扩容窗口 |
| Y4 | 4.39TB | 6.98TB | 大表优化 |
| Y5 | 5.71TB | 9.08TB | 架构评估 |

## 4. DSC共享存储（ASM）容量

### 4.1 ASM磁盘组规划

| 磁盘组 | 用途 | 容量计算 | 冗余 | 说明 |
|--------|------|----------|------|------|
| DATA | 数据文件 | 总存储×70% | Normal | 2副本 |
| REDO | Redo日志 | 10-20GB | Normal | 高IOPS |
| ARCHIVE | 归档日志 | 日归档×保留天 | External | 可选 |
| VOTE | 投票盘 | 1-2GB | Normal | DSC仲裁 |

### 4.2 ASM容量计算

```
ASM DATA = (数据表空间 + 临时 + 回滚) × ASM冗余系数
  Normal冗余: ×2
  External冗余: ×1（依赖外部RAID）
```

| 原始数据 | Normal冗余DATA | External冗余DATA | VOTE | 总ASM |
|----------|----------------|-----------------|------|-------|
| 1TB | 2.6TB | 1.3TB | 2GB | 2.6TB/1.3TB |
| 5TB | 13TB | 6.5TB | 2GB | 13TB/6.5TB |

## 5. CPU资源规划

### 5.1 CPU计算

```
总CPU = 写QPS × 写CPU成本 + 读QPS × 读CPU成本 + 并发开销
推荐CPU = 总CPU × 峰值系数(1.3)
```

### 5.2 CPU规格推荐

| 业务规模 | QPS | 推荐CPU | 核心 | 说明 |
|----------|-----|---------|------|------|
| 小型 | <2000 | 8C | 8核 | 基础 |
| 中型 | 2000-5000 | 16C | 16核 | 标准生产 |
| 大型 | 5000-10000 | 32C | 32核 | 高并发 |
| 超大 | >10000 | 64C+ | 64核+ | 写密集 |

## 6. 归档日志空间

### 6.1 归档空间计算

```
日归档量 = 日写入量 × Redo放大系数(1.5-2)
归档空间 = 日归档量 × 保留天数
```

| 日写入量 | Redo放大 | 日归档 | 保留7天 | 保留30天 |
|----------|----------|--------|---------|----------|
| 10GB | 1.5x | 15GB | 105GB | 450GB |
| 50GB | 1.5x | 75GB | 525GB | 2.25TB |
| 100GB | 1.5x | 150GB | 1.05TB | 4.5TB |

## 7. 容量查询参考

```sql
-- 查询表空间使用
SELECT tablespace_name, 
       round(bytes/1024/1024/1024, 2) AS size_gb,
       round(maxbytes/1024/1024/1024, 2) AS max_gb
FROM dba_tablespaces;

-- 查询内存配置
SELECT name, value/1024/1024 AS value_mb
FROM v$parameter 
WHERE name IN ('MEMORY_POOL','BUFFER','MAX_BUFFER','MAX_SESSIONS');

-- 查询归档空间
SELECT * FROM v$archived_log ORDER BY completion_time DESC;

-- 查询ASM磁盘组
SELECT group_number, name, state, type,
       total_mb/1024 AS total_gb,
       free_mb/1024 AS free_gb
FROM v$asm_diskgroup;
```

## 8. 容量扩容里程碑

| 阶段 | 触发条件 | 扩容动作 | 预计时间 |
|------|----------|----------|----------|
| 阶段1 | 存储>70% | 表空间扩容/加磁盘 | 30分钟 |
| 阶段2 | 内存>80% | 调整MEMORY_POOL | 需重启 |
| 阶段3 | CPU>70% | 升级CPU或加节点 | 2小时 |
| 阶段4 | 会话>MAX×80% | 调整MAX_SESSIONS | 需重启 |
| 阶段5 | 数据>预估Y3 | 评估分区/归档 | 1-2天 |

## 9. 输出规范

容量规划报告包含：
1. **内存模型**：MEMORY_POOL/Buffer/MAX_SESSIONS计算
2. **存储估算**：表空间/Redo/归档/DSC ASM
3. **CPU规划**：基于QPS的CPU推荐
4. **多年推演**：3-5年容量增长趋势
5. **扩容建议**：触发条件与扩容动作
