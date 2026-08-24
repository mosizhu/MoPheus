---
name: "db-kingbase-install-deploy-runbook"
description: "KingbaseES 安装部署运行手册生成技能。依据架构选型（单实例 / 流复制主备 / repmgr 集群 / 读写分离）输出标准化的安装、初始化、参数基线、集群搭建与启停步骤清单，仅输出步骤不执行。适用场景：新环境部署规划、实施人员获取标准 runbook、灰度上线前步骤核对。禁用场景：不实际执行任何安装/初始化/启停命令、不修改系统配置、不创建用户与目录、不触达生产实例"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: instance_host
    type: string
    description: "目标 Kingbase 实例主机"
    required: false
  - name: db_name
    type: string
    description: "目标数据库名"
    required: false
  - name: port
    type: int
    description: "端口，默认 54321"
    required: false
  - name: arch_type
    type: string
    description: "架构类型 单实例/主备/repmgr/读写分离"
    required: false
  - name: data_dir
    type: string
    description: "数据目录路径"
    required: false
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# KingbaseES 安装部署运行手册

## 一、runbook 生成原则

- 本技能**仅输出标准步骤清单**，不实际执行任何命令；
- 真正实施时由运维按清单逐步执行，或在具备权限的变更窗口中操作；
- 命令均为 KingbaseES 真实可用（客户端工具以 `sys_`/`ksql` 前缀，区别于 PostgreSQL 的 `pg_`/`psql`）。

## 二、单实例部署 runbook

```
1. 环境检查：OS 版本、CPU/内存/磁盘、关闭大页、ulimit（nproc/nofile）
2. 创建 kingbase 系统用户与数据/日志/备份目录并授权
3. 解压安装包，执行安装脚本（或使用 rpm/deb 包）
4. 初始化数据库（指定兼容模式）：
   initdb -D $DATA -m oracle -U system -W
   # -m oracle | postgresql 决定兼容模式；仅初始化时生效
5. 配置 kingbase.conf / sys_hba.conf（监听地址、最大连接、wal_level）
6. 启动实例：sys_ctl -D $DATA start
7. 验证：ksql -d test -c "SELECT version();"
```

## 三、流复制主备 runbook

```
主库：
1. 配置 wal_level = replica；max_wal_senders、max_replication_slots 充足
2. 创建复制用户：CREATE ROLE replicator LOGIN REPLICATION PASSWORD '***';
3. sys_hba.conf 放行备库复制连接
备库：
4. 基础备份：sys_basebackup -h $PRIMARY -p $PORT -U replicator -D $STANDBY -Fp -Xs -P
5. 创建 standby.signal 标记文件
6. 启动备库：sys_ctl -D $STANDBY start
校验：主库 SELECT * FROM sys_stat_replication;
```

## 四、repmgr 集群 runbook

```
1. 各节点安装 repmgr 与 KingbaseES
2. 编写 repmgr.conf（node_id/node_name/conninfo/数据目录/日志）
3. 主节点注册：repmgr -f repmgr.conf primary register
4. 备节点克隆并注册：repmgr -f repmgr.conf standby clone -h $PRIMARY
                     repmgr -f repmgr.conf standby register
5. 启动 repmgrd 守护进程，配置故障检测与自动 failover
6. 可选 witness 节点：repmgr -f repmgr.conf witness create
7. 验证：repmgr -f repmgr.conf cluster show
```

## 五、读写分离 runbook

```
1. 搭建 1 主 N 备（流复制或 repmgr）
2. 部署读路由/连接池（如 KFS/HAProxy/应用层读写分离）
3. 写请求走主库 VIP，读请求按权重分发到备库
4. 评估复制延迟容忍度（replica-delay-check）后再分流读流量
```

## 六、参数基线建议

| 参数 | 建议 | 说明 |
|------|------|------|
| shared_buffers | 物理内存 25% | 缓存 |
| max_connections | 按应用连接池规划 | 防耗尽 |
| wal_level | replica | 支持复制 |
| synchronous_commit | 按 RPO 选 | 0/秒级 |
| max_wal_senders | 备库数 + 余量 | 复制通道 |
| hot_standby | on | 备库可读 |

## 七、启停与验证命令

```bash
sys_ctl -D $DATA start|stop|restart      # 启停
sys_controldata -D $DATA                  # 查看控制文件/状态
ksql -d test -c "SELECT version();"       # 连通性
ksql -c "SHOW compatible_mode;"           # 兼容模式
```

## 八、与现有 deploy-plan 的差异

- deploy-plan 侧重"是否/如何部署"的方案建议；
- 本技能在方案确定后，产出可逐条执行的**步骤清单（runbook）**，且不执行。
