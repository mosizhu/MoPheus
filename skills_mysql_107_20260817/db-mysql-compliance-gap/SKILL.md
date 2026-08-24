---
name: "db-mysql-compliance-gap"
description: "MySQL等保2.0/GDPR/PIPL合规差距分析与对照（纯只读）技能。单一职责：按所选标准对实例执行安全基线核查，输出安全基线清单、差距分析表、整改方案、合规对照表。适用场景：等保2.0三级测评预检、GDPR/PIPL个人信息保护合规自查、监管审计准备。禁用场景：不修改任何配置与账号（safe_level=query，仅产出检查命令与报告，不执行写操作）；不替代正式测评机构的合规认证。"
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
  - name: standard
    type: string
    required: true
    default: "等保2.0"
    desc: 合规标准：等保2.0 / GDPR / PIPL
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 合规差距分析

> 单一职责：按所选标准（等保2.0 / GDPR / PIPL）对 MySQL 实例执行只读核查，产出差距分析与合规对照报告。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 安全基线核查、差距分析表、整改方案、合规条款对照表（按 standard 选择核查项）。

## 适用场景
- 等保2.0三级测评预检、GDPR/PIPL 个人信息保护合规自查、监管审计准备。

## 禁用场景 / 安全边界
- 不修改任何配置与账号；仅产出检查命令与报告，不执行写操作。
- 不替代正式测评机构的合规认证；不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化只读步骤）
1. 依据 standard 选择核查项集合。
2. 执行只读核查 SQL，采集基线实际值。
3. 与标准基线对照，标注差距（符合/部分符合/不符合）与风险等级。
4. 输出：安全基线清单 + 差距分析表 + 整改方案 + 合规对照表。

## 通用基线核查 SQL
```sql
-- 身份鉴别：空密码/匿名用户/远程root/旧插件
SELECT user, host, plugin FROM mysql.user
WHERE authentication_string = '' OR user = '' OR (user='root' AND host NOT IN ('localhost','127.0.0.1','::1')) OR plugin='mysql_native_password';
-- 传输加密
SHOW VARIABLES LIKE 'require_secure_transport';
SHOW VARIABLES LIKE 'have_ssl';
-- 静态加密（TDE）
SHOW PLUGINS WHERE NAME LIKE '%keyring%';
-- 审计
SHOW PLUGINS WHERE NAME LIKE '%audit%';
-- 安全参数
SHOW VARIABLES LIKE 'local_infile';
SHOW VARIABLES LIKE 'skip_grant_tables';
```

## 合规对照要点（摘要）
| 标准 | 关键控制项 | 对应核查 |
|------|-----------|---------|
| 等保2.0 三级 | 身份鉴别/访问控制/安全审计/传输加密 | 空密码、权限过大、审计开启、SSL |
| GDPR | 传输与静态加密、数据主体权利、审计留痕 | SSL/TDE、被遗忘权删除路径、审计日志 |
| PIPL | 敏感个人信息加密/去标识化、权限最小、审计 | TDE 加密、数据脱敏、权限收敛 |

## 输出格式
- 安全基线清单（检查项/实际值/基线值）
- 差距分析表（控制项/符合性/差距/风险等级）
- 整改方案（措施/优先级/责任建议）
- 合规对照表（标准条款 ↔ 核查项 ↔ 现状）
