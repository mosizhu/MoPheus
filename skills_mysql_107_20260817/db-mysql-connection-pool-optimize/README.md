# MySQL 连接池与线程管理优化 说明文档

## 能力简介
连接数使用分析与瓶颈定位、MySQL Thread Pool 配置优化、ProxySQL 连接池调优、连接生命周期管理、连接风暴防护方案、应用侧连接池配置评审。

## 适用场景
- 连接数打满排查（Too many connections）
- 连接池参数调优（Thread Pool / ProxySQL）
- 连接风暴防护
- 应用侧连接池配置评审
- 连接复用率提升
- Aborted 连接排查

## 触发话术
- "连接数打满了怎么优化"
- "帮我调优 Thread Pool"
- "设计连接风暴防护方案"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| pool_type | string | 否 | mysql | 连接池类型：mysql（Thread Pool）/proxysql（ProxySQL）/application（应用侧） |
| current_qps | string | 否 | | 当前 QPS（如 5000），用于评估连接池规格 |

## 输出示例
```
=== 连接池类型矩阵 ===
mysql      MySQL Thread Pool   thread_pool_size/oversubscribe/idle_timeout
proxysql   ProxySQL连接池       max_connections/free_connections_pct/latency
application 应用侧连接池        pool_size/timeout/maxLifetime

=== 连接风暴防护三道防线 ===
1. 用户级连接限制: ALTER USER ... WITH MAX_USER_CONNECTIONS n
2. 全局连接限制: max_connections（归 config-tune）
3. 连接错误限制: max_connect_errors
```

## 安全边界
- 本技能安全等级为 modify，仅执行可控轻量变更（Thread Pool 参数）
- 所有变更可回滚、可留痕
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不修改 ProxySQL 实例本身配置
- 不修改全局 max_connections（归 db-mysql-config-tune）
- 不终止已有连接（不执行 KILL）
- 不修改认证配置
- 不调用其他 Skill

## 版本记录
- 2026-08-17 整改：README 由非标模块重构为标准 8 模块；description 禁用场景归一为禁用场景；author 归一为出厂预置。
- 2026-08-15 初版。
