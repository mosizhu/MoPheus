---
name: "db-dm-license-check"
description: "达梦数据库授权(license)状态检查技能（只读）。①核心能力：查询授权类型（开发版/标准版/企业版/安全版）、授权有效期与剩余天数、CPU核数限制、最大会话数及功能模块（审计/透明加密/强制访问控制等），校验授权有效性并给出合规结论。②适用场景：授权到期预警、实例无法启动或连接数受限排查、生产环境是否使用开发版核查、集群授权容量核对、合规审计。③禁用场景：不修改授权文件、不替换授权、不重启实例，自包含、仅只读查询（实际授权文件以运行环境为准）。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host" type: "string" required: true default: "" desc: "达梦实例地址（host:port）"
  - name: "instance_port" type: "integer" required: false default: 5236 desc: "达梦实例端口"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦数据库授权(license)状态检查

> 以只读方式采集达梦授权信息：授权类型、有效期、CPU核数限制、最大会话数与功能模块，校验有效性并给出合规结论。自包含、仅只读查询。

## 核心能力
- 单一职责：授权状态检查 + 合规结论。覆盖授权类型、有效期、容量上限、功能模块四维度。

## 禁用场景
- 不修改授权文件、不替换授权、不重启实例；自包含、仅只读查询、单次执行 ≤3s。实际授权文件（dmlicense.dat）位置与内容以运行环境为准。

## 一、授权视图查询（权威来源 V$LICENSE）

```sql
-- 授权概览（列名随版本略有差异，建议先 SELECT * 确认列名）
SELECT ID,
       SERIES_NO,
       ISSUED_DATE,
       EXPIRED_DATE,
       AUTHORIZED_CUSTOMER,
       AUTHORIZED_PRODUCT,
       CPU_TYPE,
       CPU_NUM,
       MAX_SESSIONS,
       NOACTIVATING_FLAG
  FROM V$LICENSE;

-- 授权剩余天数派生
SELECT EXPIRED_DATE,
       DATEDIFF(DAY, SYSDATE, EXPIRED_DATE) AS REMAIN_DAYS
  FROM V$LICENSE;

-- 到期预警：剩余天数不足 30 天
SELECT SERIES_NO, EXPIRED_DATE, DATEDIFF(DAY, SYSDATE, EXPIRED_DATE) AS REMAIN_DAYS
  FROM V$LICENSE
 WHERE DATEDIFF(DAY, SYSDATE, EXPIRED_DATE) < 30;

-- 授权有效性快速校验（1=已过期 / 0=有效；函数名随版本可能不同，不可用则以 EXPIRED_DATE 比对为准）
SELECT SF_LICENSE_EXPIRED() AS LICENSE_EXPIRED;
```

> 说明：V$LICENSE 为达梦授权权威视图；授权文件 `dmlicense.dat` 位于数据库 bin 目录，实例启动时加载。替换授权须停机并由 DBA 走变更流程（备份原授权、低峰期替换、重启验证）。若 `SF_LICENSE_EXPIRED()` 在本版本不存在，以 `EXPIRED_DATE` 与 `SYSDATE` 比对为准。

## 二、授权类型映射

| 授权类型 | 适用 | 关键限制 |
|---------|------|---------|
| 开发版 | 开发/测试 | 连接数/运行时长受限，严禁生产 |
| 标准版 | 中小生产 | 基础功能，无高级企业特性 |
| 企业版 | 大型生产 | 完整功能，支持集群/守护 |
| 安全版 | 等保/密评 | 含审计、透明加密、强制访问控制(MAC) |

- 授权类型由 `AUTHORIZED_PRODUCT` / `SERIES_NO` 标识，安全版对应额外安全模块。

## 三、功能模块与容量核对

```sql
-- 安全功能模块是否启用（安全版关键能力；取值 0/1 或 关/开）
SELECT PARA_NAME, PARA_VALUE
  FROM V$DM_INI
 WHERE PARA_NAME IN ('ENABLE_AUDIT', 'ENABLE_ENCRYPT', 'MAC', 'PASSWORD_POLICY');

-- 当前最大会话配置（与授权 MAX_SESSIONS 比对）
SELECT SF_GET_PARA_VALUE(2, 'MAX_SESSIONS') AS MAX_SESSIONS_CONFIG;
```

> CPU 核数限制以授权 `CPU_NUM` 为准；实际机器核数由操作系统决定（如 Linux `nproc`）。超出授权核数/会话数，实例可能启动受限或触发授权告警。集群(DSC/读写分离/多实例)场景下授权通常按实例数或 CPU 核数计量，需逐一核对各节点。

## 四、安全边界
- 安全等级 query，纯只读：仅执行 SELECT 与系统函数读取（V$LICENSE / V$DM_INI 及 SF_GET_PARA_VALUE / SF_LICENSE_EXPIRED），不修改授权文件、不替换授权、不重启实例，对业务零影响。
- 不依赖、不调用任何其他 Skill；授权文件变更（替换/更新）超出本技能范围，须由 DBA 走变更流程。

## 五、合规结论输出模板

```text
# 达梦授权状态与合规结论
> 实例: {instance_host}:{instance_port} | 时间: {timestamp}
- 授权类型     : {AUTHORIZED_PRODUCT} (开发/标准/企业/安全)
- 有效期       : {ISSUED_DATE} ~ {EXPIRED_DATE}
- 剩余天数     : {REMAIN_DAYS}
- 授权有效性   : 有效 / 已过期
- CPU核数限制  : {CPU_NUM} (实际 {os_cores})
- 最大会话     : {MAX_SESSIONS}
- 安全模块     : 审计={ENABLE_AUDIT} 加密={ENABLE_ENCRYPT} MAC={MAC}
- 合规结论     : 合规 / 即将到期(<30天) / 已过期 / 生产使用开发版(严重违规)
```

## 异常处理
- 单条查询失败标记 unknown 后继续，不输出原始异常堆栈。
- 若 V$LICENSE 为空或报错，提示检查授权文件是否存在、实例是否以对应授权启动、连接账号是否具备查询权限。
