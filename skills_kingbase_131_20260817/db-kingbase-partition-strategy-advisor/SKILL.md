---
name: db-kingbase-partition-strategy-advisor
description: "分区策略建议：在建表前据此设计 Kingbase 分区方案——选择 RANGE/LIST/HASH 分区键与粒度、预测数据倾斜、评估分区裁剪与本地/全局索引、规划未来 3 年扩容与冷热分离。适用场景：大表分区设计评审、分区键与粒度选型、数据倾斜/裁剪失效诊断、容量与归档规划。禁用场景：不执行建分区/ATTACH/DETACH、不改表结构、不迁移数据、不重建索引（运维操作见 partition-manage）。"
version: v1.0.0
tags:
  - "db-query"
params:
  - name: instance_host
    type: string
    description: "目标 Kingbase 实例主机"
    required: false
  - name: db_name
    type: string
    description: "目标数据库名"
    required: false
  - name: port
    type: int
    description: "端口，默认 54321"
    required: false
support_db: kingbase
safe_level: query
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 分区策略建议

> 本技能定位“设计期咨询”，输出分区键/粒度/索引/扩容方案；实际建分区、ATTACH/DETACH、归档等运维动作由 `partition-manage` 执行。

## 一、分区决策框架

```
数据量与增长 → 查询维度 → 选择分区类型 → 选定分区键 → 定粒度 → 索引策略 → 扩容/归档
   │              │             │              │           │         │
单表>1亿?      按时间/业务    RANGE/LIST/HASH  高基低倾斜   月/周    本地/全局   冷热分离
```

## 二、分区类型选型

| 类型 | 分区键 | 适用 | 反例 |
|------|--------|------|------|
| RANGE | 时间/数值区间 | 日志、订单、账单（时间范围查询） | 按随机 ID |
| LIST | 离散枚举 | 地区、租户、业务线 | 连续值 |
| HASH | 取模 | 均匀分布、无明显范围查询 | 需范围裁剪 |
| 子分区 | 组合 | 海量+多维（RANGE+HASH） | 小表过度设计 |

```sql
-- RANGE 按时间（最常用）
CREATE TABLE orders (
    order_id   BIGINT NOT NULL,
    tenant_id  INT    NOT NULL,
    order_date DATE   NOT NULL,
    amount     NUMERIC(12,2),
    PRIMARY KEY (order_id, order_date)   -- PK 必含分区键
) PARTITION BY RANGE (order_date);

-- LIST 按租户/地区
CREATE TABLE sales (
    id         BIGINT NOT NULL,
    region     VARCHAR(10) NOT NULL,
    PRIMARY KEY (id, region)
) PARTITION BY LIST (region);

-- HASH 均匀分布
CREATE TABLE events (
    id   BIGINT NOT NULL,
    PRIMARY KEY (id)
) PARTITION BY HASH (id);
```

## 三、分区键与粒度设计

| 维度 | 建议 | 理由 |
|------|------|------|
| 分区键 | 高频过滤列、基数适中 | 保证分区裁剪命中 |
| 粒度(RANGE) | 月（日志/订单） | 单分区 1000万~1亿行平衡 |
| 避免 | 低基/倾斜键 | 数据倾斜、热点分区 |
| 复合 | RANGE(月)+HASH(tenant) | 超大量多维 |
| DEFAULT | 必留兜底分区 | 防插入越界报错 |

```sql
-- 月度分区 + DEFAULT 兜底
CREATE TABLE orders_202601 PARTITION OF orders FOR VALUES FROM ('2026-01-01') TO ('2026-02-01');
CREATE TABLE orders_default  PARTITION OF orders DEFAULT;
```

## 四、数据倾斜与裁剪诊断

```sql
-- 各分区行数（判断是否倾斜）
SELECT child.relname AS partition,
       s.n_live_tup AS rows
FROM sys_inherits i
JOIN sys_class parent ON i.inhparent = parent.oid
JOIN sys_class child  ON i.inhrelid  = child.oid
LEFT JOIN sys_stat_user_tables s ON s.relid = child.oid
WHERE parent.relname = 'orders' ORDER BY rows DESC;

-- 验证分区裁剪（应只扫相关分区）
EXPLAIN (ANALYZE, COSTS OFF)
SELECT * FROM orders WHERE order_date BETWEEN '2026-01-01' AND '2026-01-31';
-- 若扫描全部分区：分区键未出现在 WHERE 或函数包裹了分区键
```

| 裁剪失效原因 | 修复 |
|-------------|------|
| WHERE 不含分区键 | 查询补分区键条件 |
| 分区键被函数包裹 | 改写避免 to_char(part_col) |
| 类型不匹配 | 保证比较类型一致 |

## 五、索引策略（本地 vs 全局）

| 策略 | Kingbase 表现 | 适用 |
|------|--------------|------|
| 本地索引（默认随分区） | ATTACH 自动建、维护轻 | 绝大多数场景 |
| 全局索引 | 跨分区单一索引 | 跨分区唯一/非分区键查询 |

```sql
-- 本地索引：建在父表，自动落到各子分区
CREATE INDEX idx_orders_tenant ON orders(tenant_id);
-- 全局唯一：分区表上跨分区唯一需包含分区键（见 constraint-design）
```

> Kingbase 声明式分区下，索引默认“本地”（每分区一份）；如需跨分区唯一约束，主键/唯一键必须包含分区键。

## 六、容量规划与冷热分离

| 数据龄 | 层 | 策略 |
|--------|----|------|
| 近 3~12 月 | 热 | 常规分区、全索引 |
| 1~3 年 | 温 | 低频分区、减索引 |
| >3 年 | 冷 | DETACH 归档（见 partition-manage）/外部表/压缩 |

```sql
-- 未来 3 年：预建分区 + 滚动 DETACH 旧分区
-- 每月初新建下一月分区；满保留期 DETACH 转归档（运维动作由 partition-manage 完成）
```

## 七、与 Oracle / PostgreSQL 差异

| 维度 | Oracle | Kingbase |
|------|--------|----------|
| 声明式分区 | 原生（11g+） | 声明式 PARTITION BY（V8R6 支持，V9 增强） |
| 间隔分区 | INTERVAL | 需手动/定时建分区（无原生 INTERVAL） |
| 系统视图 | USER_TAB_PARTITIONS | sys_inherits / sys_partitioned_table |
| SPLIT | 原生 | V9 更稳，V8R6 部分 |
| Oracle 语法 | PARTITION p VALUES LESS THAN | Oracle 兼容模式支持同语法 |

> 注意：Kingbase 暂无原生 INTERVAL 自动建分区，需定时任务预建（运维侧）。系统视图为 `sys_` 前缀。

## 八、反模式

| 反模式 | 风险 | 建议 |
|--------|------|------|
| 小表(<<1千万)分区 | 管理 overhead | 不分区 |
| 分区键低基/倾斜 | 热点、裁剪失效 | 选高基适中键 |
| 忘建 DEFAULT | 越界插入报错 | 必留 DEFAULT |
| PK 不含分区键 | 建表失败 | 见 constraint-design |
| 粒度过细(日) | 分区爆炸 | 用月/周 |
