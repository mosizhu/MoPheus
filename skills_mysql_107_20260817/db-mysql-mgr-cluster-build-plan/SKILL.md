---
name: "db-mysql-mgr-cluster-build-plan"
description: "用于生成 MySQL Group Replication（MGR）集群部署方案与命令，支持单主模式与多主模式，产出成员配置、group_replication 系列参数、选举权重及引导（bootstrap）步骤。适用场景：当用户需要规划部署 MGR 集群、确定单主/多主模式、生成成员配置与 group_replication 参数、设计主节点选举权重时触发。禁用场景：本技能为方案/命令生成，严禁实际初始化引导 MGR、不修改实例配置、不启停集群服务、不安装插件，仅产出部署方案与命令步骤，不调用其他 Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "node_list"
    type: "string"
    required: true
    default: ""
    desc: "MGR 节点列表，逗号分隔，格式 host:port（如 192.168.1.10:3306,192.168.1.11:3306,192.168.1.12:3306）"
  - name: "group_name"
    type: "string"
    required: false
    default: ""
    desc: "复制组 UUID（不填则给出生成建议格式）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL Group Replication 部署方案生成

> 本技能为 db-ops 类方案/预案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出 MGR 部署的命令与步骤，不直接执行。

## 核心能力
- 生成 MGR 集群部署方案：单主/多主模式选择、成员配置、group_replication 参数、选举权重设计、引导（bootstrap）步骤及前置检查清单。

## 适用场景
- 规划部署 MySQL Group Replication 集群。
- 确定单主或多主模式并生成成员配置。
- 设计主节点选举权重（group_replication_member_weight）与参数基线。

## 禁用场景 / 安全边界
- 不实际初始化引导 MGR（不执行 group_replication_bootstrap_group=ON）。
- 不修改实例配置（不执行 SET / SET PERSIST / my.cnf 写入）、不安装插件。
- 不启停集群服务，不调用其他 Skill，仅产出方案与命令。

## 执行逻辑（方案生成步骤）
1. 读取 node_list / group_name，确定节点数与模式（默认单主）。
2. 生成前置检查清单（所有节点 server_id 唯一、binlog 开启、GTID 开启、表引擎 InnoDB、主键约束、网络互通）。
3. 生成各节点 group_replication 统一参数（group_replication_group_name、group_replication_local_address、group_replication_group_seeds、单主/多主开关）。
4. 生成选举权重配置（单主模式可选 member_weight）。
5. 生成引导步骤：首个节点 bootstrap，其余节点 start group_replication 加入。
6. 输出结构化部署方案与命令序列。

## 方案模板输出（命令仅生成，不执行）

### 前置检查（所有节点）
```sql
SHOW VARIABLES LIKE 'server_id';
SHOW VARIABLES LIKE 'log_bin';
SHOW VARIABLES LIKE 'gtid_mode';          -- 需 ON
SHOW VARIABLES LIKE 'transaction_write_set_extraction';  -- 需 XXHASH64（8.0 默认）
```

### 统一参数（所有节点，my.cnf / SET PERSIST 形式给出）
```ini
# 基础复制参数
server_id = <唯一值>
log_bin = ON
gtid_mode = ON
enforce_gtid_consistency = ON
binlog_format = ROW
# MGR 参数
plugin_load_add = 'group_replication.so'
group_replication_group_name = '<group_name UUID>'
group_replication_local_address = '<本节点 host:port>'
group_replication_group_seeds = '<seed1:port>,<seed2:port>,<seed3:port>'
group_replication_start_on_boot = OFF
group_replication_bootstrap_group = OFF
group_replication_single_primary_mode = ON    # 单主；多主改为 OFF
group_replication_enforce_update_everywhere_checks = OFF  # 多主改为 ON
```

### 引导与加入
```sql
-- 节点1（首个节点）：引导组
SET GLOBAL group_replication_bootstrap_group = ON;
START GROUP_REPLICATION;
SET GLOBAL group_replication_bootstrap_group = OFF;

-- 节点2/3（其余节点）：直接加入
START GROUP_REPLICATION;

-- 选举权重（单主模式，可选，影响主节点选举）
-- SET GLOBAL group_replication_member_weight = 80;  -- 越高越优先选为主
```

### 验证
```sql
SELECT member_host, member_port, member_state, member_role
FROM performance_schema.replication_group_members;
```

## 异常处理
- node_list 为空或节点数 < 2：提示至少需 2 节点（建议奇数 3 节点以满足多数派），不生成方案。
- group_name 缺失：给出 UUID 格式建议（如 550fa9ee-xxxx-xxxx-xxxx-xxxxxxxxxxxx），不自动生成随机值。

## 输出格式
结构化部署方案文档，包含：模式（单主/多主）、前置检查清单、统一参数清单、引导与加入命令、权重设计、验证命令。
