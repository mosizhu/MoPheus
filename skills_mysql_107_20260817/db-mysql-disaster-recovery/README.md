# MySQL 灾难恢复方案 说明文档

## 能力简介
只读产出 MySQL 灾难恢复方案与命令步骤，覆盖主库故障切换、PITR 时间点恢复、物理/逻辑备份恢复、跨机房容灾切换，输出灾难场景识别、恢复方案选择、前置检查清单、恢复步骤序列、验证步骤、回退方案与业务影响评估。

## 适用场景
- 主库故障灾难恢复
- 数据误删/误改的时间点恢复（PITR）
- 跨机房容灾切换
- 灾备演练方案准备

## 触发话术
- "主库宕机了，给我一套恢复方案"
- "数据被误删了，怎么用 Binlog 做 PITR 恢复"
- "帮我准备跨机房容灾切换方案"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| recovery_type | string | 是 | | 恢复类型：switch/pitr/xtrabackup/mysqldump/cross_dc |
| target_time | string | 否 | | PITR 恢复目标时间点 |

## 输出示例
```
=== 灾难恢复方案矩阵 ===
场景          方案                  RTO        RPO
主库宕机      MGR自动切换/从库提升   10-120s    0-秒级
数据误删      PITR恢复(Binlog)      30-180min  0
存储损坏      XtraBackup恢复        1-4h       备份间隔
机房故障      跨机房DNS切换         5-15min    0-秒级

=== 恢复步骤(主库故障切换) ===
1. 检查从库状态: SHOW REPLICA STATUS\G
2. 确认从库已追平: Seconds_Behind_Source=0
3. 提升从库: STOP REPLICA; RESET REPLICA ALL; SET GLOBAL read_only=OFF;
```

## 安全边界
- 本技能安全等级为 query，仅产出恢复方案与命令步骤，不实际执行任何恢复操作
- 不涉及任何高危操作（数据删除、表结构销毁、实例下线等）
- 所有恢复命令以建议形式输出，由人工授权后在维护窗口执行
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不实际执行恢复操作（仅产出方案与命令）
- 不修改集群配置
- 不调用其他 Skill

## 版本记录
- 2026-08-17 整改：补全缺失 YAML 元数据（version/tags/params/support_db/author/update_time），补全 description 禁用场景要素，生成标准化 8 模块 README。
- 2026-08-15 初版。
