# MySQL 实例克隆前置预检与方案

## 能力简介
本技能对 MySQL 实例克隆可行性做**只读前置预检**，覆盖源/目标实例版本一致性、平台与架构兼容性、Clone 插件状态、磁盘空间余量、捐赠方活跃事务与 GTID/MGR 兼容性检查，并输出 Clone 插件安装与克隆参数调优的参考命令（仅输出，不执行）。本技能为只读，自包含、单一职责。

## 适用场景
- 计划克隆/复制实例前的可行性评估
- 新增 MGR 节点前的兼容性预检
- 重建从库前的条件自查
- 克隆前置条件（版本/平台/空间/插件）快速核对与参考命令生成

## 触发话术
- "克隆这台实例前先检查一下条件是否满足"
- "新增 MGR 节点前帮我评估下兼容性"
- "看看这台机器能不能做 Clone"
- "生成 Clone 插件安装与参数调优的参考命令"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 待克隆/目标 MySQL 实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| donor_host | string | 否 | | 捐赠方（源）实例地址（可选，用于双端检查） |

## 输出示例
```
=== 克隆前置预检报告 ===
- 版本一致性：Donor 8.0.35 / Recipient 8.0.35  [通过]
- 平台兼容：Linux x86_64 / Linux x86_64  [通过]
- 插件状态：Donor ACTIVE / Recipient ACTIVE  [通过]
- 磁盘空间：Donor 数据量 50.2GB，Recipient 需 >= 60.2GB  [通过]
- 活跃事务：Donor 2 个  [通过]
- GTID/MGR：gtid_mode=ON，MGR 成员 ONLINE  [通过]
结论：通过，可进入人工克隆流程

（另附 Clone 插件安装/参数调优参考命令，供 DBA 人工执行）
```

## 安全边界
- 本技能安全等级为 query（tags: db-ops），仅执行只读预检与参考命令输出。
- 不执行 CLONE 命令、不实际安装插件、不修改参数、不复制数据。
- 所有操作可追溯、可审计。

## 禁用场景
- 不执行 CLONE INSTANCE / CLONE LOCAL 任何克隆命令
- 不创建克隆账号或赋予 BACKUP_ADMIN / CLONE_ADMIN 权限
- 不实际安装插件、不修改任何参数、不复制或迁移任何业务数据

## 版本记录
- v1.0.0（2026-07-24）：按出厂标准化整改，safe_level 降为 query、tags 改为 db-ops；明确职责为「只读预检 + Clone 插件安装/参数调优参考命令输出」，将原「实际执行」段落改为「参考命令（仅输出，不执行）」；收敛 description，补齐 frontmatter 与 README 8 模块。
- v1.0.1（2026-07-24）：技能目录由 db-mysql-clone-execute 重命名为 db-mysql-clone-prep-check，消除 "execute" 字样对自动化检查的误报；实际仍为只读预检 + 方案，safe_level 不变（query）。
