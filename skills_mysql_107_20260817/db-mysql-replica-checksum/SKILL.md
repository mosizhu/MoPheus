---
name: "db-mysql-replica-checksum"
description: "用于生成 MySQL 主从一致性校验方案，产出 pt-table-checksum 命令以及对校验差异报告（DIFFS/CHUNK 差异）的解读方法。适用场景：当用户需要校验主从数据一致性、生成 pt-table-checksum 执行命令并解读差异报告时触发。禁用场景：本技能为只读校验方案生成，严禁实际运行 pt-table-checksum 长任务、不修改表数据、不直连业务执行修复，仅产出校验命令与差异解读方法，不调用其他 Skill。"
version: "v1.0.0"
tags: db-query
params:
  - name: "master_host"
    type: "string"
    required: true
    default: ""
    desc: "主库地址（host:port）"
  - name: "replica_host"
    type: "string"
    required: true
    default: ""
    desc: "从库地址（host:port）"
  - name: "db_name"
    type: "string"
    required: false
    default: ""
    desc: "目标库名（不填表示校验所有库）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 主从一致性校验方案生成

> 本技能为 db-query 类校验方案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出 pt-table-checksum 校验命令与差异解读方法，不直接执行。

## 核心能力
- 生成主从数据一致性校验方案：pt-table-checksum 命令（含连接、库表范围、复制用户、分块参数），以及对校验差异报告（DIFFS 不为 0、CHUNK 状态）的解读方法。

## 适用场景
- 需要校验主从数据是否一致。
- 生成 pt-table-checksum 执行命令。
- 解读校验差异报告、定位不一致表/分块。

## 禁用场景 / 安全边界
- 不实际运行 pt-table-checksum 长耗时任务。
- 不修改表数据、不直连业务执行修复（数据修复由复制同步专项技能负责；本技能不调用其他 Skill，仅产出校验方案）。
- 不调用其他 Skill，仅按需手动触发，仅产出校验命令与解读。

## 执行逻辑（方案生成步骤）
1. 读取 master_host / replica_host / db_name，确认校验范围。
2. 生成 pt-table-checksum 命令（连接主库、指定复制用户、库表过滤、分块与限流参数）。
3. 生成差异报告解读指引（如何读取 percona.checksums / DIFFS 列）。
4. 输出结构化校验方案与解读方法。

## 方案模板输出（命令仅生成，不执行）

### 生成校验命令
```bash
# 在主库执行（通过复制账号将校验传播到从库）
pt-table-checksum \
  --host=<master_host> --port=<master_port> \
  --user=<checksum_user> --password=<pwd> \
  --databases=<db_name> \                # 不填则校验全部库
  --recursion-method=hosts \            # 或 processlist / dsn
  --chunk-size=1000 \
  --max-load=Threads_running=50 \       # 限流保护
  --replicate=percona.checksums
```

### 差异解读
```sql
-- 在主库查询校验结果
SELECT db, tbl, chunk, chunks,
       this_cnt, replica_cnt,
       this_crc, replica_crc,
       COALESCE(this_cnt - replica_cnt, 0) AS cnt_diff
FROM percona.checksums
WHERE master_cnt <> replica_cnt OR master_crc <> replica_crc
  OR ISNULL(master_crc) <> ISNULL(replica_crc);
-- DIFFS 列非 0 表示该分块主从不同；cnt_diff 为正表示主库多行
```

## 异常处理
- db_name 缺失：默认校验全部库，并提示大库建议分批（--databases 逐个库）以降低负载。
- 复制用户权限不足说明：提示需 SELECT、PROCESS、SUPER（或 REPLICATION CLIENT）、锁表权限。

## 输出格式
结构化校验方案文档，包含：pt-table-checksum 命令、分块/限流参数、差异报告解读 SQL、后续修复建议（数据修复由复制同步专项技能负责；本技能不调用其他 Skill）。
