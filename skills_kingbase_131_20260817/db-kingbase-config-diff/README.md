# db-kingbase-config-diff

## 能力简介

Kingbase 主备/双实例 GUC 配置比对技能。提供标准化配置快照导出、HA 关键参数集比对、pending_restart 与配置文件来源差异识别等能力。单条数据库连接只能查询一个实例，本技能提供可 diff 的配置导出 SQL，需在 A、B 两实例分别执行后比对，聚焦主备配置一致性这一复制中断/切换失败的隐性根因。本技能为纯诊断，仅读取 sys_settings，不修改任何参数。

## 适用场景

- 主备配置一致性检查（复制中断、切换失败的隐性根因排查）
- 参数变更前后比对（确认变更是否真正生效、是否需重启）
- 版本升级前后双实例差异核对
- 双活/多实例环境参数基线统一

## 触发话术

- "比对一下主库和备库的配置是否一致"
- "改了参数之后，主备是不是都生效了"
- "升级前后两节点配置有什么差异"
- "帮我导出一份可以 diff 的参数清单"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | 实例A地址（如主库） |
| instance_port | integer | 否 | 54321 | 实例A端口 |
| instance_host_b | string | 是 | - | 实例B地址（如备库/对比实例） |
| instance_port_b | integer | 否 | 54321 | 实例B端口 |
| compare_scope | string | 否 | ha | 比对范围：ha(HA关键参数集) / all(全量GUC) |

## 输出示例

### HA 关键参数比对报告
```
+------------------------+-----------+-----------+------------------+
| param_name             | instanceA | instanceB | pending_restart  |
+------------------------+-----------+-----------+------------------+
| shared_buffers         | 8GB       | 8GB       | f                |
| synchronous_commit     | on        | remote_apply | f             |
| wal_level              | replica   | replica   | f                |
+------------------------+-----------+-----------+------------------+
差异项：synchronous_commit（A=on, B=remote_apply）
```

## 安全边界

- 本技能安全等级为 query，纯诊断，仅导出 sys_settings 快照，不影响业务
- 不执行 ALTER SYSTEM、不重启实例
- 比对需在 A、B 两实例分别执行导出 SQL 后由 DBA 完成 diff

## 禁用场景

- 不执行任何 ALTER SYSTEM SET 参数变更
- 不重启实例
- 不修改 kingbase.conf / kingbase.auto.conf

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
