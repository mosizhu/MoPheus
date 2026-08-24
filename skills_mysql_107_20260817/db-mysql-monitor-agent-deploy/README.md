# MySQL 监控采集代理部署配置生成与预检 说明文档

## 能力简介
根据实例信息生成 mysqld_exporter（Prometheus+Grafana 体系）或 PMM Client 的标准化部署配置与启动命令，并对部署前置条件做只读预检（scrape 端口占用、exporter 专用只读账号权限、目标实例与监控端网络连通性），输出 Grafana 数据源接入要点。不自动拉起或常驻任何进程。

## 适用场景
- 新建/扩容 MySQL 实例后接入 Prometheus+Grafana 或 PMM 监控体系
- 需要标准化、可复用的监控采集部署清单与连通性预检

## 触发话术
- "帮新实例接一下 Prometheus 监控，生成 exporter 部署配置"
- "给我一份 mysqld_exporter 的 Docker/systemd 部署清单"
- "把这套 MySQL 接入 PMM，输出接入命令"
- "部署监控采集前帮我做下端口和账号预检"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| monitor_type | string | 否 | prometheus | 监控体系：prometheus 或 pmm |
| scrape_port | integer | 否 | 9104 | exporter 暴露端口 |
| deploy_mode | string | 否 | docker | 部署形态：docker 或 systemd |
| exporter_user | string | 否 | exporter | exporter 专用只读账号名 |

## 输出示例
```
监控体系: prometheus
部署形态: docker
scrape 端口: 9104 (预检: 未占用 ✅)
exporter 账号: exporter@127.0.0.1 (预检: 权限 PROCESS/REPLICATION CLIENT/SELECT ✅)
部署清单:
  docker run -d --name mysqld-exporter -p 9104:9104 \
    -e DATA_SOURCE_NAME='exporter:***@(127.0.0.1:3306)/' \
    prom/mysqld-exporter:latest
Prometheus 抓取: - targets: ['<exporter_host>:9104']
Grafana: 数据源类型 Prometheus，推荐看板 id 7362
```

## 安全边界
- 本技能安全等级为 query，仅生成部署清单、配置模板与只读预检结果
- 不修改业务数据、不调整实例运行参数、不创建或修改业务账号
- 不自动拉起或常驻 exporter/PMM 进程；实际部署由人工在维护窗口执行
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不自动拉起或常驻 exporter/PMM 进程（仅输出部署清单与启动命令）
- 不修改业务数据、不调整实例运行参数
- 监控方案整体设计归 monitor-plan；告警阈值配置归 alert-rule

## 版本记录
- 2026-08-17 初版：新增监控采集代理部署配置生成与连通性预检能力，补齐 Prometheus+Grafana/PMM 监控体系中"采集端部署"缺口（monitor-plan 仅覆盖方案设计）。
