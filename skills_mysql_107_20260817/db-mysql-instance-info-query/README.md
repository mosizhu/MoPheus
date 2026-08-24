# MySQL 实例基础信息与配置查询 说明文档

## 能力简介
只读查询 MySQL 实例的基础运行信息，包括版本号、编译选项、字符集配置、关键参数值、数据库与表空间列表、实例运行状态等。通过内置诊断链对版本兼容性和参数配置进行基线对比分析，输出实例全景报告与升级前只读兼容性检查。

## 适用场景
- 日常运维中查询 MySQL 实例版本、字符集、数据目录等基础信息
- 检查关键配置参数是否合理（如 buffer_pool_size、max_connections 等）
- 查看数据库列表、表空间大小、实例运行时长与线程状态
- 升级前兼容性只读检查（完整升级策略归 db-mysql-version-upgrade-plan）

## 触发话术
- "查一下这个 MySQL 实例的版本和配置信息"
- "帮我看看数据库实例的运行状态和参数配置"
- "查询 MySQL 实例的字符集和编译选项"
- "升级前帮我做个兼容性只读检查"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL 实例端口 |

## 输出示例
```
MySQL实例版本: 8.0.35
字符集: utf8mb4
数据目录: /data/mysql/3306/data
max_connections: 500
当前连接数: 120 (使用率24%)
实例运行时长: 45天12小时
InnoDB Buffer Pool大小: 8GB

=== 升级前只读检查 ===
认证插件: caching_sha2_password (兼容)
query_cache: 未使用 (8.0已移除, 无影响)
表兼容性: 全部通过 CHECK TABLE FOR UPGRADE
结论: 可升级至 8.0.x 目标版本（策略详见 db-mysql-version-upgrade-plan）
```

## 安全边界
- 本技能安全等级为 query，仅执行只读查询与评估，不执行任何变更操作
- 不涉及任何高危操作（数据删除、表结构销毁、实例下线、参数修改、版本升级等）
- 参数调整仅以建议命令形式输出，由人工授权后在维护窗口执行
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不执行任何参数修改操作（如 SET GLOBAL、SET PERSIST 等）
- 不执行实例启停操作
- 不执行版本升级操作
- 不执行安全基线检查（空密码/匿名用户/远程 root/SSL 等移交 password-check、permission-scan、port-check 安全域技能）

## 版本记录
- 2026-07-24 整改：safe_level 由 modify 调整为 query；tags 由 db-modify 调整为 db-query；移除正文"§八 安全基线检查"整段（移交安全域）；"版本升级检查"收敛为"升级前只读检查"（策略归 db-mysql-version-upgrade-plan）；补全 params/author/update_time；收敛 description 三要素；移除正文独立场景字段。
- 2026-07-21 初版。
