# MySQL Group Replication 部署方案生成 说明文档

## 能力简介
本技能为方案/命令生成类技能（query 级），用于生成 MySQL Group Replication（MGR）集群部署方案，支持单主与多主模式，产出成员配置、group_replication 系列参数、选举权重设计及引导步骤。仅产出部署方案与命令，不直接执行。

## 适用场景
- 规划部署 MySQL Group Replication 集群。
- 确定单主或多主模式并生成成员配置。
- 设计主节点选举权重与参数基线。

## 触发话术
- "帮我规划一套 3 节点 MGR 单主集群"
- "生成 MGR 多主模式的部署参数"
- "MGR 怎么设置主节点选举权重"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| node_list | string | 是 | | MGR 节点列表，逗号分隔 host:port |
| group_name | string | 否 | | 复制组 UUID（不填给格式建议） |

## 输出示例
```
[模式] 单主（Single-Primary）
[节点] 192.168.1.10:3306 / 192.168.1.11:3306 / 192.168.1.12:3306
[前置检查] server_id 唯一 / gtid_mode=ON / binlog=ON
[统一参数] group_replication_group_name / local_address / group_seeds / single_primary_mode=ON
[引导] 节点1 bootstrap_group=ON → START GROUP_REPLICATION
[加入] 节点2/3 START GROUP_REPLICATION
[权重] 主节点 member_weight=80
```

## 安全边界
- 本技能安全等级为 query（只读安全），仅生成方案与命令，不执行任何变更。
- 不引导 MGR、不修改实例配置、不安装插件、不启停服务。
- 异常时返回友好提示，不暴露原始报错栈，方案可审计。

## 禁用场景
- 不实际初始化引导 MGR 集群。
- 不修改线上实例配置、不写入 my.cnf。
- 不调用其他 Skill。

## 版本记录
- v1.0.0（2026-07-24）：新建。query + db-ops，MGR 部署方案生成（不执行）。
