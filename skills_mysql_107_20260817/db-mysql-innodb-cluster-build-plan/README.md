# MySQL InnoDB Cluster 部署方案生成 说明文档

## 能力简介
本技能为方案/命令生成类技能（query 级），用于生成 MySQL InnoDB Cluster 部署方案，基于 MGR + MySQL Router 架构，产出成员节点配置、AdminAPI（dba.createCluster）步骤、MySQL Router 引导与路由配置方案。仅产出部署方案与命令，不直接执行。

## 适用场景
- 规划基于 MGR + MySQL Router 的 InnoDB Cluster 部署。
- 生成成员节点配置与 AdminAPI 操作命令。
- 设计 MySQL Router 引导与路由端口配置。

## 触发话术
- "帮我规划一套 InnoDB Cluster 部署"
- "生成 MySQL Shell 创建 MGR 集群的命令"
- "InnoDB Cluster 怎么配置 MySQL Router"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| node_list | string | 是 | | InnoDB Cluster 节点列表，逗号分隔 host:port（建议 3 节点） |

## 输出示例
```
[节点] 192.168.1.10:3306 / 192.168.1.11:3306 / 192.168.1.12:3306
[前置] server_id 唯一 / gtid_mode=ON / log_bin=ON
[AdminAPI] dba.createCluster('myCluster') → addInstance x2 → status()
[Router] mysqlrouter --bootstrap ... 端口 RW 6446 / RO 6447
```

## 安全边界
- 本技能安全等级为 query（只读安全），仅生成方案与命令，不执行任何变更。
- 不初始化集群、不安装 Router、不修改实例、不启停服务。
- 异常时返回友好提示，不暴露原始报错栈，方案可审计。

## 禁用场景
- 不实际初始化集群、不安装 Router。
- 不修改线上实例配置、不启停服务。
- 不调用其他 Skill。

## 版本记录
- v1.0.0（2026-07-24）：新建。query + db-ops，InnoDB Cluster 部署方案生成（不执行）。
