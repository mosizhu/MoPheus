---
name: "db-mysql-tde-encrypt-check"
description: "MySQL TDE静态加密与keyring检查及建议（纯只读）技能。单一职责：检查表空间加密状态、keyring密钥插件状态与master key状态、密钥生命周期合规情况，并给出整改建议。适用场景：静态数据加密合规核查、等保/PIPL加密项预检、密钥管理评估。禁用场景：不执行master key轮换、不重新初始化keyring、不重建加密表空间等破坏性动作（safe_level=query，仅检查与建议，不执行写操作）；证书/密钥文件操作属OS级高危，仅检查与建议。"
version: "v1.0.0"
tags: db-security
params:
  - name: instance_host
    type: string
    required: true
    default: ""
    desc: 目标 MySQL 实例地址（host:port）
  - name: instance_port
    type: integer
    required: false
    default: 3306
    desc: MySQL 实例端口
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL TDE 静态加密与 keyring 检查

> 单一职责：检查 MySQL 静态数据加密（TDE）与 keyring 密钥管理状态，给出合规建议。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 检查表空间加密状态、keyring 插件状态与 master key 状态、密钥生命周期合规情况，输出检查报告与整改建议。

## 适用场景
- 静态数据加密合规核查、等保/PIPL 加密项预检、密钥管理评估。

## 禁用场景 / 安全边界
- 不执行 master key 轮换、不重新初始化 keyring、不重建加密表空间等破坏性动作。
- 证书/密钥文件操作属 OS 级高危，仅检查与建议。
- 仅只读查询；不执行任何写操作；不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化只读步骤）
1. 检查 keyring 插件是否加载、early_plugin_load 配置。
2. 检查表空间加密状态（information_schema.tables CREATE_OPTIONS 含 ENCRYPTED）。
3. 检查 master key 状态与密钥生命周期相关变量。
4. 结构化输出检查报告与整改建议（含定期轮换建议，但不执行）。

## keyring 插件状态检查
```sql
SHOW PLUGINS WHERE NAME LIKE '%keyring%';
SHOW VARIABLES LIKE 'early_plugin_load';
SHOW VARIABLES LIKE 'innodb_redo_log_encrypt';
SHOW VARIABLES LIKE 'innodb_temp_tablespace_encrypt';
```

## 表空间加密状态检查
```sql
-- 加密表清单
SELECT TABLE_SCHEMA, TABLE_NAME, CREATE_OPTIONS
FROM information_schema.tables
WHERE CREATE_OPTIONS LIKE '%ENCRYPTED%'
  AND TABLE_SCHEMA NOT IN ('information_schema','performance_schema','mysql','sys')
ORDER BY TABLE_SCHEMA, TABLE_NAME;

-- 未加密的明细表（建议加密的敏感表）
SELECT TABLE_SCHEMA, TABLE_NAME
FROM information_schema.tables
WHERE TABLE_TYPE='BASE TABLE'
  AND TABLE_SCHEMA NOT IN ('information_schema','performance_schema','mysql','sys')
  AND CREATE_OPTIONS NOT LIKE '%ENCRYPTED%'
ORDER BY TABLE_SCHEMA, TABLE_NAME;
```

## master key 状态与密钥生命周期检查
```sql
-- InnoDB 表空间加密使用的 master key 标识（keyring 已加载时）
SELECT * FROM performance_schema.keyring_keys;  -- 部分版本/插件支持
-- 密钥轮换相关（仅检查当前策略，不执行 ALTER INSTANCE ROTATE INNODB MASTER KEY）
SHOW VARIABLES LIKE 'innodb_encrypt%';
```

## 整改建议（仅建议，不执行）
- keyring 未加载：在 my.cnf 配置 early-plugin-load=keyring_file.so 并重启加载（需运维窗口，属变更）。
- 敏感表未加密：对含 PII/PCI/PHI 的表执行 `ALTER TABLE ... ENCRYPTION='Y'`（需业务低峰，属变更）。
- master key 轮换：定期执行 `ALTER INSTANCE ROTATE INNODB MASTER KEY`（建议由密钥管理流程驱动，本技能不代执行）。
- 密钥生命周期：建立密钥生成/轮换/归档/销毁流程，启用 redo/temp 表空间加密。

## 异常处理
- 查询失败时捕获异常，提示检查实例连接、keyring 权限与插件状态，不向上抛出原始堆栈。

## 输出格式
- 结构化输出：keyring 状态 + 加密表统计（已加密/未加密）+ master key 状态 + 密钥生命周期建议。
