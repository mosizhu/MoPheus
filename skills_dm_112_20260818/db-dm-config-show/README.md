# db-dm-config-show

## 能力简介
达梦关键参数当前值对照默认值/基线值的只读查询技能。核心能力：通过 SF_GET_PARA_VALUE(1/2,'PARAM') 与 V$PARAMETER 列出 BUFFER、MAX_BUFFER、MAX_SESSIONS、MAX_OS_MEMORY、ARCH_INI、MAL_INI、UNDO_RETENTION、ENABLE_MONITOR 等关键参数当前值，并与默认值/建议基线对照展示。适用场景：实例配置巡检、参数基线核对、变更前配置快照、故障排查前的配置采集。禁用场景：不修改任何配置参数、不执行实例启停、不编辑 dm.ini 配置文件、不采集业务数据。

## 适用场景
实例配置巡检、参数基线核对、变更前配置快照采集、故障排查前快速收集关键参数。

## 触发话术
- 「帮我查看达梦实例的关键参数配置，对照默认值/基线」
- 「对 <host:port> 做一次参数巡检，列出 BUFFER/MAX_SESSIONS/ARCH_INI 等当前值」
- 「db-dm-config-show：查看/采集达梦配置参数」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-config-show",
  "instance": "192.168.1.10:5236",
  "status": "ok",
  "read_only": true,
  "params": [
    {"para": "BUFFER", "cur_value": "1000", "default_value": "1000", "diff": "基线一致", "is_dynamic": 0},
    {"para": "MAX_SESSIONS", "cur_value": "100", "default_value": "100", "diff": "基线一致", "is_dynamic": 1}
  ],
  "summary": "关键参数与基线一致性：16/16 一致"
}
```

## 安全边界
只读安全（query）：仅执行 SELECT / SF_GET_PARA_VALUE 查询，不修改任何数据与配置，无业务影响。

## 禁用场景
不修改任何配置参数、不执行实例启停、不编辑 dm.ini 配置文件、不采集业务表数据。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
