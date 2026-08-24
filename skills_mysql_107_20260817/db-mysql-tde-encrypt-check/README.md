# MySQL TDE 静态加密与 keyring 检查 说明文档

## 能力简介
本技能检查 MySQL 静态数据加密（TDE）与 keyring 密钥管理状态：表空间加密状态、keyring 插件与 master key 状态、密钥生命周期合规情况，并给出整改建议。master key 轮换、keyring 重新初始化等破坏性动作仅检查与建议，不执行。

## 适用场景
- 静态数据加密合规核查
- 等保2.0 / PIPL 加密项预检
- 密钥管理评估

## 触发话术
- "检查一下MySQL的表空间加密开了没有"
- "看看keyring密钥插件状态"
- "评估一下静态加密合规情况"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 MySQL 实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL 实例端口 |

## 输出示例
```
### TDE 加密检查报告
- keyring 插件: keyring_file 已加载
- 已加密表: 12 张 / 未加密表: 8 张（建议加密敏感表）
- master key: 状态正常
- 密钥生命周期: 未见定期轮换策略（建议建立）
### 整改建议
1. 对含 PII 的未加密表执行 ALTER TABLE ... ENCRYPTION='Y'
2. 定期执行 ALTER INSTANCE ROTATE INNODB MASTER KEY（建议由密钥流程驱动）
```

## 安全边界
- 本技能安全等级为 query，仅执行只读检查。
- 不执行 master key 轮换、不重新初始化 keyring、不重建加密表空间。
- 所有操作可追溯、可审计。

## 禁用场景
- 不执行破坏性密钥/加密变更（仅检查与建议）。
- 不处理 OS 级密钥文件。
- 不调用其他 Skill。

## 版本记录
- v1.0.0（2026-07-24）：新建。TDE 静态加密/keyring 检查与建议单一职责技能，safe_level=query，tags=db-security。
