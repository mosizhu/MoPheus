# MySQL 标准部署方案与检查清单

## 能力简介
本技能根据操作系统与版本生成标准部署方案：二进制/RPM/Docker 三种安装方式、目录规划、my.cnf 基线、初始化与启停步骤、部署后检查清单。本技能为只读方案（query 级），不直接安装。自包含、单一职责。

## 适用场景
- 新实例标准化部署规划
- 容器化部署评估
- 目录与参数基线统一

## 触发话术
- "给我一套 MySQL 8.0 在 CentOS 上的 RPM 部署方案"
- "用 Docker 部署 MySQL 怎么规划目录"
- "新实例部署后要做哪些检查"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| os_type | string | 是 | | 操作系统类型：linux-rpm / linux-binary / docker / generic |
| mysql_version | string | 是 | | 目标MySQL版本（如 8.0.36 / 5.7.44） |

## 输出示例
```
os_type: linux-rpm, mysql_version: 8.0.36
━━━━━━━━━━━━━━━━━
目录规划: /data/mysql/{data,binlog,redo,tmp,logs}
my.cnf基线: server-id/datadir/log_bin/innodb_buffer_pool_size/...
安装方式(RPM):
  yum install -y mysql-community-server-8.0.36
  systemctl enable --now mysqld
部署后检查: 启动/版本/目录权限/server_id/log_bin/安全基线
注意: 仅输出方案，不直接安装
```

## 安全边界
- 本技能安全等级为 query（tags: db-ops），仅输出方案与检查清单。
- 不直接执行安装、不修改现有实例、不自动初始化数据目录。

## 禁用场景
- 不直接执行安装（yum/apt/docker run/mysqld --initialize）
- 不修改现有实例
- 不自动初始化数据目录

## 版本记录
- v1.0.0（2026-07-24）：新建。按出厂标准化落地，单一职责「标准部署方案/检查清单」（query/db-ops），覆盖二进制/RPM/Docker、目录规划、my.cnf 基线、初始化启停与部署后检查，不直接安装。
