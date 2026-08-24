---


name: "db-dm-explain-analyze"
description: "达梦数据库执行计划深度解读技能。核心能力：对SQL执行EXPLAIN并解读，覆盖成本模型（COST）、访问路径（全表扫描/索引扫描）、连接方法（嵌套循环/哈希连接/归并连接）、并行执行、统计信息偏差诊断。适用场景：定位全表扫描/索引失效、慢SQL执行计划分析。禁用场景：仅解读执行计划并产出优化建议，不创建索引、不修改SQL、不执行写操作。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦实例地址"
  - name: "sql_text"
    type: "string"
    required: true
    default: ""
    desc: "待解读执行计划的SQL语句"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦数据库执行计划深度解读

本技能执行 EXPLAIN 并深度解读执行计划，定位性能瓶颈并产出优化建议，仅解读、不执行写操作。

## 核心能力
- `EXPLAIN` 执行计划解读
- 成本模型（COST/ROW_COUNT）分析
- 访问路径（全表扫描/索引扫描/ROWID扫描）解读
- 连接方法（嵌套循环/哈希连接/归并连接）分析

## 适用场景
- 定位全表扫描/索引失效
- 慢SQL执行计划分析
- 优化器统计信息偏差诊断
- 对比不同写法执行计划

## 禁用场景
- 仅解读执行计划并产出优化建议
- 不创建索引、不修改SQL、不执行写操作

## 一、执行与采集

```sql
-- 基础执行计划
EXPLAIN <sql>;

-- 详细执行计划
EXPLAIN FOR <sql>;

-- 查看缓存中的执行计划
SELECT * FROM v$cacheplan WHERE SQL_TEXT LIKE '%<sql片段>%';
```

## 二、关键字段解读

| 字段 | 含义 | 优化提示 |
|------|------|---------|
| 行号 | 执行步骤序号 | 从内到外 |
| 操作 | 操作类型 | 全表扫描=需优化 |
| 代价(COST) | 优化器成本 | 越低越好 |
| 行数(ROW_COUNT) | 估算行数 | 偏差大→统计过期 |
| 字节 | 估算字节数 | 偏大影响内存 |
| 谓词 | 过滤条件 | 注意过滤位置 |

```
访问路径性能排序（优→劣）：
聚集索引扫描 > 唯一索引扫描 > 索引范围扫描 > 全表扫描
```

## 三、执行计划输出解读

```
1   #NSET2: [1, 100, 100]
2     #PRJT2: [1, 100, 100]; exp_num=3, is_atom=FALSE
3       #SELECT: [1, 100, 100]; ...
4         #CSCN2: [1, 1000, 100]; INDEX=0, TABLE=t1  -- 全表扫描
```
- `CSCN`：聚集索引扫描（全表扫描）。
- `SSCN`：二级索引扫描。
- `SSEK`：索引定位（等值查找）。
- `SLCT`：选择/过滤。
- `PRJT`：投影。
- `NEST LOOP`：嵌套循环连接。
- `HASH JOIN`：哈希连接。
- `MERGE JOIN`：归并连接。

## 四、连接方法分析

| 连接方法 | 适用场景 | 性能特点 |
|---------|---------|---------|
| 嵌套循环 | 驱动表小、被驱动表有索引 | 少量数据时快 |
| 哈希连接 | 大表关联 | 需HJ_BUF内存 |
| 归并连接 | 已排序数据 | 需排序 |

## 五、诊断推理链

```
EXPLAIN显示全表扫描(CSCN)?
  ├─ 是 → WHERE列无索引？→ 建议建索引
  │        └─ 有索引但未用 → 统计过期/隐式转换 → DBMS_STATS收集统计
  └─ 否 → 有排序(SORT)? → ORDER BY无索引 → 扩展索引
          └─ COST过高？→ 检查连接方法
```

## 六、统计信息

```sql
-- 检查统计信息新鲜度
SELECT TABLE_NAME, LAST_ANALYZED FROM USER_TABLES;

-- 收集统计信息（仅建议，不执行）
-- DBMS_STATS.GATHER_TABLE_STATS('schema','table');
```

## 异常处理
- SQL语法错误返回结构化提示。
- 仅解读，单次执行 ≤3s。

## 输出格式
- 输出：执行计划要点、成本分析、瓶颈算子、访问路径结论、优化建议。
