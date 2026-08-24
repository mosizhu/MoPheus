# db-kingbase-logical-replication

## 能力简介

Kingbase逻辑复制专项技能。核心能力：发布/订阅管理、逻辑复制冲突处理、数据同步状态监控、版本间数据迁移。适用场景：在线数据迁移、跨版本数据同步、数据分发、读写分离。禁用场景：不执行大表初始化数据全量同步（建议结合物理备份）。

## 适用场景

- 在线数据迁移、跨版本数据同步、读写分离、数据分发
- 表级/库级增量数据同步与多向分发
- 逻辑复制发布/订阅的创建、变更、监控与冲突处理

## 触发话术

- "帮我在主库创建发布（PUBLICATION），把 orders 表发布出去"
- "在备库创建订阅（SUBSCRIPTION）同步主库数据"
- "查看逻辑复制的发布、订阅状态和同步延迟"
- "逻辑复制出现冲突或报错，帮我排查和处理"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|-------|------|-----|-------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| pub_name | string | 否 | - | 发布名称（可选） |
| sub_name | string | 否 | - | 订阅名称（可选） |

## 输出示例

### 发布列表
```
 pubname    | puballtables | pubinsert | pubupdate | pubdelete | pubtruncate
------------+--------------+-----------+-----------+-----------+-------------
 pub_orders | f            | t         | t         | t         | f
```

### 订阅状态
```
 subname        | subenabled | subslotname    | subpublications
----------------+------------+----------------+-----------------
 sub_from_pub01 | t          | sub_from_pub01 | {pub_orders}
```

### 同步延迟
```
 subname        | lag_bytes
----------------+-----------
 sub_from_pub01 | 8192
```

## 安全边界

- 发布/订阅为复制元数据对象（PUBLICATION / SUBSCRIPTION），DROP 仅删除元数据、不影响业务表数据；删除前须确认不再使用并评估回滚。
- 变更类操作（CREATE / ALTER / DROP PUBLICATION、SUBSCRIPTION）须在主备两端分别评估、可追溯、可回滚。
- 逻辑复制参数（wal_level 等）多为需重启项，变更前须确认维护窗口。
- 连接串中口令以占位符呈现，禁止写入明文口令。

## 禁用场景

- 不执行大表初始化数据全量同步（建议结合物理备份）
- 不执行主从切换、重建备库、修改 synchronous_standby_names 等高影响操作
- 不执行 DROP TABLE / DATABASE、TRUNCATE、无 WHERE 变更、赋 superuser、明文口令写入

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。

