# MySQL 常规非核心配置轻量修改

## 能力简介
本技能对 MySQL 运行动态参数执行单参数轻量修改（SET PERSIST 全局持久化 / SET SESSION 会话级），自动记录原值并生成回滚语句。内置参数安全校验，禁止修改核心破坏性参数。轻量化、自包含、不依赖其他 Skill。

## 适用场景
- 单个非核心参数临时调整（如 wait_timeout 从 28800 调为 600）
- 重置 max_connect_errors 避免账号被封锁
- 临时调整 tmp_table_size / sort_buffer_size 优化大查询
- 会话级参数快速变更（不影响其他会话）

## 触发话术
- "把wait_timeout改成600"
- "重置max_connect_errors"
- "调大tmp_table_size到64M"
- "会话级设置sort_buffer_size为4M"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| param_name | string | 是 | | 待修改的参数名（如 wait_timeout） |
| param_value | string | 是 | | 目标参数值（如 600） |
| scope | string | 否 | global | 修改范围：global（SET PERSIST）/ session（SET SESSION） |

## 输出示例
```
# 配置参数变更结果

> **实例**: prod-master:3306
> **操作**: 修改参数 wait_timeout (global, SET PERSIST)

| 参数 | 变更前 | 变更后 | 范围 | 状态 |
|------|--------|--------|------|------|
| wait_timeout | 28800 | 600 | global | ✓ 已生效 |

### 回滚命令
SET PERSIST wait_timeout = 28800;
```

## 安全边界
- 本技能安全等级为 modify，仅执行单参数动态轻量修改
- 内置参数黑名单，禁止修改核心破坏性参数
- 变更前记录原值，全程可追溯、可回滚
- 仅按需手动触发，单次执行耗时 ≤3s

## 禁用场景
- 不修改需重启生效的静态参数（innodb_buffer_pool_size 等）
- 不修改核心破坏性参数（sql_mode / 字符集 / 数据目录）
- 不修改认证与安全配置（validate_password 等）
- 不直接编辑 my.cnf 文件
- 不做负载画像调优（归 db-mysql-config-tune）

## 版本记录
- v1.0.0（2026-07-28）：按出厂标准化规范新建，覆盖单参数轻量修改能力
