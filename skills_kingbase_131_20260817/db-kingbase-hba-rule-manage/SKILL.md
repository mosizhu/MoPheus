---
name: db-kingbase-hba-rule-manage
description: "管理 Kingbase 客户端访问控制文件 sys_hba.conf 的访问规则（增删改/重载），实现基于主机/用户/库的接入鉴权。适用场景：等保"访问控制"网络层收敛、限定运维 IP、强制加密认证、阻断非法来源。禁用场景：不修改 sys_kingbase.conf 主配置、不调整三权分立、不处理防火墙/操作系统层隔离。"
version: v1.0.0
tags:
  - "db-modify"
  - "db-security"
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
  - name: rule_line
    type: string
    description: "要追加的 hba 规则行（type db user addr method）"
    required: false
  - name: action
    type: string
    description: "add / remove / list / reload"
    required: false
support_db: kingbase
safe_level: modify
author: "出厂预置"
update_time: 2026-08-17
---

# 核心能力
对 KingbaseES 的客户端访问控制文件 `sys_hba.conf` 进行轻量、可回滚的规则管理，按"连接类型 / 数据库 / 用户 / 来源地址 / 认证方法"五元组控制谁能从哪接入，落实等保"访问控制"的网络接入收敛与强制加密认证。

# 操作步骤
## 1. 定位与查看（先查后改）
```sql
-- 文件位置
SHOW hba_file;
-- 当前生效规则（无需直接读文件）
SELECT line_number, type, database, user_name, address, netmask, auth_method
FROM sys_hba_file_rules ORDER BY line_number;
```

## 2. 新增规则
编辑 `sys_hba.conf`（位于 `SHOW hba_file` 路径），在末尾追加，例如：
```
# 仅允许 10.0.0.0/24 段的应用账号用 scram-sha-256 接入 appdb
host    appdb    app_role    10.0.0.0/24    scram-sha-256
# 拒绝未知来源
host    all      all         0.0.0.0/0      reject
```
> 规则自上而下匹配，拒绝规则须放在允许规则之后；认证方法推荐 `scram-sha-256`（国密版支持 `sm3`）。

## 3. 使规则生效
```sql
SELECT sys_reload_conf();
```

## 4. 删除/回退
- 直接编辑文件移除对应行，再次 `SELECT sys_reload_conf();` 即可，无需重启。
- 出错时恢复备份文件并 reload。

# 三权分立与权限要点
- 修改 `sys_hba.conf` 属文件系统操作，需实例运行 OS 账号权限；三权分立下接入策略由安全管理员（SYSSSO）协同制定，SYSSSO 不能直接改文件但负责安全策略一致性。
- reload 通过 `sys_reload_conf()` 平滑生效，不中断连接。

# 与 Oracle / PostgreSQL 差异
- **vs PostgreSQL**：文件名为 `sys_hba.conf`（PG 为 `pg_hba.conf`），视图 `sys_hba_file_rules`（PG 为 `pg_hba_file_rules`），其余五元组语法完全一致；Kingbase 国密版额外支持 `sm3` 等认证方法。
- **vs Oracle**：Oracle 无 hba 概念，接入控制在 `sqlnet.ora`（`TCP.VALIDNODE_CHECKING`/`TCP.EXCLUDED_NODES`）与监听器实现；Kingbase 的 hba 模型更直观、可热重载。

# 安全边界与回滚
- 本技能只管 `sys_hba.conf` 接入规则，**不**改 `sys_kingbase.conf` 主配置、不调三权分立、不碰 OS 防火墙。
- 回滚方式：编辑前对 `sys_hba.conf` 整文件做副本（`cp sys_hba.conf sys_hba.conf.bak_$(date +%Y%m%d)`）；出错即恢复副本并执行 `sys_reload_conf()`。
- `reject`/`trust` 等高影响规则上线前须确认不会锁死运维通道（保留一条本地/跳板机放行规则）。
