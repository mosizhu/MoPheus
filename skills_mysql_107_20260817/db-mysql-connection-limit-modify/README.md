# MySQL 用户连接数限制微调

## 能力简介
本技能对 MySQL 用户级连接数限制（max_user_connections）执行可控轻量变更：查看当前连接限制与实际连接数、设置用户级连接限制、重置为无限制。不影响已有连接，仅限制后续新连接。轻量化、自包含、不依赖其他 Skill。

## 适用场景
- 单账号连接数限制（防止应用连接风暴）
- 多租户连接配额管理
- 异常账号连接数紧急限制
- 按服务等级分配连接配额

## 触发话术
- "限制app_user最多100个连接"
- "查看各账号的连接数限制"
- "把monitor_user的连接限制改成50"
- "重置app_user的连接限制为无限制"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| action | string | 是 | | 操作类型：show/set/reset |
| username | string | 是 | | 目标账号用户名 |
| host_pattern | string | 是 | | 目标账号主机范围 |
| max_connections | integer | 否 | 100 | 用户级最大连接数，0=无限制 |

## 输出示例
```
# 用户连接数限制变更结果

> **实例**: prod-master:3306
> **操作**: 设置用户连接限制 (app_user@10.0.0.% → MAX_USER_CONNECTIONS 100)

| 属性 | 变更前 | 变更后 | 状态 |
|------|--------|--------|------|
| max_user_connections | 0 (无限制) | 100 | ✓ 已生效 |
| 当前连接数 | 45 | 45 | - 不受影响 |

### 回滚命令
ALTER USER 'app_user'@'10.0.0.%' WITH MAX_USER_CONNECTIONS 0;
```

## 安全边界
- 本技能安全等级为 modify，仅调整用户级连接数限制
- 不修改全局 max_connections、不终止已有连接
- 变更前记录原值，全程可追溯、可回滚
- 仅按需手动触发，单次执行耗时 ≤3s

## 禁用场景
- 不修改全局 max_connections（归 db-mysql-config-tune）
- 不终止已有连接（KILL 操作不属本技能范围）
- 不修改认证配置（密码/认证插件等）
- 不修改网络相关参数
- 仅限用户级 max_user_connections 调整

## 版本记录
- v1.0.0（2026-07-28）：按出厂标准化规范新建，覆盖用户级连接数限制微调能力
