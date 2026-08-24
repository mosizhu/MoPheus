# MySQL主从复制状态与延迟查询 说明文档

## 能力简介
本技能用于 MySQL 主从复制架构的只读状态查询与延迟排查。支持复制通道状态监控、GTID 执行位置查询、半同步复制状态检查、多源复制通道管理，以及 replica_net_timeout 网络超时参数查询（本技能为该参数查询的唯一 owner），帮助快速定位复制延迟根因。仅输出查询结果，不执行任何写操作。

## 适用场景
- 主从复制状态监控与延迟排查。
- GTID 一致性检查与复制线程状态核对。
- 半同步复制状态检查与多源复制通道状态查询。
- replica_net_timeout 网络超时参数查询（本技能唯一 owner）。

## 触发话术
- "查一下 MySQL 从库的复制延迟是多少"
- "看看复制通道的状态，IO 线程和 SQL 线程是否正常"
- "检查一下 GTID 执行情况和半同步复制状态"
- "查一下 replica_net_timeout 配置"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| channel_name | string | 否 | | 复制通道名（可选，多源复制时使用） |

## 输出示例
```
[复制通道] 默认通道
  - IO线程: Running
  - SQL线程: Running
  - 复制延迟: 0秒
  - GTID已执行: 3e11ea47-1234-11ee-a1b2-000123456789:1-10005
  - GTID已接收: 3e11ea47-1234-11ee-a1b2-000123456789:1-10005
  - 半同步复制: 已启用
  - replica_net_timeout: 60
```

## 安全边界
- 本技能安全等级为 query（只读安全），仅执行查询，不做任何变更。
- 不修改复制参数（含 replica_net_timeout、并行复制参数等）。
- 异常时返回友好提示，不暴露原始报错栈，所有查询可追溯、可审计。

## 禁用场景
- 不执行主从切换操作。
- 不启动/停止复制线程（START/STOP REPLICA）。
- 不修改复制配置参数（包括 replica_net_timeout，仅本技能查询）。
- 不调用其他 Skill。

## 版本记录
- v1.0.0（2026-07-24）：统一 safe_level=query、tags=db-query；删除原 modify 变更段；明确 replica_net_timeout 唯一 owner；收敛 description；补 update_time。
