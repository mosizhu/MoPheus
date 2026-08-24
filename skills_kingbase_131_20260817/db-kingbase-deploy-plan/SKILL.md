---
name: "db-kingbase-deploy-plan"
description: "Kingbase标准部署方案与检查清单技能。覆盖RPM/Docker安装、目录规划、kingbase.conf基线、initdb初始化、sys_hba.conf配置、部署后检查清单。依据操作系统与版本生成标准部署方案。适用场景：日常运维与故障排查中对应场景的查询/分析与方案输出。禁用场景：仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据"
version: "v1.0.0"
tags:
  - "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标Kingbase实例地址"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---

# Kingbase 标准部署方案与检查清单

## 一、安装方式对比

| 方式 | 适用场景 | 优点 | 缺点 |
|------|---------|------|------|
| RPM安装 | 生产环境标准部署 | 安装规范、易管理 | 需手动配置 |
| Docker容器 | 开发/测试/CI | 快速部署、环境一致 | 性能损耗 |
| 源码编译 | 特殊定制需求 | 完全可控 | 编译复杂、维护难 |
| 国产化适配 | 信创环境 | 兼容国产OS/CPU | 需验证驱动兼容 |

## 二、目录规划标准

### 2.1 推荐目录结构

```
/opt/kingbase/                    -- 安装目录（二进制+配置）
/opt/kingbase/Server/             -- 服务端程序
/opt/kingbase/Client/             -- 客户端工具
/data/kingbase/data/              -- 数据目录（PGDATA）
/data/kingbase/wal/               -- WAL日志（可符号链接）
/data/kingbase/archive/           -- WAL归档
/data/kingbase/backup/            -- 备份文件
/data/kingbase/log/               -- 运行日志
/var/log/kingbase/                -- 系统日志
```

### 2.2 磁盘配额建议

| 目录 | 用途 | RAID级别 | 最小空间 | IOPS要求 |
|------|------|---------|---------|---------|
| /opt/kingbase | 程序 | RAID 1 | 10 GB | 低 |
| /data/kingbase/data | 数据 | RAID 10/SSD | 3年预估×1.3 | 高 |
| /data/kingbase/wal | WAL | RAID 10/SSD | 数据量×0.2 | 极高 |
| /data/kingbase/archive | 归档 | RAID 5 | 数据量×0.5 | 中 |
| /data/kingbase/backup | 备份 | RAID 5/大容量 | 数据量×3 | 低 |

## 三、RPM 安装步骤

### 3.1 系统准备

```bash
# 创建kingbase用户和组
groupadd -g 2000 kingbase
useradd -u 2000 -g kingbase -d /home/kingbase -s /bin/bash kingbase

# 创建数据目录
mkdir -p /data/kingbase/{data,wal,archive,backup,log}
chown -R kingbase:kingbase /data/kingbase
chmod 700 /data/kingbase/data

# 配置防火墙
firewall-cmd --permanent --add-port=54321/tcp
firewall-cmd --reload

# 内核参数调优
cat >> /etc/sysctl.conf << 'EOF'
# Kingbase内核参数
kernel.shmmax = 34359738368
kernel.shmall = 8388608
kernel.sem = 50100 64128000 50100 1280
fs.file-max = 7672460
net.ipv4.ip_local_port_range = 9000 65535
net.core.rmem_max = 4194304
net.core.wmem_max = 4194304
vm.swappiness = 1
vm.dirty_ratio = 10
vm.dirty_background_ratio = 5
EOF
sysctl -p

# 资源限制
cat >> /etc/security/limits.conf << 'EOF'
kingbase soft nofile 65536
kingbase hard nofile 65536
kingbase soft nproc 65536
kingbase hard nproc 65536
kingbase soft memlock unlimited
kingbase hard memlock unlimited
EOF
```

### 3.2 安装RPM包

```bash
# 安装KingbaseES（以V8R6为例）
rpm -ivh KingbaseES-008-8.6.0-XXXX.x86_64.rpm

# 验证安装
rpm -qa | grep KingbaseES
ls -la /opt/kingbase/
```

### 3.3 初始化数据库

```bash
# 初始化数据目录
su - kingbase
export KINGBASE_HOME=/opt/kingbase/Server
export PATH=$KINGBASE_HOME/bin:$PATH

# initdb初始化（兼容Oracle模式）
initdb -U system -W -D /data/kingbase/data \
  --encoding=UTF8 --locale=C \
  --data-checksums \
  -c 'enable_oracle_compatible=on'

# 创建WAL符号链接
mv /data/kingbase/data/sys_wal /data/kingbase/wal
ln -s /data/kingbase/wal /data/kingbase/data/sys_wal
```

