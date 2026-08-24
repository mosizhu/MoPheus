# MySQL 资源限制管理 说明文档

## 能力简介
可控轻量变更，管理用户级连接数限制、查询资源控制（MAX_EXECUTION_TIME）、内存使用查看、存储配额与资源组，所有变更可回滚、可留痕。

## 适用场景
- 多租户资源隔离
- 用户级资源配额
- 性能限流
- 异常账号资源限制

## 触发话术
- "给这个账号限制最大连接数"
- "限制某账号的查询执行时间"
- "看看各用户的内存占用"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| action | string | 是 | | 操作类型：show/set_user_conn/set_query_timeout/set_resource_group |
| username | string | 否 | | 目标用户名 |
| host_pattern | string | 否 | | 目标用户 host 匹配（如 192.168.1.%） |
| max_user_connections | integer | 否 | 0 | 用户最大连接数（0 表示不限制） |
| max_execution_time | integer | 否 | 0 | 单查询最大执行时间（毫秒，0 表示不限制） |

## 输出示例
```
-- 设置用户级连接限制
ALTER USER 'app_user'@'192.168.1.%' WITH MAX_USER_CONNECTIONS 50;
-- 回滚: ALTER USER 'app_user'@'192.168.1.%' WITH MAX_USER_CONNECTIONS 0;
```

## 安全边界
- 本技能安全等级为 modify，仅执行用户级可控轻量变更
- 所有变更可回滚、可留痕，不前移全局 max_connections
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不修改全局 max_connections（归 db-mysql-config-tune）
- 不终止已有连接
- 仅限用户级资源限制
- 不调用其他 Skill

## 版本记录
- 2026-08-17 整改：补全缺失 YAML 元数据，补全 description 禁用场景要素，生成标准化 8 模块 README。
- 2026-08-15 初版。
