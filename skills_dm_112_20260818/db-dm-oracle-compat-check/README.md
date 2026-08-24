# db-dm-oracle-compat-check

## 能力简介
达梦去O(Oracle)兼容性检查技能（只读）。核心能力：核查COMPATIBLE_MODE是否置为Oracle(3)、PL/SQL存储过程/函数/包/触发器、序列、分区表、闪回、物化视图、同义词、DBLINK等Oracle对象兼容能力，比对系统函数与SQL语法差异（NVL/SYSDATE/DECODE/ROWNUM/CONNECT BY/MERGE等），核查字符集，输出兼容矩阵与迁移风险等级。适用场景：去Oracle国产化替代前的兼容性评估、PL/SQL对象盘点、迁移改造量评估、去O可行性(Go/No-Go)判断。禁用场景：不执行结构迁移与数据搬迁、不修改源库或目标库任何配置、不启停实例、不破坏业务数据，自包含、仅只读查询。

## 适用场景
- 去 Oracle 国产化替代前的兼容性评估
- PL/SQL 存储过程/函数/包/触发器对象盘点
- 迁移改造量（人天）评估与 Go/No-Go 判断
- 源 Oracle 专有特性（DBLINK/专有包/ROWID）差异排查

## 触发话术
- "帮我评估一下这个达梦去 Oracle 的兼容性"
- "盘点下库里有多少存储过程和包要改造"
- "查下分区表、物化视图、闪回这些达梦支不支持"
- "去O迁移前先给我一份兼容性矩阵和风险等级"

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 | - | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-oracle-compat-check",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": {
    "compatible_mode": "3",
    "charset": "1",
    "object_summary": {
      "auto_compat": 120,
      "light_modify": 35,
      "medium_modify": 18,
      "heavy_modify": 4
    },
    "risk_level": "中",
    "go_no_go": "需评估"
  }
}
```

## 安全边界
只读安全（query）：仅执行 SELECT 与系统函数读取（V$DM_INI / USER_OBJECTS / USER_SEQUENCES / USER_PART_TABLES / DBA_DB_LINKS 等），不修改任何数据、配置与实例状态，对业务零影响。

## 禁用场景
不执行结构迁移与数据搬迁、不修改源库或目标库任何配置、不启停实例、不破坏业务数据。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
