---


name: "db-dm-compliance-gap"
description: "达梦等保2.0/GDPR合规差距分析技能。核心能力：按等保2.0三级标准对达梦实例执行安全基线核查，覆盖SYSDBA访问、SSL配置、审计轨迹(V$AUDITRECORDS)、密码策略、三权分立，输出安全基线清单、差距分析表、整改方案。适用场景：等保2.0三级测评预检、GDPR合规自查、监管审计准备。禁用场景：不修改任何配置与账号，仅产出检查命令与报告。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦数据库实例地址（host:port）"
  - name: "standard"
    type: "string"
    required: false
    default: "等保2.0"
    desc: "合规标准：等保2.0 / GDPR"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 合规差距分析

> 按等保2.0/GDPR标准对达梦实例执行安全基线核查，输出安全基线清单、差距分析表与整改方案。query 级，不执行写操作。自包含。

## 核心能力
- 单一职责：合规差距分析（安全基线核查 + 差距表 + 整改方案）。

## 禁用场景
- 不修改任何配置与账号，仅产出检查命令与报告。
- 不替代正式测评机构的合规认证；自包含、单一职责。

## 一、身份鉴别

| 检查项 | 检查命令 | 通过标准 | 风险等级 |
|--------|---------|----------|---------|
| 密码策略 | `SELECT * FROM DBA_PROFILES WHERE PROFILE='DEFAULT' AND RESOURCE_NAME LIKE 'PASSWORD%';` | 密码有效期、失败锁定已配置 | 高危 |
| 弱密码检测 | `SELECT USERNAME FROM DBA_USERS WHERE ACCOUNT_STATUS='OPEN';` | 无弱密码/默认密码账号 | 高危 |
| SYSDBA远程登录 | `SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME='ENABLE_REMOTE_SYSDBA';` | 生产环境禁用远程SYSDBA | 高危 |
| 账户锁定 | `SELECT USERNAME, ACCOUNT_STATUS, LOCK_DATE FROM DBA_USERS WHERE ACCOUNT_STATUS LIKE '%LOCKED%';` | 过期/闲置账号已锁定 | 中危 |
| 空密码检查 | `SELECT USERNAME FROM DBA_USERS WHERE PASSWORD IS NULL OR PASSWORD='';` | 无空密码账号 | 高危 |

## 二、访问控制

| 检查项 | 检查命令 | 通过标准 | 风险等级 |
|--------|---------|----------|---------|
| 三权分立 | `SELECT USERNAME FROM DBA_USERS WHERE USERNAME IN ('SYSDBA','SYSAUDITOR','SYSSSO');` | 三权分立角色独立启用 | 高危 |
| 系统权限过大 | `SELECT GRANTEE, PRIVILEGE FROM DBA_SYS_PRIVS WHERE PRIVILEGE IN ('SYSDBA','SYSOPER');` | 仅授权必要账号 | 高危 |
| PUBLIC角色权限 | `SELECT * FROM DBA_TAB_PRIVS WHERE GRANTEE='PUBLIC' AND PRIVILEGE IN ('EXECUTE','ALTER','DROP');` | PUBLIC无高危权限 | 中危 |
| 远程访问限制 | `SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME='LISTEN_ADDR';` | 仅绑定必要网卡 | 中危 |

## 三、安全审计

| 检查项 | 检查命令 | 通过标准 | 风险等级 |
|--------|---------|----------|---------|
| 审计开关 | `SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME='ENABLE_AUDIT';` | 审计已开启 | 高危 |
| 审计记录 | `SELECT COUNT(*) FROM V$AUDITRECORDS WHERE SYSDATE - OPTIME < 1;` | 近24h有审计记录 | 中危 |
| 审计策略 | `SELECT * FROM DBA_STMT_AUDIT_OPTS;` | 覆盖关键操作（DDL/DCL/登录） | 中危 |
| 审计日志保护 | `SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME='AUDIT_FILE_FULL';` | 审计满时策略合理 | 低危 |

## 四、通信保密性

