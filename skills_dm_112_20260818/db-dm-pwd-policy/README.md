# db-dm-pwd-policy

## 能力简介
达梦 DM8 口令策略检查与配置技能（轻量可回滚变更）。核心能力：查询并配置系统口令策略 PWD_POLICY 位掩码（1禁止同名 / 2长度≥9 / 4大写 / 8数字 / 16特殊字符），结合账号级 PASSWORD_LIFE_TIME / FAILED_LOGIN_ATTEMPS / PASSWORD_LOCK_TIME / IDLE_TIME 限制实现口令复杂度、有效期与失败锁定合规，对齐等保身份鉴别条款。适用场景：等保2.0三级身份鉴别预检、口令复杂度整改、口令定期更换与失败锁定配置。禁用场景：不删除账号、不修改表结构、不赋予高权限；变更仅影响新密码与新建账号及受限 LIMIT；不影响 SYS / SYSSSO / SYSAUDITOR。

## 适用场景
等保2.0 三级身份鉴别预检与整改；口令复杂度策略配置；口令定期更换与失败锁定配置。

## 触发话术
- 「请对达梦实例检查并配置口令策略 PWD_POLICY 与失败锁定，实例地址 host:port」
- 「帮我做达梦口令复杂度与定期更换合规整改，要求可回滚」
- 「db-dm-pwd-policy：达梦 PWD_POLICY 位掩码与账号口令限制配置」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-pwd-policy",
  "instance": "192.168.10.10:5236",
  "pwd_policy_before": 2,
  "pwd_policy_after": 31,
  "user_limit": { "PASSWORD_LIFE_TIME": 90, "FAILED_LOGIN_ATTEMPS": 5, "PASSWORD_LOCK_TIME": 30 },
  "rollback": "SP_SET_PARA_VALUE(1,'PWD_POLICY',2) / ALTER USER ... LIMIT ... DEFAULT",
  "status": "success"
}
```

## 安全边界
仅调整 PWD_POLICY 与账号口令过期 / 失败锁定 LIMIT，均为轻量可逆配置；不删除账号、不修改表结构、不赋予高权限；不影响 SYS / SYSSSO / SYSAUDITOR。

## 禁用场景
不删除账号、不修改表结构、不赋予高权限；变更仅影响新密码与新建账号及受限 LIMIT；不影响 SYS / SYSSSO / SYSAUDITOR 系统账号。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-modify，safe_level: modify）
