# db-kingbase-extension-manage

## 能力简介
Kingbase扩展插件管理技能。核心能力：扩展安装/卸载/升级、扩展依赖检查、扩展版本管理、扩展使用情况查询。适用场景：扩展插件全生命周期管理、扩展兼容性检查、扩展升级评估。禁用场景：不卸载已被其他对象依赖的扩展。

## 适用场景
- 安装/卸载/升级 Kingbase 扩展插件
- 检查扩展依赖、版本兼容性与使用情况
- 评估 shared_preload_libraries 等预加载库配置

## 触发话术
- "安装 sys_stat_statements 扩展"
- "查看当前安装了哪些扩展和可用扩展"
- "卸载某个不再使用的扩展"
- "检查扩展依赖，避免误删被依赖的扩展"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|-------|------|-----|-------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| extension_name | string | 否 | - | 扩展名（可选） |

## 输出示例
```
扩展查询结果：
  - 已安装: sys_stat_statements(v1.0), sys_trgm(v1.4)
  - 可用未装: pgcrypto, btree_gin
  - 评估: pg_trgm 可升级至 1.5
```

## 安全边界
- 本技能为可控轻量变更（safe_level=modify），支持 CREATE/DROP/ALTER EXTENSION
- 需预加载的扩展（如 sys_audit）修改 shared_preload_libraries 后须重启，仅提供方案
- 所有变更须可追溯、可回滚

## 禁用场景
- 不强制删除被其他对象依赖的扩展（DROP ... CASCADE 需人工确认）
- 不修改需重启生效的全局预加载库配置（仅评估）
- 不执行实例启停、版本升级等运维操作

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time；重写被复制槽模板污染的「触发话术/输出示例/安全边界/禁用场景」等模块、补本模块。
