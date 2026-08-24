# db-dm-flashback-query

## 能力简介
达梦闪回查询技能（只读）。核心能力：SELECT ... AS OF TIMESTAMP / AS OF SCN 闪回查询历史数据、误删/误改前数据探查、闪回版本查询(VERSIONS BETWEEN)、UNDO 保留窗口与 ENABLE_FLASHBACK 校验。适用场景：误删数据定位、误更新前原值探查、数据修复前比对。禁用场景：仅只读查询不修改数据、不执行实际数据恢复的 DML(INSERT/UPDATE/DELETE)、不执行 FLASHBACK TABLE 等结构恢复、受 UNDO_RETENTION 与闪回窗口限制、不赋予高危权限。

## 适用场景
- 误 DELETE 后定位被删行
- 误 UPDATE 前原值探查
- 数据修复前的历史值比对
- 审计某行在特定时间点的状态

## 触发话术
- 「用 db-dm-flashback-query 查一下这张表昨天 10 点的数据」
- 「达梦里怎么闪回查询定位误删的行？只读探查」
- 「db-dm-flashback-query：对比某 id 误改前后的金额」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-flashback-query",
  "instance": "<instance_host>:<instance_port>",
  "query_mode": "AS OF TIMESTAMP",
  "status": "ok",
  "result": {
    "target_time": "2026-08-01 10:00:00",
    "rows_found": 1,
    "note": "只读探查，未修改数据；如需恢复请走受控数据修复流程"
  }
}
```

## 安全边界
只读安全（query）：仅查询历史数据，不修改任何数据与结构，无业务影响；不执行数据恢复写入。

## 禁用场景
仅只读查询不修改数据、不执行实际数据恢复的 DML(INSERT/UPDATE/DELETE)、不执行 FLASHBACK TABLE 等结构恢复、受 UNDO_RETENTION 与闪回窗口限制、不赋予高危权限。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
