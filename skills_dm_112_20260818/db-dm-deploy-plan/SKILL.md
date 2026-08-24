---


name: "db-dm-deploy-plan"
description: "达梦标准部署方案与检查清单技能。覆盖RPM/Docker安装、目录规划、dm.ini配置基线、实例初始化（dminit）、MAL配置、数据守护搭建、部署后检查清单。禁用场景：本技能仅提供部署方案与检查清单，不执行实际安装、初始化或上线操作，不适用于生产环境直接自动化部署。"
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
# 达梦标准部署方案

## 1. 部署方式选型

| 部署方式 | 适用场景 | 优势 | 限制 |
|----------|----------|------|------|
| RPM安装 | 生产推荐 | 标准化 | 需RPM依赖 |
| Docker | 开发测试 | 快速部署 | 不推荐生产 |
| 二进制 | 定制化 | 灵活控制 | 手动配置多 |
| 信创部署 | 国产化 | 鲲鹏/飞腾 | 按OS适配 |

## 2. 目录规划标准

### 2.1 目录结构

| 目录 | 路径 | 用途 | 磁盘要求 |
|------|------|------|----------|
| 安装目录 | /opt/dmdbms | DM_HOME | 系统盘 |
| 实例目录 | /dmdata/{instance} | 数据文件 | 数据盘 |
| 归档目录 | /dmarch/{instance} | 归档日志 | 归档盘 |
| 备份目录 | /dmbak/{instance} | 物理备份 | 备份盘 |
| 运行日志 | /dmdata/{instance}/log | 运行日志 | 系统盘 |
| MAL目录 | /dmdata/{instance}/mal | MAL配置 | 系统盘 |

### 2.2 推荐配置

| 节点规格 | CPU | 内存 | 数据盘 | 归档盘 | 适用规模 |
|----------|-----|------|--------|--------|----------|
| 小型 | 8C | 16GB | 500GB SSD | 200GB | <500GB数据 |
| 中型 | 16C | 32GB | 2TB SSD | 500GB | 500GB-2TB |
| 大型 | 32C | 64GB | 5TB SSD | 1TB | 2-10TB |
| 超大 | 64C | 128GB | 10TB SSD | 2TB | >10TB |

## 3. dm.ini配置基线

### 3.1 核心参数

| 参数 | 推荐值 | 说明 |
|------|--------|------|
| MEMORY_POOL | 物理内存×60% | 内存池 |
| BUFFER | MEMORY_POOL×70% | 数据缓存 |
| MAX_BUFFER | BUFFER×1.2 | 最大缓存 |
| SORT_BUF_SIZE | 10MB | 排序区 |
| HJ_BUF_SIZE | 50MB | 哈希连接 |
| MAX_SESSIONS | 按并发 | 最大会话 |
| PORT_NUM | 5236 | 实例端口 |
| MAL_INI | 1(数据守护) | MAL开关 |
| ARCH_INI | 1 | 归档开关 |
| COMPATIBLE_MODE | 2(Oracle) | 兼容模式 |

### 3.2 性能参数

| 参数 | 推荐值 | 说明 |
|------|--------|------|
| IO_THR_GROUPS | 8 | IO线程组 |
| WORKER_THREADS | CPU核数 | 工作线程 |
| TASK_THREADS | CPU核数×2 | 任务线程 |
| ENABLE_MONITOR | 1 | 监控开关 |
| TEMP_SIZE | 100MB | 临时空间 |
| UNDO_RETENTION | 900 | 回滚保留 |
| CHECK_INTERVAL | 60 | 检查点间隔 |

### 3.3 兼容模式参数

| 参数 | Oracle模式 | MySQL模式 | 说明 |
|------|-----------|-----------|------|
| COMPATIBLE_MODE | 2 | 4 | 兼容模式 |
| LEN_COMPAT | 1 | 0 | 长度兼容 |
| EXACT_OPT | 0 | 0 | 优化器 |
| IDENT_COMPAT | 0 | 0 | 标识符 |

## 4. 实例初始化

### 4.1 dminit配置

```ini
# dminit.ini
[INSTANCE]
db_name = DAMENG
instance_name = DMSERVER
port_num = 5236
path = /dmdata/DAMENG
ctl_path = /dmdata/DAMENG/dm.ctl
log_path = /dmdata/DAMENG/DAMENG01.log
log_path = /dmdata/DAMENG/DAMENG02.log
log_size = 2048
extent_size = 32
page_size = 32
charset = 1    # UTF-8
length_in_char = 1
sysdba_pwd = <secure_password>
```

### 4.2 初始化步骤

| 步骤 | 命令 | 说明 |
|------|------|------|
| 1 | 创建用户/目录 | groupadd/useradd/mkdir |
| 2 | RPM安装 | rpm -ivh DMInstall.bin |
| 3 | 初始化实例 | dminit path=/dmdata ... |
| 4 | 注册服务 | dm_service_installer.sh |
| 5 | 启动实例 | systemctl start DmServicedmsvr |
| 6 | 验证 | disql SYSDBA/password@localhost:5236 |

## 5. MAL配置

### 5.1 dmmal.ini配置

```ini
# dmmal.ini (数据守护MAL配置)
[mal_inst1]
mal_inst_name = DM_PRI
mal_host = 10.0.0.1
mal_port = 5336
mal_inst_host = 10.0.0.1
mal_inst_port = 5236
mal_dw_port = 5436

[mal_inst2]
mal_inst_name = DM_STB
mal_host = 10.0.0.2
mal_port = 5336
mal_inst_host = 10.0.0.2
mal_inst_port = 5236
mal_dw_port = 5436
```

### 5.2 数据守护配置

| 配置文件 | 位置 | 说明 |
|----------|------|------|
| dm.ini | 实例目录 | 主配置 |
| dmmal.ini | 实例目录 | MAL链路配置 |
| dmarch.ini | 实例目录 | 归档配置 |
| dmwatcher.ini | 监视器节点 | 守护进程配置 |
| dmmonitor.ini | 监视器节点 | 监视器配置 |

## 6. 部署后检查清单

### 6.1 基础检查

| 检查项 | 命令 | 预期结果 |
|--------|------|----------|
| 实例状态 | SELECT status$ FROM v$instance; | OPEN |
| 字符集 | SELECT unicode FROM v$parameter; | UTF-8 |
| 兼容模式 | SELECT * FROM v$version; | 兼容模式 |
| 端口监听 | netstat -tlnp \| grep 5236 | 监听正常 |
| 归档状态 | SELECT arch_mode FROM v$database; | ARCHIVELOG |

### 6.2 数据守护检查

```sql
-- 查询守护状态
SELECT * FROM v$dmwatcher;

-- 查询MAL链路
SELECT * FROM v$dmmal_info;

-- 查询主备状态
SELECT name, role$, status$ FROM v$instance;
```

### 6.3 性能基线检查

| 检查项 | 参考命令 | 预期基线 |
|--------|----------|----------|
| 写入延迟 | INSERT测试 | <5ms |
| 读取延迟 | SELECT测试 | <2ms |
| 内存使用 | SELECT * FROM v$bufferpool; | <80% |
| 连接数 | SELECT count(*) FROM v$sessions; | 正常 |
| 归档正常 | SELECT * FROM v$archived_log; | 正常归档 |

## 7. 输出规范

部署方案包含：
1. **部署方式选择**：RPM/Docker/信创推荐
2. **目录规划**：标准化目录与磁盘分配
3. **配置基线**：dm.ini核心参数与兼容模式
4. **初始化方案**：dminit配置与MAL配置
5. **检查清单**：部署后验证项与性能基线
