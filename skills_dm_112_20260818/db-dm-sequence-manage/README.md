# db-dm-sequence-manage

## 能力简介
达梦序列管理技能。核心能力：CREATE SEQUENCE 创建序列、ALTER SEQUENCE 调整步长/缓存(MINVALUE/MAXVALUE/CYCLE/CACHE)、当前值与下一值查询(CURRVAL/NEXTVAL)、轻量变更(可回滚 DROP SEQUENCE)。适用场景：主键自增生成、分布式 ID 发号、批量导入序号、多表统一序号。禁用场景：不修改业务表数据、不修改序列所属表结构、不使用 NOCACHE 承载大并发、不赋予 SYSDBA 等高危权限、不执行 DROP 业务对象。

## 适用场景
- 主键/唯一键自增生成
- 分布式或批量导入的统一序号发号
- 多表共享序号域
- 替代应用层 UUID、降低冲突

## 触发话术
- 「用 db-dm-sequence-manage 建一个自增序列给订单表主键用」
- 「达梦序列 CACHE 怎么设？帮我评估并发场景」
- 「db-dm-sequence-manage：调整一下现有序列的步长和缓存」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-sequence-manage",
  "instance": "<instance_host>:<instance_port>",
  "action": "create_sequence",
  "status": "ok",
  "result": {
    "sequence_name": "<schema>.<seq_name>",
    "start_with": 1,
    "increment_by": 1,
    "cache": 100,
    "cycle": "NOCYCLE",
    "rollback_sql": "DROP SEQUENCE <schema>.<seq_name>;"
  }
}
```

## 安全边界
安全等级 modify，仅 CREATE/ALTER SEQUENCE 等轻量变更；禁止修改业务表数据/结构、禁止 DROP 业务对象、禁止授予 SYSDBA/DBA 等高危权限；任何变更均提供可回滚 DROP SEQUENCE 方案。

## 禁用场景
不修改业务表数据、不修改序列所属表结构、不使用 NOCACHE 承载大并发、不赋予 SYSDBA 等高危权限、不执行 DROP 业务对象。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
