---


name: "db-dm-sharding-migration"
description: "达梦单节点到MPP集群迁移方案设计技能（只读方案）。核心能力：设计从单节点到达梦MPP分布式集群的分批迁移方案，覆盖全量数据导出导入、增量同步、双写过渡、灰度切换、数据校验与回滚预案。适用场景：已完成MPP分片设计、需将存量单节点数据平滑迁移到MPP集群、灰度割接规划。禁用场景：仅产出迁移方案与步骤草案，不连接数据库执行任何数据搬迁/同步/双写配置。"
version: "v1.0.0"
tags: db-query
params:
  - name: "src_instance"
    type: "string"
    required: true
    default: ""
    desc: "源单节点实例地址（host:port）"
  - name: "dst_instance"
    type: "string"
    required: true
    default: ""
    desc: "目标MPP集群入口地址（host:port）"
  - name: "table_name"
    type: "string"
    required: true
    default: ""
    desc: "待迁移的表名（可含schema）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 单节点到MPP集群迁移方案设计

设计从达梦单节点到MPP分布式集群的分批迁移方案，覆盖全量导出导入、增量同步、双写过渡、灰度切换、数据校验与回滚预案。

## 核心能力
- 迁移评估：源表数据量、增量速率、无主键表识别、外键依赖
- 分批迁移路线：全量→增量→双写→校验→灰度→切换
- 增量同步方案（达梦逻辑日志/CDC）
- 数据校验方案（行数比对、校验和、关键字段抽样）
- MPP分片路由迁移策略（数据重分布）
- 回滚预案与停写窗口评估

## 适用场景
- 已完成MPP分片设计，需将存量单节点数据迁移到MPP集群
- 灰度割接规划、迁移批次与停写窗口评估
- 单节点到分布式架构演进

## 禁用场景
- 不连接数据库执行任何数据搬迁/同步/双写配置
- 实际数据同步与割接由DBA按方案执行
- 分片键与分片策略设计由分片设计专项技能负责
- 不执行任何写操作

## 推理框架

```text
[用户请求: 单节点→MPP迁移]
    |
    +-- 迁移评估 --> 数据量/增量速率/主键/外键/大字段
    |
    +-- 增量方案?
    |     +-- 逻辑日志 --> 达梦逻辑日志CDC捕获增量
    |     +-- 归档日志 --> 基于归档日志解析增量
    |     +-- 触发器 --> 源库触发器记录变更（性能影响大）
    |
    +-- 迁移路线?
    |     +-- 全量导出导入 --> dmfldr/dexp-dimp批量迁移
    |     +-- 分批迁移 --> 按分片键范围分批导出
    |     +-- 在线迁移 --> 全量+增量追平+双写
    |
    +-- 分片路由?
    |     +-- 导入时分布 --> dmfldr导入时按HASH自动分布
    |     +-- 导入后重分布 --> 先导入单节点再执行重分布
    |
    +-- 校验? --> 行数/校验和/分布均匀性
    |
    +-- 回滚? --> 双写期间可回滚到源库
    |
    +-- 输出: 迁移方案 + 校验SQL + 回滚步骤
```

## 步骤1：迁移评估

