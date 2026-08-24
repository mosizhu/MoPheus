# db-dm-cache-status

## 能力简介
达梦 Buffer 缓冲池缓存状态只读巡检技能。核心能力：通过 V$BUFFERPOOL、V$SYSSTAT、V$BUFFER_LRU_LAST 等视图查看 KEEP/RECYCLE/NORMAL 缓冲池命中率、脏页、读命中、空闲页与内存池使用，输出缓存健康度。适用场景：缓存命中率巡检、内存不足/抖动排查、KEEP/RECYCLE 池配置评估、性能问题前的缓存层诊断。禁用场景：不修改缓冲池参数、不执行实例启停、不调整 BUFFER/MAX_BUFFER、不采集业务数据。

## 适用场景
缓冲池命中率例行巡检、内存不足/缓存抖动导致的性能劣化排查、KEEP/RECYCLE 池使用评估、性能问题前的缓存层诊断。

## 触发话术
- 「查下达梦的 Buffer 缓存命中率和脏页情况」
- 「对 <host:port> 做一次缓存健康巡检，看 NORMAL/KEEP/RECYCLE 池」
- 「db-dm-cache-status：查看/巡检达梦缓冲池缓存状态」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-cache-status",
  "instance": "192.168.1.10:5236",
  "status": "ok",
  "read_only": true,
  "buffer_pools": [
    {"name": "NORMAL", "buf_size": 125000, "free": 3000, "hit_ratio_pct": 99.21, "dirty_est": 1200}
  ],
  "global_buf_hit_ratio_pct": 99.18,
  "health": "正常（命中率>99%）"
}
```

## 安全边界
只读安全（query）：仅执行 SELECT 查询，不修改任何数据与配置，无业务影响。

## 禁用场景
不修改缓冲池参数、不执行实例启停、不调整 BUFFER/MAX_BUFFER、不采集业务表数据。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
