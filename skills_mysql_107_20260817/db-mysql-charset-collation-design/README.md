# MySQL 字符集与排序规则选型设计 说明文档

## 能力简介
依据业务多语言、emoji、排序敏感性、JOIN/GROUP BY 关联需求，设计库/表/列三级字符集（utf8mb4 等）与排序规则（utf8mb4_0900_ai_ci / general_ci / unicode_ci / bin 等）选型方案，评估排序规则对索引大小、比较排序、唯一约束、跨版本兼容性的影响，并给出 utf8→utf8mb4 迁移的注意事项与步骤草案。本技能为只读设计顾问，仅产出选型方案与建议，不执行任何写操作。

## 适用场景
- 新建库表字符集与排序规则的选型设计
- 存量库字符集不统一、乱码排查与统一规划
- emoji 存储支持改造（由 utf8 升级到 utf8mb4）
- 从 utf8 迁移到 utf8mb4、排序规则升级（如 general_ci → 0900_ai_ci）
- 跨版本排序规则兼容性评估（MySQL 5.7 与 8.0 默认 collation 差异）

## 触发话术
- "帮我设计新建库的字符集和排序规则"
- "现有表乱码了，字符集怎么统一规划"
- "用户昵称要支持 emoji，字符集怎么改"
- "utf8 怎么迁移到 utf8mb4，排序规则选哪个"
- "5.7 升 8.0 排序规则会不会有兼容问题"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 MySQL 实例地址（host:port），用于只读采集当前字符集/排序规则元数据 |
| target_scope | string | 是 | | 待设计字符集/排序规则的对象范围，如全库 'shop_db'、单表 'shop_db.t_user'、新建库或具体列 |
| requirement_desc | string | 否 | | 影响选型的业务需求：多语言/emoji、大小写敏感排序、JOIN 关联列、GROUP BY 精度、跨版本兼容等 |

## 输出示例
```
=== 字符集与排序规则选型：shop_db.t_user ===
现状: 库=utf8mb4/utf8mb4_general_ci, 列nickname=general_ci
建议: 统一 COLLATE=utf8mb4_0900_ai_ci（新建库默认）
关键列: email 建议 utf8mb4_bin（登录名校验精确、大小写敏感）
影响: nickname 索引前缀无变化；email 唯一索引需按 _bin 重建
迁移: 字符集已为utf8mb4，仅升级collation，DDL交online-ddl-plan执行
```

## 安全边界
- 本技能安全等级为 query，仅执行只读元数据查询（information_schema / SHOW VARIABLES）与选型评估，不执行任何变更操作
- 不涉及任何高危操作（数据删除、表结构销毁、字符集转换 DDL、实例下线等）
- 字符集/排序规则的实际转换 DDL 仅以步骤草案形式输出，由 online-ddl-plan 与 schema-refactor-design 在维护窗口执行
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不执行 ALTER DATABASE / ALTER TABLE ... CONVERT TO CHARACTER SET 等任何字符集或排序规则写操作
- 不修改任何已有业务数据、不连接数据库执行 DDL
- 不执行在线 DDL、不负责具体分片路由与数据搬迁（相关交 sharding-design / sharding-migration / online-ddl-plan）
- 不做深度定制化的中间件配置生成与自动化改造

## 版本记录
- 2026-08-17 初版：依据 Moclaw 出厂预置 Skill 标准化规范创建；tags=db-query、safe_level=query；单职责字符集与排序规则选型设计；description 收敛三要素（核心能力/适用场景/禁用场景）；README 8 模块齐备。
