# db-dm-os-monitor

## 能力简介
达梦实例所在主机 OS 资源只读监控技能。核心能力：结合达梦视图（V$SYSTEMINFO、V$CPU、V$MEM_POOL、V$THREADS、V$FILESTAT）与可选 OS 命令（top/free/df/iostat）采集 CPU、内存、磁盘、IO 资源使用，并关联数据库线程与数据文件 IO，只读展示。适用场景：主机资源巡检、CPU/内存/磁盘瓶颈定位、数据库线程与 OS 资源关联分析、容量预警前的资源快照。禁用场景：不修改任何配置、不执行实例启停、不写入/清理文件、不对业务表做写操作。

## 适用场景
主机资源例行巡检、CPU/内存/磁盘瓶颈定位、数据库线程与 OS 资源关联分析、容量预警前的资源快照采集。

## 触发话术
- 「看下达梦所在主机的 CPU/内存/磁盘/IO 资源情况」
- 「对 <host:port> 做一次 OS 资源监控，关联数据库线程」
- 「db-dm-os-monitor：查看/监控达梦实例主机资源」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-os-monitor",
  "instance": "192.168.1.10:5236",
  "status": "ok",
  "read_only": true,
  "cpu": {"cores": 8, "avg_use_pct": 23.5},
  "mem": {"total_mb": 32768, "db_used_mb": 8192, "os_free_mb": 4096},
  "disk": {"data_pct": 61, "arch_pct": 44},
  "top_threads": [{"name": "IO", "cpu_use": 12.3}],
  "health": "正常"
}
```

## 安全边界
只读安全（query）：达梦语句均为 SELECT 只读查询；OS 命令仅使用 top/free/df/iostat 等只读监控命令，不写入/清理任何文件，对实例与主机无副作用。

## 禁用场景
不修改任何配置、不执行实例启停、不写入/清理文件、不对业务表做写操作、OS 命令仅在具备主机只读采集权限时执行。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
