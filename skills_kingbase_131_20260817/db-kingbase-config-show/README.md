# db-kingbase-config-show 使用说明

## 能力简介
以只读方式查看 Kingbase 运行参数当前值、默认值、可修改上下文（context）、参数来源（source）与待重启生效项，用于配置核对与基线比对。本技能不修改任何配置。

## 适用场景
- 定期核对关键参数配置是否符合基线
- 比对运行态参数与 kingbase.conf 文件态差异
- 排查“已改文件但需重启才生效”的待重启项

## 触发话术
- “列出数据库的 shared_buffers / max_connections 当前值”
- “哪些参数改了但还没重启生效”
- “帮我比对一下参数基线”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| param_filter | string | 否 | 空 | 参数名模糊匹配（如 shared_buffers） |

## 输出示例
```json
{
  "skill": "db-kingbase-config-show",
  "instance": "192.168.1.10:54321",
  "params": [
    {"name": "shared_buffers", "current": "8GB", "default": "128MB", "context": "postmaster", "pending_restart": false}
  ],
  "safe": true
}
```

## 安全边界
- 仅查询 sys_settings，不执行 ALTER SYSTEM、不修改 kingbase.conf。
- 不重启实例、不修改任何运行参数。
- 不展示口令等敏感参数明文。

## 禁用场景
- 不修改任何参数（ALTER SYSTEM / SET）
- 不修改 kingbase.conf 文件
- 不执行实例重启

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
