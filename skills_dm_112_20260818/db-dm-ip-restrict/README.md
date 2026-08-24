# db-dm-ip-restrict

## 能力简介
达梦 DM8 IP 访问控制配置技能（轻量可回滚变更）。核心能力：通过 ALTER USER ... LIMIT ALLOW_IP / ALLOW_DATETIME 配置账号级登录 IP 白名单与时段限制，结合 dm.ini 的 LISTEN_ADDR 绑定与 ENABLE_REMOTE_SYSDBA 禁用实现网络层收敛，并提供防火墙白 / 黑名单思路。适用场景：等保2.0三级访问控制收敛、运维 / 应用来源 IP 白名单、禁止远程 SYSDBA、登录时段限制。禁用场景：不删除账号、不修改表结构、不赋予高权限；网络层黑名单以实际防火墙策略为准；不影响 SYS / SYSSSO / SYSAUDITOR。

## 适用场景
等保2.0 三级「访问控制」来源收敛；运维 / 应用来源 IP 白名单；禁止远程 SYSDBA；登录时段限制。

## 触发话术
- 「请对达梦实例配置账号级登录 IP 白名单与禁止远程 SYSDBA，实例地址 host:port」
- 「帮我做达梦 IP 访问控制收敛，要求可回滚且注明防火墙策略」
- 「db-dm-ip-restrict：达梦 ALTER USER LIMIT ALLOW_IP 与 dm.ini 网络收敛」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-ip-restrict",
  "instance": "192.168.10.10:5236",
  "allow_ip": ["192.168.10.*","127.0.0.1"],
  "allow_datetime": "MON 08:00:00 - FRI 18:00:00",
  "listen_addr": "192.168.10.10",
  "remote_sysdba_disabled": true,
  "rollback": "ALTER USER ... LIMIT ALLOW_IP NULL / SP_SET_PARA_VALUE(2,'LISTEN_ADDR','<原值>')",
  "status": "success"
}
```

## 安全边界
仅配置账号级 ALLOW_IP / ALLOW_DATETIME 与 dm.ini 绑定 / 远程 SYSDBA 开关；不删除账号、不修改表结构、不赋予高权限；不影响 SYS / SYSSSO / SYSAUDITOR；网络层策略以实际防火墙为准且须可回滚。

## 禁用场景
不删除账号、不修改表结构、不赋予高权限；网络层黑名单以实际防火墙策略为准（DM 账号级仅支持 ALLOW_IP 白名单）；不影响 SYS / SYSSSO / SYSAUDITOR 系统账号。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-modify，safe_level: modify）
