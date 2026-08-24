---
name: "db-mysql-charset-collation-design"
description: "MySQL字符集与排序规则选型设计技能。核心能力：依据业务多语言、emoji、大小写敏感排序、JOIN与GROUP BY关联等需求，设计库/表/列三级字符集（utf8mb4等）与排序规则（utf8mb4_0900_ai_ci/general_ci/unicode_ci/bin等）选型方案，评估排序规则对索引大小、比较排序、唯一约束、跨版本兼容性的影响，并给出utf8→utf8mb4迁移的注意事项与步骤草案。适用场景：新建库表字符集与排序规则选型、存量库字符集不统一或乱码排查、emoji存储支持改造、从utf8迁移到utf8mb4、跨版本排序规则兼容性评估。禁用场景：本技能仅产出选型设计与迁移步骤草案，不执行任何ALTER DATABASE/ALTER TABLE CONVERT TO CHARACTER SET等写操作，不修改已有数据；涉及具体在线DDL执行交由online-ddl-plan与schema-refactor-design负责。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port），用于只读采集当前字符集/排序规则元数据"
  - name: "target_scope"
    type: "string"
    required: true
    default: ""
    desc: "待设计字符集/排序规则的对象范围，如全库'shop_db'、单表'shop_db.t_user'、新建库或具体列"
  - name: "requirement_desc"
    type: "string"
    required: false
    default: ""
    desc: "影响选型的业务需求：多语言/emoji、大小写敏感排序、JOIN关联列、GROUP BY精度、跨版本兼容等"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 字符集与排序规则选型设计

依据业务多语言、emoji、排序敏感性、JOIN/GROUP BY 关联需求，设计库/表/列三级字符集与排序规则选型方案，评估其对索引、比较、唯一约束、跨版本兼容的影响，并给出 utf8→utf8mb4 迁移步骤草案。轻量化、通用化、不依赖其他 Skill，仅产出设计方案与建议，不执行任何写操作。

## 核心能力
- 单一职责：业务需求 + 现有元数据 → 字符集与排序规则选型方案 + 迁移步骤草案。

## 适用场景
- 新建库表字符集与排序规则选型；
- 存量库字符集不统一、乱码排查与统一规划；
- emoji 存储支持改造（utf8mb4）；
- 从 utf8 迁移到 utf8mb4、排序规则升级（如 general_ci → 0900_ai_ci）；
- 跨版本排序规则兼容性评估（5.7 vs 8.0 默认 collation）。

## 禁用场景 / 安全边界
- 不执行 ALTER DATABASE / ALTER TABLE ... CONVERT TO CHARACTER SET 等写操作；
- 不修改任何已有数据、不连接数据库执行 DDL；
- 具体在线 DDL 执行交由 online-ddl-plan 与 schema-refactor-design 负责；
- 仅按需手动触发，仅产出选型设计与建议。

## 执行逻辑（轻量化步骤）

### 1. 现状采集（只读查询）
```sql
-- 各级字符集与排序规则
SHOW VARIABLES LIKE 'character_set%';
SHOW VARIABLES LIKE 'collation%';
SELECT SCHEMA_NAME, DEFAULT_CHARACTER_SET_NAME, DEFAULT_COLLATION_NAME
FROM information_schema.schemata WHERE SCHEMA_NAME = '<db>';
SELECT TABLE_NAME, TABLE_COLLATION
FROM information_schema.tables WHERE TABLE_SCHEMA = '<db>';
SELECT COLUMN_NAME, CHARACTER_SET_NAME, COLLATION_NAME, COLUMN_TYPE
FROM information_schema.columns
WHERE TABLE_SCHEMA = '<db>' AND TABLE_NAME = '<table>'
  AND CHARACTER_SET_NAME IS NOT NULL;
```

### 2. 字符集选型
- 统一推荐 **utf8mb4**（覆盖 emoji 与补充字符），弃用 utf8（即 utf8mb3，仅 3 字节）；
- 列级覆盖：文本列（CHAR/VARCHAR/TEXT）受字符集影响，非文本列（整型/时间/ENUM/JSON/二进制）不受影响；
- 三级优先级：列 > 表 > 库 > 实例；新建库统一 utf8mb4 避免级联不一致与隐式转换。

### 3. 排序规则选型（核心权衡）
| 排序规则 | 特性 | 适用 | 注意 |
|----------|------|------|------|
| utf8mb4_0900_ai_ci | 8.0 默认，UCA9.0，口音不敏感+大小写不敏感 | 新业务默认 | 仅 8.0+ |
| utf8mb4_general_ci | 简单快速，近似排序 | 旧系统/兼容 | 排序精度低 |
| utf8mb4_unicode_ci | UCA4.0，精度高 | 需准确多语言排序 | 较 0900 旧 |
| utf8mb4_bin | 二进制比较，区分大小写 | 大小写敏感、区分重音、JOIN 精确匹配 | 排序按字节序 |
| utf8mb4_0900_as_cs | 大小写+口音敏感 | 严格区分场景 | 仅 8.0+ |

- 评估维度：
  - **索引大小**：utf8mb4 下 VARCHAR(N) 单列索引上限 3072 字节（DYNAMIC 行格式），字符数上限受字节长度约 768 字符演变，超长前缀需前缀索引或缩减；
  - **唯一约束**：_bin 与 _ai_ci 对同一串的唯一判定不同，迁移需重建唯一索引避免冲突；
  - **JOIN/GROUP BY**：关联列必须同字符集 + 同排序规则，否则触发隐式转换导致索引失效、结果偏差；
  - **大小写敏感**：用户名/编码类字段建议 _bin 或 _as_cs，避免 "A" 与 "a" 被判定相等。

### 4. utf8 → utf8mb4 迁移草案（仅步骤，不执行）
- 影响评估：索引前缀长度、存储膨胀（字段变长）、复制与异构同步兼容性；
- 步骤：备份 → 逐表 ALTER CONVERT TO CHARACTER SET utf8mb4 COLLATE ... → 校验行数/校验和 → 重建被影响的唯一/普通索引 → 升级库默认字符集；
- 大表改造执行方案交由 online-ddl-plan（gh-ost / pt-osc）负责。

## 输出格式（结构化、可渲染）
```
=== 字符集与排序规则选型：shop_db.t_user ===
现状: 库=utf8mb4/utf8mb4_general_ci, 列nickname=general_ci
建议: 统一 COLLATE=utf8mb4_0900_ai_ci（新建库默认）
关键列: email 建议 utf8mb4_bin（登录名校验精确、大小写敏感）
影响: nickname 索引前缀无变化；email 唯一索引需按 _bin 重建
迁移: 字符集已为utf8mb4，仅升级collation，DDL交online-ddl-plan执行
```

## 异常处理
- 连接/权限失败：返回 `{status:error, code:CONN_FAIL/PERM_DENY, message:"无法连接实例或缺少 information_schema 查询权限"}`；
- 对象不存在：返回 `{status:error, code:OBJECT_NOT_FOUND, message:"目标库/表不存在"}`；
- 捕获异常仅输出结构化错误提示，禁止泄露原始报错栈。
