# db-kingbase-replication-slot-manage

## 能力简介

Kingbase复制槽专项管理技能。核心能力：物理/逻辑复制槽创建、删除、监控、故障处理；主备库复制槽关联诊断；WAL保留策略调整。适用场景：复制槽生命周期管理、备库激活复制槽、复制槽异常排查、max_replication_slots参数调整。禁用场景：不执行主从切换、不修改流复制拓扑。

## 适用场景

- 流复制备库激活（创建物理复制槽，保障 WAL 连续性）
- 逻辑复制搭建（创建逻辑复制槽，供 CDC / 数据同步消费）
- 复制槽状态监控与堆积诊断（WAL 堆积、active=false 排查）
- 主备复制槽关联诊断与资源使用率（max_replication_slots）预警
- 复制槽清理（inactive / 废弃槽删除）与 WAL 保留策略（wal_keep_size）调整
- 备库扩容 / 重建时的复制槽重建

## 触发话术

- "管理Kingbase复制槽"
- "查看复制槽状态"
- "创建/删除复制槽"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|-------|------|-----|-------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |

## 输出示例

```
复制槽创建成功：standby_slot_01
当前状态：active=true
```

## 安全边界

可控轻量变更操作，所有变更均可回滚

## 禁用场景

- 不执行主从切换操作
- 不修改流复制拓扑配置
- 不删除正在使用的复制槽

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。

