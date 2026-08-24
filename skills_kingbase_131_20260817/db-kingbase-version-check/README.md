# db-kingbase-version-check 使用说明

## 能力简介
以只读方式查询 Kingbase 实例的版本号、兼容模式（Oracle/PG）、编译信息与补丁级别、企业版/标准版标识，用于版本确认与升级前核对。本技能不修改任何数据或配置。

## 适用场景
- 日常运维确认 Kingbase 版本号与兼容模式
- 升级前版本核对、补丁级别核验
- 跨大版本（V8R6↔V9）兼容性评估前置信息收集

## 触发话术
- “查一下这个 Kingbase 实例的版本”
- “确认下数据库的兼容模式是 Oracle 还是 PG”
- “升级前帮我核对当前版本与补丁级别”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| database_name | string | 否 | 空 | 数据库名称（可选） |

## 输出示例
```json
{
  "skill": "db-kingbase-version-check",
  "instance": "192.168.1.10:54321",
  "version": "V009R001C001B0024",
  "compatible_mode": "Oracle",
  "server_version_num": 120000,
  "edition": "企业版",
  "safe": true
}
```

## 安全边界
- 仅执行只读查询，不执行 ALTER SYSTEM、不修改 kingbase.conf。
- 不执行版本升级、补丁安装、实例启停。
- 不收集业务数据，仅读取实例元数据。

## 禁用场景
- 不执行版本升级或数据迁移操作
- 不修改任何配置参数
- 不启停实例（sys_ctl start/stop/restart）

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
