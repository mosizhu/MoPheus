---


name: "db-dm-auto-backup-switch"
description: "达梦自动备份策略启停开关技能（可控轻量变更）。核心能力：查询当前自动备份配置、开启/关闭定时备份任务、调整备份保留周期，自动记录原值与回滚语句。适用场景：自动备份策略管理、定时备份启停、保留周期调整。禁用场景：不执行实际备份操作、不删除已有备份文件。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 自动备份策略启停

查询并管理达梦数据库自动备份策略，支持定时备份任务启停与保留周期调整。

## 核心能力
- 查询当前自动备份配置与备份历史
- 开启/关闭定时备份任务
- 调整备份保留周期
- 自动记录原值并生成回滚语句

## 适用场景
- 自动备份策略管理
- 定时备份启停
- 备份保留周期调整
- 维护窗口暂停备份

## 禁用场景
- 不执行实际备份操作
- 不删除已有备份文件
- 不修改外部备份工具配置
- 变更前必须记录原值

## 变更前安全检查清单
1. 查询当前备份配置并记录原值
2. 确认备份目录存在且空间充足
3. 确认归档模式已开启
4. 通知相关业务团队
5. 准备回滚SQL语句

## 操作模板

```sql
-- ========== 1. 查询当前备份配置 ==========
-- 查询备份历史
SELECT BACKUP_ID, BACKUP_TYPE, STATUS, START_TIME, END_TIME, BACKUP_PATH
  FROM V$BACKUPSET
 ORDER BY START_TIME DESC;

-- 查询备份相关参数
SELECT PARA_NAME, PARA_VALUE, DESCRIPTION
  FROM V$PARAMETER
 WHERE UPPER(PARA_NAME) LIKE '%BACKUP%'
    OR UPPER(PARA_NAME) LIKE '%ARCHIVE%'
 ORDER BY PARA_NAME;

-- 查询归档配置
SELECT ARCHIVE_DEST, STATUS, BINDING
  FROM V$ARCHIVE_DEST;

-- ========== 2. 调整备份保留策略 ==========
-- 记录原值
SELECT PARA_VALUE AS OLD_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'BAK_USE_AP';

-- 设置备份保留天数（示例）
-- 达梦通过SP_SET_PARA_VALUE或备份脚本配置保留策略
CALL SP_SET_PARA_VALUE(1, 'BAK_USE_AP', 1);

-- ========== 3. 归档保留调整 ==========
-- 记录原值
SELECT PARA_VALUE AS OLD_UNDO
  FROM V$PARAMETER WHERE PARA_NAME = 'UNDO_RETENTION';
SELECT PARA_VALUE AS OLD_ARCH
  FROM V$PARAMETER WHERE PARA_NAME = 'ARCH_SPACE_LIMIT';

-- 调整归档空间限制
CALL SP_SET_PARA_VALUE(1, 'ARCH_SPACE_LIMIT', 102400);

-- ========== 4. 备份脚本管理（OS层面） ==========
-- 启用定时备份任务
-- crontab -e
-- 0 2 * * * /opt/dmdbms/bin/dmbackup.sh
-- 禁用定时备份任务
-- crontab -r (或注释对应行)

-- ========== 5. 验证配置 ==========
SELECT PARA_NAME, PARA_VALUE, DESCRIPTION
  FROM V$PARAMETER
 WHERE UPPER(PARA_NAME) LIKE '%BACKUP%'
    OR UPPER(PARA_NAME) LIKE '%ARCHIVE%'
 ORDER BY PARA_NAME;
```

## 回滚方案
```sql
-- 参数回滚:
-- CALL SP_SET_PARA_VALUE(1, 'BAK_USE_AP', <OLD_VALUE>);
-- CALL SP_SET_PARA_VALUE(1, 'ARCH_SPACE_LIMIT', <OLD_VALUE>);

-- 定时任务回滚: 恢复crontab中的备份任务条目
```

## 输出格式
- 变更前状态：备份参数原值、归档配置
- 变更后状态：新值与生效确认
- 备份历史：BACKUP_ID、TYPE、STATUS、TIME
- 回滚语句：参数回滚SQL

## 异常处理
- 归档未开启 -> 先开启归档再配置自动备份
- 磁盘空间不足 -> 清理过期备份或扩容
- crontab不存在 -> 创建新的定时备份脚本
- 参数修改不生效 -> 检查参数是否为动态参数
