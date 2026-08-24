# MySQL 多源复制搭建方案生成 说明文档

## 能力简介
基于多源复制（multi-source replication）机制，将多个主库的数据经独立复制通道（CHANNEL）聚合到单个从库，生成各通道的复制账号创建、CHANGE REPLICATION SOURCE ... FOR CHANNEL、START REPLICA FOR CHANNEL 等标准化命令序列，并给出多源聚合的库表冲突规避要点。轻量化、通用化、自包含，仅产出方案与命令，不直接执行。

## 适用场景
- 将多个分片、多业务库或多租户主库汇聚到统一从库，做报表查询或数据汇聚。
- 选择多源复制拓扑并生成标准化部署命令。
- 产出可审计、可回退的多通道复制部署步骤。

## 触发话术
- "帮我把两个 MySQL 主库的数据汇聚到一个从库"
- "生成多源复制（multi-source）的搭建命令"
- "多个主库怎么用通道（channel）复制到同一个从库做报表"
- "多源复制怎么配，要注意什么冲突"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| replica_host | string | 是 | | 汇聚从库地址（host:port） |
| source_list | string | 是 | | 主库地址列表，逗号分隔（如 10.0.1.1:3306,10.0.2.1:3306） |
| channel_prefix | string | 否 | src | 复制通道命名前缀（每个主库按序号生成通道名，如 src1/src2） |

## 输出示例
```
=== 多源复制搭建方案（汇聚从库 10.0.9.1:3306）===
前置检查：
  gtid_mode = ON（推荐）
  各主库 server_id 唯一且非 0
  binlog = ON
通道规划：src1 -> 10.0.1.1:3306，src2 -> 10.0.2.1:3306

[通道 src1]
  CHANGE REPLICATION SOURCE TO ... FOR CHANNEL 'src1';
  START REPLICA FOR CHANNEL 'src1';
[通道 src2]
  CHANGE REPLICATION SOURCE TO ... FOR CHANNEL 'src2';
  START REPLICA FOR CHANNEL 'src2';

冲突规避：各主库服务不同 schema；若同名库使用 REPLICATE_REWRITE_DB 重映射
回退：STOP REPLICA FOR CHANNEL 'src1'; RESET REPLICA FOR CHANNEL 'src1';
```

## 安全边界
- 本技能安全等级为 query，仅生成方案与命令，不执行任何复制搭建、不创建真实账号、不启动复制线程。
- 不修改线上实例配置（不执行 SET / SET PERSIST / my.cnf 写入）。
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用。

## 禁用场景
- 不实际执行复制搭建、不创建真实复制账号、不启动复制线程。
- 不修改线上实例配置（含复制参数、server_id、GTID 开关等）。
- 不调用其他 Skill，仅按需手动触发，仅产出方案与命令步骤。

## 版本记录
- 2026-08-17 初版：新增多源复制搭建方案生成，补齐企业级复制架构中多源聚合能力空白（普通主从复制搭建由 db-mysql-replication-setup-plan 负责，本技能聚焦多通道聚合）。
