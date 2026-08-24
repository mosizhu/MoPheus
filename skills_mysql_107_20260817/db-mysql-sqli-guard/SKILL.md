---
name: "db-mysql-sqli-guard"
description: "MySQL SQL注入防护检查与建议（纯只读）技能。单一职责：检查数据库侧加剧SQL注入危害的配置与权限风险（危险拼接可利用的权限过大账户、FILE/SUPER等高危权限、UDF/危险例程），结合应用层提示给出预编译/参数化、最小权限、输入校验等防护建议。适用场景：SQL注入风险评估、应用上线前安全评审、权限过大整改、合规安全加固。禁用场景：不修改应用代码、不执行任何写操作（safe_level=query，仅检查与产出建议）；真实注入利用与漏洞扫描由专业安全工具完成，本技能仅做防护核查与建议；不调用其他Skill。"
version: "v1.0.0"
tags: db-security
params:
  - name: instance_host
    type: string
    required: true
    default: ""
    desc: 目标 MySQL 实例地址（host:port）
  - name: instance_port
    type: integer
    required: false
    default: 3306
    desc: MySQL 实例端口
  - name: app_layer_hint
    type: string
    required: false
    default: ""
    desc: 应用层提示，如框架/ORM（MyBatis/JDBC/Python）、是否存在字符串拼接、是否使用${}等
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL SQL 注入防护检查

> 单一职责：检查数据库侧加剧 SQL 注入危害的配置与权限风险，结合应用层提示给出防护建议。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 检查权限过大账户、FILE/SUPER 等高危权限、危险例程/UDF；结合 app_layer_hint 给出预编译、最小权限、输入校验建议。

## 适用场景
- SQL 注入风险评估、应用上线前安全评审、权限过大整改、合规安全加固。

## 禁用场景 / 安全边界
- 不修改应用代码、不执行任何写操作；仅检查与产出建议。
- 真实注入利用与漏洞扫描由专业安全工具完成；不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化只读步骤）
1. 检查账号权限分布，识别权限过大（注入后危害放大）的账户。
2. 检查 FILE/SUPER/DROP 等高危权限与危险例程。
3. 结合 app_layer_hint 给出针对性防护建议。

## 权限过大账户检查（注入危害放大面）
```sql
-- 拥有写/DDL/高危权限的应用账户（注入后可被滥用）
SELECT user, host,
    CONCAT_WS(',',
      IF(Select_priv='Y','SELECT',NULL),
      IF(Insert_priv='Y','INSERT',NULL),
      IF(Update_priv='Y','UPDATE',NULL),
      IF(Delete_priv='Y','DELETE',NULL),
      IF(Drop_priv='Y','DROP',NULL),
      IF(File_priv='Y','FILE',NULL),
      IF(Super_priv='Y','SUPER',NULL),
      IF(Grant_priv='Y','GRANT',NULL)
    ) AS privs
FROM mysql.user
WHERE user NOT LIKE 'mysql.%'
ORDER BY privs DESC;
```

## 高危权限与危险例程检查
```sql
-- FILE/SUPER 等高危权限账户
SELECT user, host, File_priv, Super_priv, Grant_priv
FROM mysql.user WHERE File_priv='Y' OR Super_priv='Y';
-- 自定义函数（UDF，重点审查）
SELECT ROUTINE_SCHEMA, ROUTINE_NAME, ROUTINE_TYPE, EXTERNAL_LANGUAGE
FROM information_schema.ROUTINES
WHERE ROUTINE_TYPE='FUNCTION' AND EXTERNAL_LANGUAGE IS NOT NULL;
-- 全局危险参数
SHOW VARIABLES LIKE 'local_infile';     -- 应为 OFF，避免注入读文件
SHOW VARIABLES LIKE 'secure_file_priv'; -- 应限定路径
```

## 应用层防护建议（结合 app_layer_hint）
| 应用层提示 | 风险 | 防护建议 |
|-----------|------|---------|
| 存在字符串拼接 / MyBatis ${} | 直接拼接注入 | 改用预编译/#{}参数化、白名单校验 |
| JDBC Statement | 拼接注入 | 改用 PreparedStatement |
| Python 字符串格式化 | 拼接注入 | 改用参数化占位符 %s / execute(sql, params) |
| 应用账户权限过大 | 注入后可读写全库 | 按最小权限收窄（权限设计由专项技能负责） |

## 数据库侧加固建议（仅建议）
- local_infile=OFF、secure_file_priv 限定目录。
- 应用账户仅授予必要 DML，禁止 FILE/SUPER/DROP。
- 启用审计（审计日志由审计查看专项技能负责）记录异常 SQL。

## 异常处理
- 查询失败时捕获异常，提示检查实例连接与权限，不向上抛出原始堆栈。

## 输出格式
- 结构化输出：权限过大账户清单 + 高危权限/危险例程 + 应用层防护建议 + 数据库侧加固建议。