## 四、kingbase.conf 配置基线

```ini
# === 连接配置 ===
listen_addresses = '*'
port = 54321
max_connections = 300
superuser_reserved_connections = 10

# === 内存配置 ===
shared_buffers = 8GB
effective_cache_size = 24GB
work_mem = 16MB
maintenance_work_mem = 1GB
wal_buffers = 64MB
temp_buffers = 32MB

# === WAL配置 ===
wal_level = replica
max_wal_size = 4GB
min_wal_size = 1GB
checkpoint_timeout = 15min
checkpoint_completion_target = 0.9
archive_mode = on
archive_command = 'test ! -f /data/kingbase/archive/%f && cp %p /data/kingbase/archive/%f'
wal_keep_size = 1GB

# === 复制配置 ===
max_wal_senders = 10
max_replication_slots = 10
hot_standby = on
hot_standby_feedback = on

# === 查询优化 ===
max_parallel_workers_per_gather = 2
max_parallel_workers = 8
random_page_cost = 1.1
effective_io_concurrency = 200
default_statistics_target = 200

# === 日志配置 ===
logging_collector = on
log_directory = '/data/kingbase/log'
log_filename = 'kingbase-%Y-%m-%d_%H%M%S.log'
log_rotation_age = 1d
log_rotation_size = 100MB
log_min_duration_statement = 1000
log_checkpoints = on
log_connections = off
log_disconnections = off
log_line_prefix = '%m [%p] %u@%d %h %e '

# === 自动维护 ===
autovacuum = on
autovacuum_max_workers = 3
autovacuum_naptime = 1min
autovacuum_vacuum_threshold = 50
autovacuum_analyze_threshold = 50

# === Oracle兼容 ===
enable_oracle_compatible = on
ora_input_emptystr_isnull = off
```

## 五、sys_hba.conf 配置

```ini
# TYPE  DATABASE     USER     ADDRESS          METHOD
# 本地连接
local   all          all                       trust
# 复制连接（仅限复制网段）
host    replication   replica   10.0.1.0/24     scram-sha-256
# 应用连接
host    all          app_user  10.0.2.0/24     scram-sha-256
# 管理连接
host    all          system    10.0.0.0/24     scram-sha-256
# 禁止其他
host    all          all       0.0.0.0/0       reject
```

## 六、Docker 部署方案

```yaml
# docker-compose.yml
version: '3.8'
services:
  kingbase:
    image: kingbase/kingbase:v8r6-latest
    container_name: kingbase-v8r6
    environment:
      - KINGBASE_USER=system
      - KINGBASE_PASSWORD=YourStrong!Passw0rd
      - KINGBASE_DB=prod
      - ENABLE_ORACLE_COMPATIBLE=on
    ports:
      - "54321:54321"
    volumes:
      - kingbase_data:/var/lib/kingbase/data
      - kingbase_wal:/var/lib/kingbase/wal
      - kingbase_archive:/var/lib/kingbase/archive
      - kingbase_backup:/var/lib/kingbase/backup
    deploy:
      resources:
        limits:
          memory: 16G
          cpus: '8'

volumes:
  kingbase_data:
  kingbase_wal:
  kingbase_archive:
  kingbase_backup:
```

## 七、部署后检查清单

```sql
-- 1. 验证版本与兼容模式
SELECT version();
SHOW enable_oracle_compatible;

-- 2. 验证数据库列表
SELECT datname, encoding, datctype FROM sys_database;

-- 3. 验证关键参数
SELECT name, setting, source
FROM sys_settings
WHERE name IN ('shared_buffers', 'max_connections', 'wal_level',
               'max_wal_senders', 'listen_addresses', 'port');

-- 4. 验证数据目录与WAL位置
SHOW data_directory;
SELECT name, setting FROM sys_settings
WHERE name IN ('wal_level', 'archive_mode', 'archive_command');

-- 5. 验证日志配置
SELECT name, setting FROM sys_settings
WHERE name LIKE 'log%';

-- 6. 验证连接与认证
SELECT type, database, user_name, auth_method
FROM sys_hba_file_rules
ORDER BY line_number;

-- 7. 验证数据完整性
-- 在每个数据库执行
SELECT sys_size_pretty(sys_database_size(current_database()));

-- 8. 验证服务状态
SELECT sys_is_in_recovery();
SELECT now() - sys_postmaster_start_time() AS uptime;
```
