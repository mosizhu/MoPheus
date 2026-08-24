# MySQL 索引设计与创建 说明文档

## 能力简介
本技能依据查询模式设计联合/覆盖/函数/隐藏/降序索引并执行创建，是**索引创建的唯一 owner**；与 db-mysql-ddl-simple-modify 去重（结构类 DDL 归其负责）。变更可控、可逆、可回滚。

## 适用场景
- 为慢查询补齐缺失索引
- A/B 测试新索引（INVISIBLE 先行，验证后 VISIBLE）
- 优化联合索引列顺序、扩展为覆盖索引
- 为表达式查询建立函数索引

## 触发话术
- "这条慢查询该怎么建索引"
- "帮我设计一个覆盖索引消除回表"
- "想先用不可见索引测一下效果"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| table_name | string | 是 | | 目标表名（建议 schema.table） |
| query_pattern | string | 是 | | 典型查询模式或 SQL，用于索引设计依据 |

## 输出示例
```
推荐索引：ALTER TABLE shop.orders ADD INDEX idx_user_status (user_id, status), ALGORITHM=INPLACE, LOCK=NONE;
依据：WHERE user_id=? AND status=? 高频查询，复合索引覆盖等值条件
算法：表 <1GB 用 INPLACE；大表建议 pt-osc/gh-ost
回滚：ALTER TABLE shop.orders DROP INDEX idx_user_status;
验证：EXPLAIN 原查询确认命中 idx_user_status
```

## 安全边界
- 安全等级为 modify（可控轻量变更），内置变更前检查清单与回滚方案。
- 不删除业务关键索引、不执行数据销毁；低峰期执行、可留痕、可回滚。

## 禁用场景
- 不删除业务关键索引（删除须单独评估与双重确认）
- 不执行数据销毁、不重建全表
- 大表在线 DDL 不在此技能执行：大表加索引仅产出方案，交由 db-mysql-online-ddl-plan 技能负责，本技能不直接 ALTER 大表
- 不调用其它 Skill；结构类 DDL 请使用 db-mysql-ddl-simple-modify

## 版本记录
- v1.0.0（2026-07-24）：新建。索引创建唯一 owner，与 db-mysql-ddl-simple-modify 去重。
