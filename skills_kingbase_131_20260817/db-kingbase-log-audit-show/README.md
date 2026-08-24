# Kingbase日志查询与审计查看

## 能力简介
本技能用于查询Kingbase日志配置与审计信息。支持日志配置参数查询、慢查询日志统计与分析、WAL日志列表与归档状态查询、连接日志状态查看、日志轮转配置查询，帮助进行日志审计与问题排查。

## 适用场景
- 错误日志排查与故障定位
- 慢查询日志分析与性能优化
- WAL归档信息查询
- 审计日志配置查看

## 触发话术
- "查看Kingbase的日志配置和慢查询情况"
- "分析一下最近的WAL日志状态"
- "查看数据库的错误日志和连接日志"
- "开启慢查询日志并设置阈值"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| log_type | string | 否 | | 日志类型：error/slow/wal |

## 输出示例
```
日志审计结果：
  - 日志级别: log_min_duration_statement = -1（未开启慢查询日志）
  - 日志输出: stderr
  - 慢查询TOP5:
    1. SELECT * FROM large_table ... avg: 3200ms
    2. UPDATE orders SET ... avg: 1800ms
  - WAL归档: archived_count=1024, failed_count=0（正常）
  - 当前连接数: 45/200
```

## 安全边界
- 本技能安全等级为 query，仅执行查询操作，不修改日志配置、不清理日志文件
- 不涉及数据变更与参数调整
- 所有查询操作可追溯、可审计

## 禁用场景
- 不修改日志文件路径
- 不清理日志文件
- 不修改非日志类配置参数

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。
