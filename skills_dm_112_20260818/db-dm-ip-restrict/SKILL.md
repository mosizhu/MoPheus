---
name: "db-dm-ip-restrict"
description: "达梦 DM8 IP 访问控制配置技能（轻量可回滚变更）。核心能力：通过 ALTER USER ... LIMIT ALLOW_IP / ALLOW_DATETIME 配置账号级登录 IP 白名单与时段限制，结合 dm.ini 的 LISTEN_ADDR 绑定与 ENABLE_REMOTE_SYSDBA 禁用实现网络层收敛，并提供防火墙白 / 黑名单思路。适用场景：等保2.0三级访问控制收敛、运维 / 应用来源 IP 白名单、禁止远程 SYSDBA、登录时段限制。禁用场景：不删除账号、不修改表结构、不赋予高权限；网络层黑名单以实际防火墙策略为准；不影响 SYS / SYSSSO / SYSAUDITOR。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host" type: "string" required: true default: "" desc: "达梦实例地址（host:port）"
  - name: "instance_port" type: "integer" required: false default: 5236 desc: "达梦实例端口"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 IP 访问控制配置

> 轻量可回滚变更（safe_level: modify）。配置账号级登录 IP 白名单 / 时段限制，并结合 dm.ini 绑定与远程 SYSDBA 禁用实现收敛。所有变更可回滚。自包含。

## 核心能力
- 配置账号级登录 IP 白名单（ALTER USER ... LIMIT ALLOW_IP，可逆）
- 配置账号级登录时段限制（ALTER USER ... LIMIT ALLOW_DATETIME）
- 收敛监听地址（dm.ini LISTEN_ADDR）与禁用远程 SYSDBA（ENABLE_REMOTE_SYSDBA）
- 提供网络层防火墙白 / 黑名单思路（以实际网络 / 防火墙策略为准）

## 适用场景
- 等保2.0 三级「访问控制」来源收敛
- 运维 / 应用来源 IP 白名单
- 禁止远程 SYSDBA、登录时段限制

## 禁用场景
- 不删除账号、不修改表结构、不赋予高权限
- 网络层黑名单以实际防火墙策略为准（DM 账号级仅支持 ALLOW_IP 白名单）
- 不影响 SYS / SYSSSO / SYSAUDITOR 系统账号

## 变更前检查清单
- [ ] 记录原 ALLOW_IP / ALLOW_DATETIME：`SELECT USERNAME, ALLOW_ADDR, ALLOW_DT FROM SYSUSERS WHERE USERNAME = UPPER('&username');`
- [ ] 记录原 LISTEN_ADDR / ENABLE_REMOTE_SYSDBA：`SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME IN ('LISTEN_ADDR','ENABLE_REMOTE_SYSDBA');`
- [ ] 确认运维 / 应用 IP 已纳入白名单，避免自锁
- [ ] 在变更窗口执行并准备回滚

## 操作模板

```sql
-- ========== 1. 核查账号级 IP / 时段限制现状 ==========
SELECT USERNAME, ALLOW_ADDR, ALLOW_DT, NOT_ALLOW_ADDR
  FROM SYSUSERS
 WHERE USERNAME = UPPER('&username');

-- ========== 2. 设置账号级登录 IP 白名单（仅允许指定网段；可逆） ==========
ALTER USER APP_USER LIMIT ALLOW_IP "192.168.10.*","127.0.0.1";

-- ========== 3. 设置登录时段限制（可选：周一 8:00 至周五 18:00） ==========
ALTER USER APP_USER LIMIT ALLOW_DATETIME "MON" "8:00:00" TO "FRI" "18:00:00";

-- ========== 4. dm.ini 收敛（需 SYSDBA，部分需重启） ==========
-- 绑定监听地址（仅内网卡可达），静态参数需重启
SP_SET_PARA_VALUE(2, 'LISTEN_ADDR', '192.168.10.10');
-- 禁用远程 SYSDBA 登录（安全基线），动态参数即时生效
SP_SET_PARA_VALUE(1, 'ENABLE_REMOTE_SYSDBA', 0);
```

```bash
# ========== 5. 网络层防火墙白名单思路（示例 iptables，以实际网络 / 防火墙策略为准） ==========
iptables -A INPUT -p tcp --dport 5236 -s 192.168.10.0/24 -j ACCEPT
iptables -A INPUT -p tcp --dport 5236 -s 10.0.0.0/24     -j ACCEPT
iptables -A INPUT -p tcp --dport 5236 -j DROP
# 说明：DM 账号级仅支持 ALLOW_IP 白名单；来源黑名单建议在网络层实现，且须可回滚。
```

## 回滚方案
```sql
-- 回滚账号级 IP / 时段限制（NULL 恢复默认允许全部）
ALTER USER APP_USER LIMIT ALLOW_IP NULL;
ALTER USER APP_USER LIMIT ALLOW_DATETIME NULL;
-- 回滚 dm.ini 收敛（LISTEN_ADDR 为静态参数，改回后需重启）
SP_SET_PARA_VALUE(2, 'LISTEN_ADDR', '<原值>');
SP_SET_PARA_VALUE(1, 'ENABLE_REMOTE_SYSDBA', <原值>);
```
```bash
# 防火墙回滚示例
iptables -D INPUT -p tcp --dport 5236 -j DROP
```

## 安全边界
仅配置账号级 ALLOW_IP / ALLOW_DATETIME 与 dm.ini 绑定 / 远程 SYSDBA 开关；不删除账号、不修改表结构、不赋予高权限；不影响 SYS / SYSSSO / SYSAUDITOR；网络层策略以实际防火墙为准且须可回滚。

## 异常处理
- 登录提示「无效的 IP」：当前 IP 不在 ALLOW_IP，回滚 ALLOW_IP 或将当前 IP 加入白名单
- 提示「在限制的时段登录」：调整 ALLOW_DATETIME 至允许区间
- LISTEN_ADDR 改错导致无法连接：通过本地控制台改回 dm.ini 并重启实例

## 输出格式
```json
{
  "skill": "db-dm-ip-restrict",
  "instance": "<instance_host>:<instance_port>",
  "allow_ip": ["192.168.10.*","127.0.0.1"],
  "allow_datetime": "MON 08:00:00 - FRI 18:00:00",
  "listen_addr": "192.168.10.10",
  "remote_sysdba_disabled": true,
  "rollback": "ALTER USER ... LIMIT ALLOW_IP NULL / SP_SET_PARA_VALUE(2,'LISTEN_ADDR','<原值>')",
  "status": "success"
}
```