```sql
-- ========== 源表基本信息 ==========
-- 表行数与大小
SELECT
    TABLESPACE_NAME,
    TABLE_NAME,
    NUM_ROWS,
    BLOCKS * 8 / 1024 AS SIZE_MB
  FROM USER_TABLES
 WHERE TABLE_NAME = 'YOURTABLE';

-- 精确行数
SELECT COUNT(*) AS TOTAL_ROWS FROM YOURTABLE;

-- ========== 主键检查 ==========
SELECT
    i.INDEX_NAME,
    i.INDEX_TYPE,
    c.COLUMN_NAME,
    c.COLUMN_POSITION
  FROM USER_INDEXES i
  JOIN USER_IND_COLUMNS c ON i.INDEX_NAME = c.INDEX_NAME
 WHERE i.TABLE_NAME = 'YOURTABLE'
   AND i.UNIQUENESS = 'UNIQUE'
 ORDER BY c.COLUMN_POSITION;

-- ========== 增量速率评估 ==========
-- 检查归档日志生成速率（间接评估增量速率）
SELECT
    TO_CHAR(COMPLETION_TIME, 'YYYY-MM-DD HH24') AS arch_hour,
    COUNT(*) AS log_count,
    SUM(BLOCKS * BLOCK_SIZE)/1024/1024 AS log_size_mb
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 7  -- 最近7天
 GROUP BY TO_CHAR(COMPLETION_TIME, 'YYYY-MM-DD HH24')
 ORDER BY arch_hour DESC
 FETCH FIRST 24 ROWS ONLY;

-- ========== 大字段检查 ==========
SELECT
    COLUMN_NAME,
    DATA_TYPE,
    DATA_LENGTH,
    CASE
        WHEN DATA_TYPE IN ('BLOB','CLOB','TEXT','IMAGE','LONGVARCHAR','LONGVARBINARY')
        THEN 'LOB (大字段)'
        ELSE '' END AS field_note
  FROM USER_TAB_COLUMNS
 WHERE TABLE_NAME = 'YOURTABLE'
   AND DATA_TYPE IN ('BLOB','CLOB','TEXT','IMAGE','LONGVARCHAR','LONGVARBINARY');

-- ========== 外键依赖检查 ==========
SELECT
    a.CONSTRAINT_NAME AS fk_name,
    a.TABLE_NAME AS child_table,
    a.R_CONSTRAINT_NAME AS referenced_constraint,
    c.TABLE_NAME AS parent_table
  FROM USER_CONSTRAINTS a
  JOIN USER_CONSTRAINTS c ON a.R_CONSTRAINT_NAME = c.CONSTRAINT_NAME
 WHERE a.CONSTRAINT_TYPE = 'R'
   AND (a.TABLE_NAME = 'YOURTABLE' OR c.TABLE_NAME = 'YOURTABLE');
```

## 步骤2：全量数据导出导入方案

```bash
# ============================================================
# 全量导出导入方案（按分片键分批）
# ============================================================

# 方案A: dexp/dimp逻辑导出导入
# 步骤1: 在源库导出（按分片键范围分批导出）
# dexp USERID=SYSDBA/SYSDBA@192.168.1.10:5236 FILE=shard0.dmp TABLES=YOURTABLE QUERY=\"WHERE user_id >= 0 AND user_id < 1000000\" LOG=shard0_exp.log
# dexp USERID=SYSDBA/SYSDBA@192.168.1.10:5236 FILE=shard1.dmp TABLES=YOURTABLE QUERY=\"WHERE user_id >= 1000000 AND user_id < 2000000\" LOG=shard1_exp.log

# 步骤2: 在MPP集群导入
# dimp USERID=SYSDBA/SYSDBA@192.168.10.10:5236 FILE=shard0.dmp TABLES=YOURTABLE LOG=shard0_imp.log
# dimp USERID=SYSDBA/SYSDBA@192.168.10.10:5236 FILE=shard1.dmp TABLES=YOURTABLE LOG=shard1_imp.log

# 方案B: dmfldr快速装载（大表推荐）
# 步骤1: 在源库导出为文本文件
# dmfldr USERID=SYSDBA/SYSDBA@192.168.1.10:5236 TABLE=YOURTABLE MODE=OUT FILE=shard0.txt QUERY=\"WHERE user_id >= 0 AND user_id < 1000000\"

# 步骤2: 在MPP集群导入（自动按HASH分布）
# dmfldr USERID=SYSDBA/SYSDBA@192.168.10.10:5236 TABLE=YOURTABLE MODE=IN FILE=shard0.txt DIRECT=TRUE

# 方案C: INSERT...SELECT跨实例（小表快速迁移）
# 在MPP集群上执行（需配置DBLINK到源库）
# CREATE DBLINK source_link CONNECT TO SYSDBA IDENTIFIED BY SYSDBA USING '192.168.1.10:5236';
# INSERT INTO YOURTABLE SELECT * FROM YOURTABLE@source_link;
-- 回滚: DROP DBLINK source_link;

# 全量导出注意事项:
-- 1. 记录导出开始时的SCN: SELECT CURRENT_SCN FROM V$DATABASE;
-- 2. 按分片键范围分批导出，避免单文件过大
-- 3. 大表使用dmfldr（DIRECT模式），性能优于dexp/dimp
-- 4. 目标表先创建好（含分片定义），再导入数据
-- 5. 导入前禁用索引/约束，导入后重建
```

