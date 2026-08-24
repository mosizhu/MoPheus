# db-kingbase-security-audit

## 能力简介

Kingbase安全基线审计技能。核心能力：安全配置检查、认证方式审计、权限合规扫描、审计日志分析、加密配置评估。适用场景：安全合规检查、等保测评、安全基线评估、安全事件审计。禁用场景：不修改安全配置（仅输出审计报告）。

## 适用场景

- 等保测评与安全合规检查
- 安全基线评估与差距分析
- 认证方式、权限合规、SSL/审计日志配置审计
- 安全事件审计与溯源

## 触发话术

- "审计一下Kingbase的安全基线配置"
- "做一遍等保合规检查，看看差距在哪"
- "检查认证方式和权限分配是否合规"
- "看看审计日志是否开启、SSL有没有配"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|-------|------|-----|-------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| audit_scope | string | 否 | all | 审计范围：auth/permission/config/audit_log/all |

## 输出示例

```
=== Kingbase安全基线审计报告 ===
- 认证方式: 发现 trust 认证 1 处（高风险，建议改 scram-sha-256）
- 超级用户: 2个（正常）
- 密码策略: password_encryption=md5（建议升级 SCRAM）
- SSL状态: off（建议生产环境启用）
- 审计日志: log_statement=none（建议开启 mod）
- 行级安全: 未启用（建议对敏感表评估启用）
建议: 1. 收敛 trust 认证 2. 升级密码加密 3. 启用审计日志
```

## 安全边界

- 本技能为只读审计，安全等级 query，仅执行查询操作
- 仅查询 sys_roles / sys_settings / sys_hba_file_rules / sys_audit 等系统视图与审计视图
- 不执行任何安全配置修改、不启用审计、不开 RLS

## 禁用场景

- 不修改 sys_hba.conf 认证规则
- 不执行 ALTER SYSTEM / ALTER ROLE / ALTER TABLE 等任何变更
- 不启用审计扩展、不开启行级安全
- 不修改 SSL、监听地址、密码策略等安全配置

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。

