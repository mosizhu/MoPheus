# db-dm-three-power-separation

## 能力简介
达梦 DM8 三权分立合规核查技能（纯只读）。核心能力：核查数据库管理员 SYSDBA、安全管理员 SYSSSO、审计管理员 SYSAUDITOR 三员账号是否独立启用与权限分离，基于 DBA_USERS / DBA_ROLE_PRIVS / DBA_SYS_PRIVS 等数据字典验证三权分立落地，并核查远程 SYSDBA 登录限制与越权高权限持有情况，输出分离合规结论与差距项。适用场景：等保2.0三级三权分立预检、安全合规核查、账号权限审计、监管检查准备。禁用场景：不修改任何配置与账号、不执行任何写操作，仅读取数据字典并产出只读核查报告；严禁对 SYS / SYSSSO / SYSAUDITOR 系统账号执行变更。

## 适用场景
等保2.0 三级「访问控制-三权分立」条款预检；安全合规例行核查；账号权限审计；监管检查与内部审计准备。

## 触发话术
- 「请对达梦实例核查三权分立：SYSDBA / SYSSSO / SYSAUDITOR 是否独立启用且权限分离，实例地址 host:port」
- 「帮我做达梦三权分立合规核查，输出分离合规结论与差距项」
- 「db-dm-three-power-separation：达梦三员账号与权限分离只读核查」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-three-power-separation",
  "instance": "192.168.10.10:5236",
  "three_power_separation": {
    "sysdba":     { "exists": true, "status": "OPEN" },
    "syssso":     { "exists": true, "status": "OPEN" },
    "sysauditor": { "exists": true, "status": "OPEN" },
    "remote_sysdba_disabled": true
  },
  "separation_compliant": true,
  "findings": ["三权分立已启用且权限分离合规"],
  "risk_level": "低",
  "status": "success"
}
```

## 安全边界
纯只读（safe_level: query）：仅查询数据字典，不修改任何配置与账号，不对 SYS / SYSSSO / SYSAUDITOR 执行任何变更；自包含、不依赖其他 Skill。

## 禁用场景
不修改任何配置与账号，不执行任何写操作；仅读取数据字典并产出只读核查报告；严禁对 SYS / SYSSSO / SYSAUDITOR 系统账号执行变更。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-security，safe_level: query）
