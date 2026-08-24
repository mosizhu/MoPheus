# Kingbase高级特性查询

## 能力简介
本技能用于查询Kingbase高级特性用法与参考。支持窗口函数、CTE递归查询、JSON/JSONB操作、分区表管理、角色管理、扩展插件查询，帮助用户充分利用Kingbase高级功能。

## 适用场景
- 查询Kingbase高级特性用法与示例
- 检查特性版本兼容性
- 获取高级SQL写法参考
- 角色管理与扩展插件评估

## 触发话术
- "查询Kingbase窗口函数的用法"
- "给我一些CTE递归查询的示例"
- "查看JSONB操作的语法参考"
- "查看当前安装了哪些扩展插件"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| feature_type | string | 否 | | 特性类型：window/cte/json/partition/role |

## 输出示例
```
高级特性查询结果：
  - 窗口函数示例:
    ROW_NUMBER() OVER (PARTITION BY category ORDER BY value DESC)
    RANK() OVER (ORDER BY score DESC)
    LAG(amount, 1) OVER (ORDER BY date)

  - 已安装扩展:
    sys_stat_statements: v1.0
    plpgsql: v1.0

  - 分区表列表:
    orders → 12个分区（按月分区）
    logs → 6个分区（按周分区）
```

## 安全边界
- 本技能安全等级为 query，以查询和用法参考为主
- 高级特性DDL仅提供示例，不自动执行
- 不创建角色、不安装扩展（仅查询与评估）
- 所有操作可追溯、可审计

## 禁用场景
- 不执行实际DDL创建（仅提供示例）
- 不创建角色、不修改角色权限（仅查询）
- 不执行版本升级
- 不自动安装扩展插件（仅评估）

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time；移除真实 CREATE ROLE/GRANT/DROP ROLE 执行段改为纯查询、删除跨 Skill「调用」依赖指引、统一 safe_level=query、补本模块。
