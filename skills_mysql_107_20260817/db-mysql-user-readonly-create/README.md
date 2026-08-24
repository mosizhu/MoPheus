# MySQL 只读运维账号快速创建

## 能力简介
本技能创建仅具 SELECT 权限的只读运维账号（监控/审计/第三方只读接入），固化最小权限模板，默认无写/DDL/SUPER权限，限定来源主机范围。轻量化、自包含、不依赖其他 Skill。

## 适用场景
- 监控系统只读账号开通（如 Prometheus exporter 账号）
- 审计账号开通（只读查看数据）
- 第三方只读数据接入（如 BI 工具只读查询）
- 数据分析只读账号（只查不改）

## 触发话术
- "创建一个只读监控账号"
- "给BI系统开通只读权限"
- "创建一个审计只读账号"
- "帮我建一个只有SELECT权限的账号"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| username | string | 是 | | 只读账号用户名 |
| host_pattern | string | 是 | | 允许登录的主机范围（禁止%全通配） |
| password | string | 是 | | 账号密码（需符合密码策略） |
| grant_database | string | 否 | * | 授权访问的数据库，默认*全部库 |

## 输出示例
```
# 只读账号创建结果

> **实例**: prod-master:3306
> **操作**: 创建只读账号 monitor_user@10.0.0.%

| 属性 | 值 |
|------|-----|
| 用户名 | monitor_user |
| 主机范围 | 10.0.0.% |
| 授权库 | *.* (全部库) |
| 权限 | SELECT (只读) |

### 验证
GRANT SELECT ON *.* TO 'monitor_user'@'10.0.0.%'  ✓

### 回滚命令
DROP USER 'monitor_user'@'10.0.0.%';
```

## 安全边界
- 本技能安全等级为 modify，仅创建 SELECT-only 只读账号
- 不赋予 SUPER/FILE/GRANT OPTION 等高危权限
- 禁止使用 % 全通配主机
- 变更前记录操作日志，全程可追溯、可回滚
- 仅按需手动触发，单次执行耗时 ≤3s

## 禁用场景
- 不赋予 SUPER/FILE/GRANT OPTION 等高危权限
- 不授予 INSERT/UPDATE/DELETE/DDL 权限
- 不修改或删除已有账号
- 不创建 DML 账号（归 db-mysql-account-manage）
- 禁止使用 % 全通配主机

## 版本记录
- v1.0.0（2026-07-28）：按出厂标准化规范新建，覆盖只读运维账号快速创建能力
