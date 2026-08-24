# MySQL 存量表结构重构方案设计 说明文档

## 能力简介
针对存量表设计重构方案，覆盖字段拆分/合并、类型变更、字段增减、在线 DDL 工具选型（pt-osc / gh-ost）与执行步骤草案，并评估重构对业务与复制的影响。仅产出重构方案与 DDL 草案，不连接数据库执行写操作。

## 适用场景
- 大表字段冗余治理、类型不精准导致存储浪费；
- 在线 DDL 工具选型咨询（pt-osc vs gh-ost）；
- 重构可行性评估。

## 触发话术
- "这张大表字段太多，帮我设计拆分方案"
- "把 INT 改成 BIGINT 用哪个在线 DDL 工具"
- "设计一下这张表的重构步骤和回滚"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| table_name | string | 是 | | 待重构的表名（可含 schema） |
| refactor_goal | string | 是 | | 重构目标，如字段拆分/合并/类型变更/加列/删列等 |

## 输出示例
```
=== 重构方案：order_db.t_order ===
目标：将 remark VARCHAR(2000) 拆分为独立 t_order_remark 表（垂直拆分）
收益：主表行宽下降 ~35%，热点查询提速
在线DDL：推荐 gh-ost（主库敏感、表约 1.2 亿行）
关键参数：--chunk-size=1000 --max-load=Threads_running=50
=== DDL 草案（建议，不执行） ===
CREATE TABLE t_order_remark (order_id BIGINT PK, remark TEXT) ENGINE=InnoDB;
=== 回滚 === 保留原表，中断 gh-ost 即可回退，不丢数据。
```

## 安全边界
- 安全等级 query：仅产出重构方案与 DDL 草案、在线 DDL 选型建议；
- 不连接数据库执行任何 ALTER 或在线 DDL，不修改表结构或数据。

## 禁用场景
- 不连接数据库执行任何 ALTER 或在线 DDL；
- 不执行数据订正、不触发实际表重建；
- 分库分表迁移方案由迁移专项技能负责。

## 版本记录
- v1.0.0（2026-07-24）：初始化出厂预置技能。
