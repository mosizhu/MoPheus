---
name: db-kingbase-jsonb-usage-advisor
description: "JSONB 使用建议：判断 Kingbase 中 json 与 jsonb 的取舍，给出 jsonb 建 GIN 索引、键值查询、包含判断、更新与性能优化方案，并提示何时不该用 JSON。适用场景：半结构化字段建模、配置/扩展属性存储、动态 schema 设计、jsonb 查询性能调优。禁用场景：不执行建表/改列/建索引、不改表结构、不迁移数据、不重建 GIN 索引。"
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

# Kingbase JSONB 使用建议

## 一、json vs jsonb 决策

| 维度 | json | jsonb |
|------|------|-------|
| 存储 | 文本原样 | 拆解二进制（去重键、排序） |
| 写入 | 快（不解析） | 略慢（须解析/规范化） |
| 查询 | 慢（每次解析） | 快（免解析、可索引） |
| 索引 | 仅表达式索引 | 支持 GIN / 表达式索引 |
| 键顺序/空格 | 保留 | 不保留 |
| 重复键 | 保留 | 去重（留最后） |

```sql
-- 需查询/包含判断 → jsonb
ext_attr   JSONB;
-- 仅存储回放、从不查询 → json
raw_log    JSON;
```

> 经验：90% 场景用 **jsonb**。仅当“原样保留格式、纯存储不查询”才用 json。

## 二、jsonb 建表与索引

```sql
CREATE TABLE customer_profile (
    id        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    cust_id   BIGINT NOT NULL,
    ext_attr  JSONB NOT NULL DEFAULT '{}'::jsonb
);

-- GIN 索引：支持 @> 包含、? 键存在、|| 路径查询
CREATE INDEX idx_profile_attr_gin ON customer_profile USING gin(ext_attr);

-- 表达式索引：针对固定路径提效
CREATE INDEX idx_profile_phone ON customer_profile ((ext_attr ->> 'phone'));
```

## 三、jsonb 查询语法

```sql
-- 包含（顶层键+值）
SELECT * FROM customer_profile WHERE ext_attr @> '{"vip": true}';

-- 键存在
SELECT * FROM customer_profile WHERE ext_attr ? 'wechat';

-- 取文本值（->> 返回 text，-> 返回 jsonb）
SELECT ext_attr ->> 'nickname' FROM customer_profile;

-- 路径取值
SELECT ext_attr #>> '{address, city}' FROM customer_profile;

-- 数组包含
SELECT * FROM customer_profile WHERE ext_attr @> '{"tags": ["sport"]}';
```

## 四、jsonb 更新

```sql
-- 合并/追加（|| 操作符，Kingbase 同 PG）
UPDATE customer_profile
   SET ext_attr = ext_attr || '{"level": "gold"}'::jsonb
 WHERE cust_id = 1001;

-- 删除键
UPDATE customer_profile SET ext_attr = ext_attr - 'temp_flag' WHERE cust_id = 1001;

-- 修改嵌套：用 jsonb_set
UPDATE customer_profile
   SET ext_attr = jsonb_set(ext_attr, '{address,city}', '"Shenzhen"')
 WHERE cust_id = 1001;
```

> 注意：jsonb 整列更新会重写整行；高频局部更新建议拆为独立列，或评估 HOT 更新与填充因子。

## 五、性能与大小优化

| 手段 | 效果 | 说明 |
|------|------|------|
| GIN 索引 | 包含/键查询快 | 写入略增、占空间 |
| 表达式索引 | 固定路径快 | 仅该路径受益 |
| 拆高频字段为列 | 更新轻、可统计 | 牺牲灵活性 |
| 控制体积 | 减少 TOAST | 单值过大进 TOAST 慢 |

```sql
-- 表/索引大小观察
SELECT sys_size_pretty(sys_total_relation_size('customer_profile'));
```

## 六、何时不该用 JSON/JSONB

| 反模式 | 风险 | 建议 |
|--------|------|------|
| 核心字段塞 jsonb | 无约束、难 JOIN/聚合 | 用规范列 |
| 需频繁聚合统计的字段 | 慢、无法索引统计 | 提为列 |
| 强类型/强一致字段 | 易脏数据 | 用类型+CHECK |
| 超大文档(数 MB) | TOAST 膨胀 | 存对象存储 + URL |
| 用 jsonb 逃避建模 | 技术债 | 先建模再补扩展 |

## 七、与 Oracle / PostgreSQL 差异

| 维度 | Oracle | Kingbase |
|------|--------|----------|
| JSON 支持 | JSON 类型（12c+）/ VARCHAR2 存 | json / jsonb 原生 |
| 函数 | JSON_VALUE/JSON_TABLE | ->> / #>> / jsonb_set |
| 索引 | JSON 函数索引 | GIN / 表达式索引 |
| 兼容模式 | - | Oracle 兼容模式亦支持 jsonb |

> Kingbase jsonb 语法与 PostgreSQL 完全一致；系统函数为 `sys_` 前缀。Oracle 用 JSON_TABLE 展开，Kingbase 用 `jsonb_each` / `jsonb_array_elements` 展开。

## 八、展开与校验

```sql
-- 展开键值对
SELECT id, key, value FROM customer_profile, jsonb_each(ext_attr) WHERE cust_id = 1001;

-- 校验是否为合法 jsonb（避免写入脏数据）
SELECT '{"a":1}'::jsonb IS JSON;   -- Kingbase/Oracle 兼容下 IS JSON 可用
```
