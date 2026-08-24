---
name: "db-mysql-innodb-cluster-build-plan"
description: "用于生成 MySQL InnoDB Cluster 部署方案，基于 MGR + MySQL Router 架构，产出成员节点配置、AdminAPI（dba.createCluster）步骤、MySQL Router 引导与路由配置方案。适用场景：当用户需要规划基于 MGR+MySQL Router 的 InnoDB Cluster 部署、生成成员与路由配置步骤时触发。禁用场景：本技能为方案/命令生成，严禁实际初始化集群、不安装 Router、不修改实例、不启停服务，仅产出部署方案与命令步骤，不调用其他 Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "node_list"
    type: "string"
    required: true
    default: ""
    desc: "InnoDB Cluster 节点列表，逗号分隔 host:port（建议 3 节点奇数）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL InnoDB Cluster 部署方案生成

> 本技能为 db-ops 类方案/预案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出 InnoDB Cluster（MGR+MySQL Router）部署的方案与命令步骤，不直接执行。

## 核心能力
- 生成 InnoDB Cluster 部署方案：MGR 成员节点配置、MySQL Shell AdminAPI（dba.createCluster / addInstance）步骤、MySQL Router 引导与读写/只读路由配置方案。

## 适用场景
- 规划基于 MGR + MySQL Router 的 InnoDB Cluster 部署。
- 生成成员节点配置与 AdminAPI 操作命令。
- 设计 MySQL Router 引导与路由端口配置。

## 禁用场景 / 安全边界
- 不实际初始化集群、不安装 Router、不修改实例。
- 不启停服务、不执行 dba 命令于生产。
- 不调用其他 Skill，仅按需手动触发，仅产出方案与命令。

## 执行逻辑（方案生成步骤）
1. 读取 node_list，确认节点数（建议 3 节点奇数以满足多数派）。
2. 生成前置检查清单（各节点 server_id 唯一、binlog/GTID 开启、MySQL Shell 可用、账户权限）。
3. 生成 MGR 参数与 AdminAPI 步骤（创建集群、添加实例）。
4. 生成 MySQL Router 引导命令与路由端口（读写 6446 / 只读 6447 默认）。
5. 输出结构化部署方案与验证命令。

## 方案模板输出（命令仅生成，不执行）

### 前置检查（各节点）
```sql
SHOW VARIABLES LIKE 'server_id';      -- 唯一
SHOW VARIABLES LIKE 'gtid_mode';      -- ON
SHOW VARIABLES LIKE 'log_bin';        -- ON
```

### AdminAPI 创建集群（MySQL Shell，连接首个节点）
```js
// 连接首个节点
\connect root@<node1>:3306

// 创建集群（自动基于 MGR）
var cluster = dba.createCluster('myCluster');

// 添加其余节点
cluster.addInstance('root@<node2>:3306');
cluster.addInstance('root@<node3>:3306');

// 查看集群状态
cluster.status();
```

### MySQL Router 引导（在与应用同机或独立机执行）
```bash
mysqlrouter --bootstrap root@<node1>:3306 --user=mysqlrouter
# 生成配置后启动
systemctl start mysqlrouter    # 或 mysqlrouter &
# 默认路由端口：RW 6446 / RO 6447
```

### 验证
```js
cluster.status();   // 所有成员 ONLINE，单 PRIMARY
```
```sql
-- 应用通过 Router 读写端口连接
-- mysql -h <router_host> -P 6446 -u app -p
```

## 异常处理
- node_list 节点数 < 3 或偶数：提示建议 3/5 奇数节点以满足多数派与高可用。
- 节点不可达/权限不足：提示前置检查清单，不生成跳过检查的命令。

## 输出格式
结构化部署方案文档，包含：前置检查、MGR 成员配置、AdminAPI 步骤、Router 引导与路由端口、验证命令。
