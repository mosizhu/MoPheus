# db-kingbase-hba-rule-manage
## 能力简介
轻量管理 KingbaseES 客户端访问控制文件 sys_hba.conf 的接入规则，按"连接类型/库/用户/来源/认证方法"五元组控制接入权限，落实等保"访问控制"的网络层收敛与强制加密认证，支持热重载、可回滚。

## 适用场景
- 限定运维/应用来源 IP 段，收敛暴露面。
- 强制 `scram-sha-256`/国密 `sm3` 加密认证。
- 阻断非法来源（reject 规则）。
- 等保"访问控制"网络接入条款落地。

## 触发话术
- "只允许 10 段应用服务器连数据库"
- "把运维 IP 加到白名单"
- "拒绝某个来源地址接入"
- "看看当前 hba 有哪些规则"
- "改完 hba 怎么生效"

## 入参说明
- instance_host（可选）：目标实例主机。
- db_name（可选）：目标数据库名。
- port（可选）：端口，默认 54321。
- rule_line（可选）：要追加的 hba 规则行。
- action（可选）：add / remove / list / reload。

## 输出示例
```
line | type | database | user_name | address     | auth_method
-----+------+----------+-----------+-------------+-------------
82   | host | appdb    | app_role  | 10.0.0.0/24 | scram-sha-256
83   | host | all      | all       | 0.0.0.0/0   | reject
已 sys_reload_conf() 生效。
```

## 安全边界
仅管理 sys_hba.conf 接入规则；不改 sys_kingbase.conf 主配置、不调三权分立、不碰 OS 防火墙；reload 不中断现有连接。

## 禁用场景
- 不修改主配置文件、不调整三权分立开关、不改 OS 层网络隔离。
- 回滚方式：编辑前对 sys_hba.conf 整文件做日期副本，出错即恢复副本并执行 sys_reload_conf()；上线前保留跳板机/本地放行规则防锁死。

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
