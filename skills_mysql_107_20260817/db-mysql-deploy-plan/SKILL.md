---
name: "db-mysql-deploy-plan"
description: "MySQL标准部署方案与检查清单技能（只读方案）。核心能力：根据操作系统与版本生成标准部署方案——二进制/RPM/Docker三种安装方式、目录规划、my.cnf基线、初始化与启停步骤、部署后检查清单。适用场景：新实例标准化部署规划、容器化部署评估、目录与参数基线统一。禁用场景：不直接执行安装（不运行yum/apt/docker run/mysqld --initialize）、不修改现有实例、不自动初始化数据目录；仅输出方案与检查清单，由运维按流程执行。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "os_type"
    type: "string"
    required: true
    default: ""
    desc: "操作系统类型：linux-rpm / linux-binary / docker / generic"
  - name: "mysql_version"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL版本（如 8.0.36 / 5.7.44）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 标准部署方案与检查清单

> 根据操作系统与版本生成标准部署方案：二进制/RPM/Docker 安装、目录规划、my.cnf 基线、初始化与启停、部署后检查清单。本技能为 query 级方案，不直接安装。自包含。

## 核心能力
- 单一职责：标准部署方案与检查清单生成（只读方案）。

## 适用场景
- 新实例标准化部署规划、容器化部署评估、目录与参数基线统一。

## 禁用场景 / 安全边界
- 不直接执行安装（不运行 yum/apt/docker run/mysqld --initialize）、不修改现有实例、不自动初始化数据目录。
- 仅输出方案与检查清单，由运维按流程执行；单次生成耗时 ≤3s。

## 目录规划基线

```
/data/mysql/
  data/          # datadir
  binlog/        # log_bin 目录
  redo/          # innodb_redo（8.0.30+）
  relay/         # 从库 relay log
  tmp/           # tmpdir
  logs/          # error/slow log
/etc/my.cnf      # 配置文件
```

## my.cnf 基线（通用，按版本微调）

```ini
[mysqld]
server-id = <唯一ID>
datadir = /data/mysql/data
socket = /data/mysql/data/mysql.sock
port = 3306
character_set_server = utf8mb4
default_authentication_plugin = mysql_native_password   # 8.0 视需要
log_bin = /data/mysql/binlog/mysql-bin
binlog_format = ROW
binlog_expire_logs_seconds = 604800
innodb_buffer_pool_size = <物理内存50-75%>
innodb_io_capacity = 2000          # SSD
max_connections = 800
slow_query_log = ON
long_query_time = 1
```

## 安装方式方案

### RPM（linux-rpm）
```bash
# 仅输出命令，不执行
yum install -y mysql-community-server-<mysql_version>
systemctl enable mysqld
systemctl start mysqld
# 初始密码: grep 'temporary password' /var/log/mysqld.log
```

### 二进制（linux-binary）
```bash
groupadd mysql; useradd -r -g mysql mysql
tar -xzf mysql-<mysql_version>-linux-glibc2.17-x86_64.tar.gz -C /usr/local
ln -s /usr/local/mysql-<mysql_version> /usr/local/mysql
/usr/local/mysql/bin/mysqld --initialize --user=mysql --basedir=/usr/local/mysql --datadir=/data/mysql/data
```

### Docker（docker）
```bash
docker run -d --name mysql80 -p 3306:3306 \
  -v /data/mysql/data:/var/lib/mysql \
  -e MYSQL_ROOT_PASSWORD='<pwd>' \
  mysql:<mysql_version> \
  --character-set-server=utf8mb4 --innodb-buffer-pool-size=2G
```

## 部署后检查清单

| 检查项 | 命令/方式 | 通过标准 |
|--------|----------|----------|
| 实例启动 | `systemctl status mysqld` / `docker ps` | active/Up |
| 版本正确 | `SELECT VERSION();` | 匹配目标版本 |
| 目录权限 | `ls -ld /data/mysql/*` | mysql 属主 |
| 复制参数 | `SHOW VARIABLES LIKE 'server_id'` | 非空且唯一 |
| 备份开关 | `SHOW VARIABLES LIKE 'log_bin'` | ON |
| 安全基线 | 删除匿名账号、root 限本机 | 通过 |

## 异常处理
- 本技能仅生成方案与检查清单，不发起连接、不暴露原始报错栈。
