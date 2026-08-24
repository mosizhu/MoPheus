---
name: "db-mysql-slave-rebuild-plan"
description: "用于生成 MySQL 从库重建方案，覆盖从库数据损坏或复制无法修复场景，产出通过 CLONE INSTANCE 或 xtrabackup 物理恢复、重建复制（CHANGE REPLICATION SOURCE + START REPLICA）及 MGR 重加入（START GROUP_REPLICATION）的步骤序列。适用场景：当从库数据损坏/复制无法修复、需生成克隆或备份恢复并重建复制、MGR 重加入步骤时触发。禁用场景：本技能为方案/命令生成，严禁实际执行克隆/恢复、不重建实例、不删除数据、不修改主库，仅产出重建方案与命令步骤，不调用其他 Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "replica_host"
    type: "string"
    required: true
    default: ""
    desc: "待重建从库地址（host:port）"
  - name: "source_host"
    type: "string"
    required: true
    default: ""
    desc: "数据来源地址（host:port，主库或健康从库/备份源）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 从库重建方案生成

> 本技能为 db-ops 类方案/预案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出从库重建的方案与命令步骤，不直接执行。

## 核心能力
- 生成从库重建方案：当从库数据损坏/复制不可修复时，产出 CLONE INSTANCE 或 xtrabackup 物理恢复步骤、重建复制（CHANGE REPLICATION SOURCE + START REPLICA）及 MGR 重加入步骤，附选型建议与回滚提示。

## 适用场景
- 从库数据损坏或复制无法修复，需要重建。
- 生成基于 CLONE INSTANCE 或 xtrabackup 的恢复方案。
- 重建复制或从库重加入 MGR 集群的步骤规划。

## 禁用场景 / 安全边界
- 不实际执行克隆（CLONE INSTANCE）/ 物理恢复、不重建实例。
- 不删除数据、不修改主库、不覆盖生产数据。
- 不调用其他 Skill，仅按需手动触发，仅产出重建方案与命令。

## 执行逻辑（方案生成步骤）
1. 读取 replica_host / source_host，确认重建方式（CLONE 优先于 8.0 同版本；跨版本/大库用 xtrabackup）。
2. 生成前置检查清单（网络连通、克隆账号权限、磁盘空间、GTID/版本兼容）。
3. 生成所选方式的恢复步骤（CLONE 或 xtrabackup 恢复）。
4. 生成重建复制步骤（CHANGE REPLICATION SOURCE + START REPLICA）或 MGR 重加入（START GROUP_REPLICATION）。
5. 生成验证与回滚提示。
6. 输出结构化重建方案。

## 方案模板输出（命令仅生成，不执行）

### 方式一：CLONE INSTANCE（MySQL 8.0+，同版本推荐）
```sql
-- 从库：创建克隆专用账号并授权
CREATE USER 'clone_user'@'%' IDENTIFIED BY '<pwd>';
GRANT BACKUP_ADMIN ON *.* TO 'clone_user'@'%';   -- 源端
GRANT CLONE_ADMIN ON *.* TO 'clone_user'@'%';    -- 目标（从库）端

-- 从库：执行克隆（会清空本地数据，仅生成步骤）
SET GLOBAL clone_valid_donor_list = '<source_host>:<source_port>';
CLONE INSTANCE FROM 'clone_user'@'<source_host>':<source_port>
  IDENTIFIED BY '<pwd>';

-- 克隆完成后重建复制（GTID 自动对齐）
CHANGE REPLICATION SOURCE TO SOURCE_HOST='<source>', SOURCE_AUTO_POSITION=1;
START REPLICA;
```

### 方式二：xtrabackup 物理恢复（大库/跨版本/需最少停机）
```bash
# 源端：备份（仅生成命令）
xtrabackup --backup --target-dir=/backup/full --user=<u> --password=<pwd>

# 目标（从库）：准备并恢复
xtrabackup --prepare --target-dir=/backup/full
systemctl stop mysqld
xtrabackup --copy-back --target-dir=/backup/full
chown -R mysql:mysql /var/lib/mysql
systemctl start mysqld

# 从备份信息获取 GTID 位点，重建复制
CHANGE REPLICATION SOURCE TO SOURCE_HOST='<source>', SOURCE_AUTO_POSITION=1;
START REPLICA;
```

### MGR 重加入（若从库为 MGR 成员）
```sql
-- 重建数据后重新加入组
START GROUP_REPLICATION;
-- 验证
SELECT member_host, member_state, member_role
FROM performance_schema.replication_group_members;
```

## 异常处理
- replica_host/source_host 缺失：提示补全，不生成方案。
- 版本不兼容 CLONE（如 5.7 或跨大版本）：自动建议 xtrabackup 方式并标注风险。
- 主库作为 source 时被并发写入：提示在低峰窗口或只读副本作为 donor，避免影响主库。

## 输出格式
结构化重建方案文档，包含：方式选型、前置检查、恢复步骤、重建复制/MGR 重加入、验证与回滚提示。
