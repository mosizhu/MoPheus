# db-dm-restore-point

## 能力简介
达梦闪回恢复点（Restore Point）生命周期管理技能。通过 CREATE RESTORE POINT 创建命名恢复点、DROP RESTORE POINT 删除恢复点、查询 V$RESTORE_POINT 列举恢复点，并支持基于恢复点 LSN 的 AS OF 闪回查询来定位变更前数据状态。所有变更均为轻量级、可回滚（删除即撤销）的对象级操作，不复制数据、不影响业务。

## 适用场景
- 大版本升级 / 结构变更（DDL）前的安全锚点
- 批量逻辑修复 / 数据订正前的快照标记
- 误删数据前的状态留存与快速比对基准
- 回归测试的比对基准点建立

## 触发话术
- “变更前帮我建一个达梦恢复点”
- “达梦怎么打一个闪回快照锚点？”
- “列一下当前实例有哪些恢复点”
- “这个恢复点不要了，删掉它”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
| --- | --- | --- | --- | --- |
| instance_host | string | 是 | 空 | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```
-- 创建
CREATE RESTORE POINT RP_PRE_DDL_20260815;
-- 查询
SELECT NAME, LSN, TIME FROM V$RESTORE_POINT WHERE NAME='RP_PRE_DDL_20260815';
-- 行: RP_PRE_DDL_20260815 | 128945 | 2026-08-15 22:10:03
-- 闪回查询（变更前数据）
SELECT * FROM SCHEMA.TB_ORDER AS OF LSN 128945;
-- 删除（回滚）
DROP RESTORE POINT RP_PRE_DDL_20260815;
```

## 安全边界
- 仅允许 CREATE/DROP RESTORE POINT 与只读查询（含 AS OF 闪回查询）。
- 严禁 DROP TABLE / TRUNCATE / DELETE 业务数据、严禁 ALTER DATABASE / 实例下线、严禁 GRANT DBA/SUPER。
- 单实例恢复点数量建议 ≤ 业务约定上限（如 10 个）。
- 恢复点不构成备份，保留受 ENABLE_FLASHBACK 与闪回空间约束。
- 创建后须记录恢复点名称与创建时间，纳入变更台账。

## 禁用场景
- 禁止在生产业务高峰（交易日、大促、批量跑批时段）随意创建大量恢复点
- 禁止对恢复点执行任何表/数据删除或实例级操作
- 禁止以恢复点替代正式备份
- 禁止赋予 SUPER/DBA 等超级权限
- ENABLE_FLASHBACK=0（未开启闪回）时不可创建恢复点

## 版本记录
- v1.0.0（2026-08-15）：出厂预置首版，覆盖恢复点创建/查询/删除与 AS OF 闪回查询，含变更前检查清单、回滚方案与安全边界。
