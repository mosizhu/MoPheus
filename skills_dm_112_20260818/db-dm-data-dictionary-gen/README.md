# db-dm-data-dictionary-gen

## 能力简介
达梦数据字典自动生成与评审技能。核心能力：基于DBA_TAB_COLUMNS/DBA_CONSTRAINTS/DBA_INDEXES/DBA_CONS_COLUMNS等元数据，自动生成或评审指定库/表的数据字典，涵盖字段含义、数据类型、约束、默认值、索引与主外键关系，并标注潜在问题。适用场景：接手存量库梳理字段含义、编写数据字典文档、上线前元数据评审。禁用场景：不执行写操作、不修改表结构、不导出业务数据行。

## 适用场景
接手存量库梳理字段含义、编写数据字典文档、上线前元数据评审。

## 触发话术
- 「请对达梦实例执行达梦数据字典自动生成与评审技能。核心能力：基于DBA_TAB」
- 「帮我做达梦数据字典自动生成与评审技能。核心能力：基于DBA_TAB，实例地址 host:port」
- 「db-dm-data-dictionary-gen：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-data-dictionary-gen",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不执行写操作、不修改表结构、不导出业务数据行。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
