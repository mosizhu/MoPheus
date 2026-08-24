# db-dm-version-check

## 能力简介
达梦数据库只读版本校验技能。核心能力：查询数据库版本、构建号(BANNER)、实例状态(STATUS)、实例角色(primary/standby/normal)与兼容模式COMPATIBLE_MODE，并解析产品版本位与构建日期，输出结构化版本信息。适用场景：交付前版本核对、去O迁移前基线确认、补丁与构建号比对、跨节点版本一致性巡检。禁用场景：不修改任何配置参数、不启停实例、不执行版本升级，自包含、仅只读查询。

## 适用场景
- 交付前版本与构建号核对
- 去O迁移前基线确认（确认 COMPATIBLE_MODE=3）
- 补丁/构建号比对与版本一致性巡检
- 跨节点（主备/DSC/MPP）版本是否一致的快速核对

## 触发话术
- "查一下这个达梦实例的版本和构建号"
- "确认下兼容模式是不是 Oracle（COMPATIBLE_MODE=3）"
- "核对主备节点的版本是否一致"
- "去O迁移前先帮我看看达梦版本基线"

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 | - | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-version-check",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": {
    "banner": "DM Database Server 64 V8.1.3.162-Build(2024.07.15)",
    "instance_status": "OPEN",
    "instance_role": "primary",
    "compatible_mode": "3",
    "compatible_target": "Oracle",
    "database_role": "PRIMARY",
    "arch_mode": "Y",
    "consistency": "一致"
  }
}
```

## 安全边界
只读安全（query）：仅执行 SELECT 与系统函数读取（V$VERSION / V$INSTANCE / V$DM_INI / V$DATABASE 等），不修改任何数据、配置与实例状态，对业务无影响。

## 禁用场景
不修改任何配置参数、不启停实例、不执行版本升级操作。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
