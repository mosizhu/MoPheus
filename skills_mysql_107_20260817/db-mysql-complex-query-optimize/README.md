# MySQL 大分页与复杂查询优化 说明文档

## 能力简介
本技能针对大分页与多表复杂查询给出优化方案与等价改写建议，覆盖延迟关联/keyset 分页、JOIN 顺序与连接算法、GROUP BY 聚合优化、CTE/窗口函数优化。仅产出建议、不执行。

## 适用场景
- `LIMIT 100000, 10` 类大偏移慢查询
- 多表 JOIN 性能差、驱动表选择不当
- GROUP BY / DISTINCT 触发临时表或文件排序
- 含 CTE、窗口函数的复杂分析 SQL 调优

## 触发话术
- "LIMIT 大偏移太慢怎么优化"
- "这条多表 JOIN 为什么这么慢"
- "GROUP BY 能不能不走临时表"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | | MySQL 实例地址（host:port），可选上下文 |
| sql_text | string | 是 | | 待优化的复杂/大分页 SQL 语句 |

## 输出示例
```
【瓶颈】大偏移 LIMIT 100000,10 全表回表
【改写】延迟关联：
SELECT o.* FROM orders o
JOIN (SELECT id FROM orders ORDER BY id LIMIT 100000, 10) t ON o.id = t.id;
或 keyset 游标：SELECT * FROM orders WHERE id > ? ORDER BY id LIMIT 10;
【预期收益】避免扫描并回表 10 万行，仅回表 10 行。
```

## 安全边界
- 安全等级为 query（只读安全），仅产出优化方案与改写建议。
- 不连接数据库执行、不创建索引、不修改数据、不刷新统计、不杀会话。

## 禁用场景
- 不连接数据库执行、不创建索引、不修改数据
- 不刷新统计信息、不杀会话、不调用其它 Skill

## 版本记录
- v1.0.0（2026-07-24）：新建。大分页与复杂查询优化建议，单一职责。