## 步骤3：增量同步方案

```sql
-- ============================================================
-- 增量同步方案（达梦逻辑日志CDC）
-- ============================================================

-- 步骤1: 在源库启用逻辑日志
-- 检查逻辑日志是否已启用
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('RLOG_APPEND_LOGIC','RLOG_IGNORE_TABLE_SET');

-- 启用逻辑日志（需重启实例）
-- 回滚: SP_SET_PARA_VALUE(1, 'RLOG_APPEND_LOGIC', 0);
-- SP_SET_PARA_VALUE(1, 'RLOG_APPEND_LOGIC', 1);  -- 1=记录逻辑日志
-- SP_SET_PARA_VALUE(1, 'RLOG_IGNORE_TABLE_SET', 0);  -- 0=所有表都记录

-- 步骤2: 使用DMHS（达梦数据同步软件）或自定义CDC程序捕获增量
-- DMHS配置参考:
-- - 源端: 捕获逻辑日志变更（INSERT/UPDATE/DELETE）
-- - 目标端: 将变更应用到MPP集群（按分片键路由）

-- 增量同步流程:
-- 1. 全量导出完成后，记录export_start_scn
-- 2. 从export_start_scn开始读取逻辑日志
-- 3. 解析变更记录，按分片键路由到对应EP节点
-- 4. 在MPP集群各节点应用变更
-- 5. 持续追赶直到源库与MPP延迟<1秒

-- 增量同步注意事项:
-- 1. 逻辑日志需在迁移前启用（需重启实例）
-- 2. DMHS需额外部署同步服务
-- 3. 大事务可能导致增量同步延迟
-- 4. DDL变更（ALTER TABLE等）需特殊处理
```

## 步骤4：双写过渡与灰度切换

```text
双写过渡策略:

  方案1: 应用层双写（推荐）
    阶段1: 应用同时写源库和MPP集群（以源库为主）
    阶段2: 增量同步追平源库与MPP差异
    阶段3: 数据校验通过后，灰度切读到MPP
    阶段4: 确认稳定后，停止写源库，全量切到MPP

    优点: 可独立回滚，双写失败不影响源库
    缺点: 需修改应用代码（双写逻辑）

  方案2: CDC+回放
    阶段1: 应用仅写源库
    阶段2: CDC捕获变更并回放到MPP集群
    阶段3: 追平后校验，灰度切读
    阶段4: 停写源库，切换到MPP

    优点: 应用无需修改
    缺点: CDC同步存在延迟，切换时需等待追平

灰度切读流程:
  阶段1: 10%读流量切到MPP集群（观察查询正确性与性能）
  阶段2: 50%读流量切到MPP集群
  阶段3: 100%读流量切到MPP集群
  阶段4: 停写源库，MPP集群接管读写
  阶段5: 确认稳定后下线源库

停写窗口评估:
  - 最终增量追平: 15-30分钟
  - 数据校验: 30-60分钟
  - 流量切换: 15-30分钟
  - 预留buffer: 30-60分钟
  总计: 1.5-3小时
```

## 步骤5：数据校验

