---
name: "db-mysql-monitor-agent-deploy"
description: "MySQL 监控采集代理（mysqld_exporter / PMM Client）部署配置生成与连通性预检技能。核心能力：根据实例信息生成 mysqld_exporter 部署清单（systemd/Docker 单元、exporter 专用只读账号授权、scrape 端口与指标采集项、Prometheus 抓取配置、Grafana 数据源接入要点）或 PMM Client 接入命令，并对部署前置条件做只读预检（scrape 端口是否占用、exporter 账号权限是否足够、目标实例与监控端网络连通性）。适用场景：新建/扩容 MySQL 实例后接入 Prometheus+Grafana 或 PMM 监控体系、需要标准化监控采集部署清单与预检时触发。禁用场景：不自动拉起或常驻 exporter/PMM 进程（仅输出部署清单与启动命令，由人工在维护窗口执行）、不修改业务数据、不调整实例运行参数；监控方案整体设计归 monitor-plan，告警阈值配置归 alert-rule。"
version: "v1.0.0"
tags: "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL实例地址（host:port）"
  - name: "monitor_type"
    type: "string"
    required: false
    default: "prometheus"
    desc: "监控体系：prometheus(Prometheus+Grafana) 或 pmm(PMM Client)"
  - name: "scrape_port"
    type: "integer"
    required: false
    default: 9104
    desc: "exporter 暴露端口，默认9104"
  - name: "deploy_mode"
    type: "string"
    required: false
    default: "docker"
    desc: "部署形态：docker 或 systemd"
  - name: "exporter_user"
    type: "string"
    required: false
    default: "exporter"
    desc: "exporter 专用只读账号名"
support_db: "mysql"
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 监控采集代理部署配置生成与预检

本技能为轻量化运维设计技能，生成 mysqld_exporter / PMM Client 的标准化部署配置与启动命令，并对部署前置条件做只读预检。不自动拉起或常驻任何进程，不修改业务数据，所有实际部署由人工在维护窗口按输出 runbook 执行。

## 核心能力
- 生成 mysqld_exporter（Prometheus 体系）或 PMM Client 的部署清单与采集配置
- 对部署前置条件做只读预检：scrape 端口占用、exporter 账号权限、网络连通性
- 输出 Grafana 数据源接入要点与标准化启动命令

## 适用场景
- 新建/扩容 MySQL 实例后接入 Prometheus+Grafana 或 PMM 监控体系
- 需要标准化、可复用的监控采集部署清单与连通性预检

## 禁用场景 / 安全边界
- 不自动拉起或常驻 exporter/PMM 进程（仅输出部署清单与启动命令）
- 不修改业务数据、不调整实例运行参数、不创建或修改业务账号
- 监控方案整体设计归 monitor-plan，告警阈值配置归 alert-rule
- 仅按需手动触发，低耦合、自包含

## 一、部署前置只读预检

```sql
-- 1) 确认 exporter 专用只读账号权限是否足够（PROCESS/REPLICATION CLIENT/SELECT）
SHOW GRANTS FOR 'exporter'@'127.0.0.1';
-- 2) 确认采集所需权限
SELECT user, host, Process_priv
FROM mysql.user WHERE user = 'exporter';
-- 3) 探测状态可采集性
SHOW GLOBAL STATUS LIKE 'Uptime';
SHOW GLOBAL STATUS LIKE 'Queries';
```

> 网络/端口预检建议在部署主机执行（本技能仅输出建议命令，不做远程探测）：
> `ss -ltnp | grep :9104` 确认 scrape 端口未被占用；
> `telnet <mysql_host> 3306` 确认实例可达。

## 二、mysqld_exporter 部署清单生成（Prometheus 体系）

### 2.1 exporter 专用只读账号授权（建议命令，人工执行）

```sql
-- 创建仅具备采集所需最小权限的账号
CREATE USER 'exporter'@'127.0.0.1' IDENTIFIED BY '替换为强密码' WITH MAX_USER_CONNECTIONS 3;
GRANT PROCESS, REPLICATION CLIENT, SELECT ON *.* TO 'exporter'@'127.0.0.1';
FLUSH PRIVILEGES;
```

### 2.2 Docker 部署单元（输出模板，人工执行）

```bash
# 默认 scrape 端口 9104
docker run -d --name mysqld-exporter \
  -p 9104:9104 \
  -e DATA_SOURCE_NAME='exporter:强密码@(127.0.0.1:3306)/' \
  prom/mysqld-exporter:latest
```

### 2.3 systemd 部署单元（输出模板，人工执行）

```ini
# /etc/systemd/system/mysqld-exporter.service
[Unit]
Description=MySQL Exporter
After=network.target
[Service]
Environment="DATA_SOURCE_NAME=exporter:强密码@(127.0.0.1:3306)/"
ExecStart=/usr/local/bin/mysqld_exporter --web.listen-address=:9104
Restart=on-failure
[Install]
WantedBy=multi-user.target
```

### 2.4 Prometheus 抓取配置片段（输出模板）

```yaml
- job_name: 'mysql'
  static_configs:
    - targets: ['<exporter_host>:9104']
```

### 2.5 Grafana 数据源接入要点
- 数据源类型：Prometheus，URL 指向 Prometheus 服务
- 推荐看板：官方 MySQL Overview（dashboard id 7362）+ 自定义 QPS/连接数/复制延迟面板
- 采集项基线：mysql_up、mysql_global_status_queries、threads_connected、mysql_slave_status_seconds_behind_master、mysql_global_status_innodb_buffer_pool_reads

## 三、PMM Client 接入命令生成（PMM 体系）

```bash
# 在目标实例主机安装并接入 PMM Server（输出模板，人工执行）
pmm-admin config --server-url=https://admin:密码@<pmm_server>:8443
pmm-admin add mysql --username=exporter --password=强密码 --query-source=perfschema <instance_host>
```

> PMM 通过 perfschema / slow query 采集，接入前建议确认 slow-log-switch 已开启慢查询采集。

## 四、异常处理与边界
- 实例不可达时返回连接错误信息，不输出原始异常堆栈
- 端口/权限预检失败时给出明确修复建议，不自动修改
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用
- 全部为部署清单与建议命令，不自动拉起进程、不修改业务数据
