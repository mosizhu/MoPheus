# db-kingbase-user-password-reset 使用说明

## 能力简介
对普通账号执行合规的密码重置（ALTER ROLE ... PASSWORD），强制校验密码复杂度与过期策略，操作全程留痕。超级管理员重置不在本技能范围。

## 适用场景
- 普通账号密码过期重置
- 普通账号密码遗忘重置
- 周期性密码轮换（普通账号）

## 触发话术
- “把 u_app 的密码重置一下”
- “这个普通账号密码过期了，帮我换个新密码”
- “按策略给应用账号设个新密码”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| username | string | 是 | 无 | 待重置密码的普通账号名 |
| new_password | string | 是 | 无 | 新密码（须满足密码策略复杂度） |

## 输出示例
```json
{
  "skill": "db-kingbase-user-password-reset",
  "username": "u_app",
  "result": "password reset ok",
  "complexity_check": "passed",
  "safe": true
}
```

## 安全边界
- 禁止重置超级管理员（rolsuper = true）账号。
- 不修改账号权限、不锁定/解锁账号。
- 新密码须通过实例密码策略校验，禁止明文弱口令。
- 操作全程留痕，记录操作人/时间/账号（不记录明文密码）。

## 禁用场景
- 不重置超级管理员账号（须走变更工单）
- 不修改账号权限
- 不锁定或解锁账号
- 不使用明文弱口令绕过密码策略

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
