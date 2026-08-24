# db-kingbase-account-manage

## 能力简介

Kingbase账号生命周期管理技能。创建账号、合规密码重置、账号锁定/解锁、账号回收，全部可逆可回滚。

## 适用场景

- 新业务账号开通；密码合规轮换；闲置/风险账号锁定

## 触发话术

- "新业务账号开通"
- "密码合规轮换"
- "闲置/风险账号锁定"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-account-manage",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 不赋予SUPERUSER/BYPASSRLS等高危权限；不处理超级管理员账号（须走变更工单）；回收(DROP ROLE)前必须二次确认并保存权限快照

## 禁用场景

- 不赋予SUPERUSER/BYPASSRLS等高危权限；不处理超级管理员账号（须走变更工单）；回收(DROP ROLE)前必须二次确认并保存权限快照

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