```sql
-- ========== 数据校验方案 ==========

-- 校验1: 行数比对
-- 源库
SELECT COUNT(*) AS source_count FROM YOURTABLE;
-- MPP集群
-- SELECT COUNT(*) AS mpp_count FROM YOURTABLE;
-- 预期: source_count = mpp_count

-- 校验2: 分片键分布比对
-- 源库
SELECT
    MOD(user_id, 8) AS shard_bucket,
    COUNT(*) AS row_count
  FROM YOURTABLE
 GROUP BY MOD(user_id, 8)
 ORDER BY shard_bucket;
-- MPP集群执行相同查询，各bucket行数应一致

-- 校验3: 校验和比对
-- 源库
SELECT
    COUNT(*) AS total_rows,
    SUM(DBMS_UTILITY.GET_HASH_VALUE(
        TO_CHAR(id) || '|' || TO_CHAR(user_id) || '|' ||
        TO_CHAR(create_time, 'YYYY-MM-DD HH24:MI:SS'),
        0, 999999999
    )) AS checksum
  FROM YOURTABLE;
-- MPP集群执行相同查询，checksum应一致

-- 校验4: 关键字段抽样
-- 随机抽取100条记录逐行比对
SELECT
    id, user_id, create_time, amount,
    DBMS_UTILITY.GET_HASH_VALUE(
        TO_CHAR(id) || '|' || TO_CHAR(user_id), 0, 999999999
    ) AS row_checksum
  FROM YOURTABLE
 ORDER BY DBMS_RANDOM.VALUE
 FETCH FIRST 100 ROWS ONLY;
-- 在MPP集群执行相同查询，比对每行row_checksum

-- 校验5: 索引一致性
SELECT
    INDEX_NAME, INDEX_TYPE, UNIQUENESS, STATUS
  FROM USER_INDEXES
 WHERE TABLE_NAME = 'YOURTABLE';
-- 源库和MPP集群的索引定义应一致

-- 校验6: MPP分布均匀性
-- 检查数据在各EP节点的分布是否均匀
-- SELECT EP_NAME, COUNT(*) FROM YOURTABLE GROUP BY EP_NAME;
-- 各EP节点行数差异应<10%
```

## 步骤6：回滚预案

```text
回滚触发条件:
  - 数据校验不一致率 > 0.01%
  - MPP集群查询错误率 > 1%
  - 业务关键指标异常
  - 增量同步延迟持续>30秒无法追平

回滚步骤:

  灰度切读阶段回滚（可逆）:
    1. 读流量切回源库（应用配置热切换）
    2. 保持双写状态（源库继续接收写入）
    3. 排查MPP集群问题
    4. 修复后重新校验并灰度切读

  停写切换阶段回滚（需停写窗口）:
    1. 停止MPP集群写入
    2. 应用全部切回源库读写
    3. CDC/DMHS停止同步
    4. MPP集群数据保留供排查
    5. 修复后需重新执行全量+增量同步

  完全回滚:
    1. 应用全部切回源库
    2. 停止双写，源库恢复单写
    3. 禁用逻辑日志: SP_SET_PARA_VALUE(1, 'RLOG_APPEND_LOGIC', 0);
    4. 停止DMHS同步服务
    5. MPP集群可保留或清理（视业务需求）

  回滚验证:
    1. 确认源库读写正常
    2. 确认应用连接源库
    3. 确认无数据丢失
    4. 确认增量同步已停止
```

## 迁移时间线评估

```text
迁移阶段时间估算:
  阶段1 准备: 1-2天（MPP建表、启用逻辑日志、网络打通）
  阶段2 全量导出导入: 视数据量而定（100GB约4-8小时）
  阶段3 增量追平: 视增量速率而定（通常1-4小时）
  阶段4 双写观察: 3-7天（观察稳定性和数据一致性）
  阶段5 灰度切读: 3-5天（10%→50%→100%）
  阶段6 停写切换: 1天（停写窗口1.5-3小时）
  总计: 约2-3周

注意事项:
  - 大表全量导出建议在业务低峰期执行
  - 增量同步程序需提前部署并测试
  - 灰度切读期间需密切监控应用错误率
  - 停写窗口需提前申请并通知业务方
```
