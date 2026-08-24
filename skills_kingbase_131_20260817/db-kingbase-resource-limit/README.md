# db-kingbase-resource-limit

## 能力简介

Kingbase资源限制与配额管理技能。核心能力：用户级连接限制、内存配额配置、IO限流、CPU资源控制、Statement Timeout配置。适用场景：多租户资源隔离、用户级资源配额、性能限流。禁用场景：不修改全局核心资源参数。

## 适用场景

- 多租户环境下对用户/数据库进行资源隔离与限流
- 防止慢查询、大事务、连接风暴、OOM 拖垮数据库
- 为不同业务账号配置连接数、内存、超时等配额

## 触发话术

- "限制某个用户的连接数和内存使用"
- "给报表账号设置 statement_timeout 防止慢查询"
- "查看当前各用户的资源使用率和配额"
- "防止连接风暴，限制数据库最大连接数"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|-------|------|-----|-------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |

## 输出示例

```
资源限制查询结果：
  - 用户 app_user: 连接上限 50 / 当前 12 (24%)
  - 用户 etl_user: work_mem=128MB, temp_file_limit=10GB
  - 数据库 core_db: 连接上限 200 / 当前 88
  - 超时配置: statement_timeout=60s, lock_timeout=30s
```

## 安全边界

- 本技能为可控轻量变更（safe_level=modify），支持用户/数据库/会话级参数调整
- 全局核心参数（shared_buffers、max_connections 等需重启项）仅提供方案，不在线调整
- 所有变更须可追溯、可回滚，建议在维护窗口执行

## 禁用场景

- 不修改需重启生效的全局核心资源参数
- 不执行实例启停、版本升级等运维操作
- 不赋 superuser 或越权提权

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time；重写被复制槽模板污染的「触发话术/输出示例/安全边界/禁用场景」等模块、补本模块。

