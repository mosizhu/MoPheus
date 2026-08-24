# MySQL主从一致性校验方案生成 说明文档

## 能力简介
本技能为 db-query 类校验方案技能（query 级），用于生成 MySQL 主从数据一致性校验方案，产出 pt-table-checksum 命令及对校验差异报告（DIFFS/CHUNK）的解读方法。仅产出校验命令与解读，不直接执行长任务。

## 适用场景
- 需要校验主从数据是否一致。
- 生成 pt-table-checksum 执行命令。
- 解读校验差异报告、定位不一致表/分块。

## 触发话术
- "生成一套主从一致性校验命令"
- "pt-table-checksum 怎么用，结果怎么看"
- "帮我校验 db1 主从是否一致"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| master_host | string | 是 | | 主库地址（host:port） |
| replica_host | string | 是 | | 从库地址（host:port） |
| db_name | string | 否 | | 目标库名（不填校验全部库） |

## 输出示例
```
[校验范围] 库 db1
[命令] pt-table-checksum --host=<master> --databases=db1 --chunk-size=1000 --max-load=Threads_running=50 --replicate=percona.checksums
[解读] SELECT ... FROM percona.checksums WHERE master_cnt<>replica_cnt OR ...
[结论] DIFFS≠0 的分块即主从不同，数据补偿由复制同步专项技能负责；本技能不调用其他 Skill。
```

## 安全边界
- 本技能安全等级为 query（只读安全），仅生成校验命令与解读，不执行任何变更。
- 不运行 pt-table-checksum 长任务、不修改表数据。
- 异常时返回友好提示，不暴露原始报错栈，方案可审计。

## 禁用场景
- 不实际运行 pt-table-checksum 长耗时任务。
- 不修改表数据、不直连业务执行修复。
- 不调用其他 Skill。

## 版本记录
- v1.0.0（2026-07-24）：新建。query + db-query，主从一致性校验方案生成（不执行）。