| 检查项 | 检查命令 | 通过标准 | 风险等级 |
|--------|---------|----------|---------|
| SSL配置 | `SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME IN ('ENABLE_SSL','SSL_CERT_PATH');` | SSL已启用且证书有效 | 高危 |
| 传输加密 | 检查连接串是否使用SSL参数 | 客户端强制SSL连接 | 中危 |
| 证书有效期 | 检查SSL证书文件有效期 | 证书未过期 | 中危 |

## 五、数据保密性

| 检查项 | 检查命令 | 通过标准 | 风险等级 |
|--------|---------|----------|---------|
| 透明加密 | `SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME='ENABLE_ENCRYPT';` | 敏感数据加密存储 | 高危 |
| 敏感列标识 | `SELECT TABLE_NAME, COLUMN_NAME FROM DBA_TAB_COLUMNS WHERE DATA_TYPE IN ('CLOB','BLOB') AND TABLE_NAME LIKE '%SENS%';` | 敏感列已识别并加密 | 中危 |

## 差距分析输出格式

```
=== 达梦合规差距分析报告 ===
标准: 等保2.0三级
实例: <host:port>
━━━━━━━━━━━━━━━━━━
[高危] SYSDBA远程登录未禁用 → 整改: SP_SET_PARA_VALUE(1,'ENABLE_REMOTE_SYSDBA',0)
[高危] SSL未启用 → 整改: 配置ENABLE_SSL=1并部署证书
[中危] 审计策略不全 → 整改: 增加DDL/DCL审计策略
[通过] 密码策略已配置
━━━━━━━━━━━━━━━━━━
合规项: 8/12  差距项: 4  高危: 2  中危: 1  低危: 1
```

## 整改方案清单

| 优先级 | 差距项 | 整改命令（输出，不执行） | 风险评估 |
|--------|--------|------------------------|----------|
| P0 | SYSDBA远程登录 | `SP_SET_PARA_VALUE(1,'ENABLE_REMOTE_SYSDBA',0);` | 需确认无远程管理依赖 |
| P0 | SSL未启用 | 部署证书 + `SP_SET_PARA_VALUE(1,'ENABLE_SSL',1);` | 需重启或重连 |
| P1 | 审计策略不全 | `AUDIT TABLE BY ACCESS; AUDIT ALTER BY ACCESS;` | 无风险 |
| P1 | 三权分立未启用 | 创建SYSAUDITOR/SYSSSO账号并分离权限 | 需评估现有权限分配 |

## GDPR专项检查

| 检查项 | 检查命令 | 通过标准 | 风险等级 |
|--------|---------|----------|---------|
| 数据主体权利 | 检查是否有数据导出与删除流程 | 支持数据导出/删除 | 中危 |
| 数据最小化 | `SELECT TABLE_NAME, COUNT(*) FROM DBA_TAB_COLUMNS GROUP BY TABLE_NAME HAVING COUNT(*) > 50;` | 避免过度收集字段 | 低危 |
| 日志保留合规 | `SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME='SVR_LOG';` | 日志保留周期合规 | 中危 |
| 跨境传输 | 检查DBLINK目标实例位置 | 敏感数据未跨境传输 | 高危 |

## 合规对照表（等保2.0三级）

| 等保要求项 | 达梦对应检查 | 达标判断 |
|-----------|-------------|---------|
| 8.1.4.1 身份鉴别 | 密码策略/账户锁定/SYSDBA远程登录 | 全部通过 |
| 8.1.4.2 访问控制 | 三权分立/权限最小化/PUBLIC角色 | 全部通过 |
| 8.1.4.3 安全审计 | 审计开关/审计策略/审计记录 | 全部通过 |
| 8.1.4.4 入侵防范 | SSL配置/远程访问限制 | 全部通过 |
| 8.1.4.5 恶意代码防范 | 透明加密/敏感列保护 | 全部通过 |

## 异常处理
- 本技能仅生成报告，不发起连接、不暴露报错栈。
- 审计记录为空时提示检查审计开关是否开启。
- 三权分立检查需确认SYSAUDITOR/SYSSSO账号是否独立配置。
- GDPR跨境传输检查需结合DBLINK配置与网络拓扑综合判断。
