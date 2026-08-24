# db-dm-mal-link-check

## 能力简介
达梦数据守护（Data Watch）MAL 链路与同步复制链路的只读健康检查技能。通过查询 V$DMMAL_INFO、V$RAPPLY_STATUS / V$RAPPLY_LSN_INFO / V$RAPPLY_LOG、V$DM_ARCH_STATUS / V$ARCHIVED_LOG、V$WATCHER / V$DMWATCHER 等动态性能视图，校验 MAL 通信链路、备库 redo 应用进度与 LSN 差距、归档同步状态与守护进程健康，综合输出链路健康度、同步延迟（LSN Gap）与脑裂风险点。

## 适用场景
- Data Watch 主备链路日常巡检
- 主备同步延迟排查与根因定位
- 计划内切换前的链路一致性确认
- 守护进程（dmwatcher/dmmonitor）异常初诊
- 容灾演练前置链路检查

## 触发话术
- “帮我检查一下达梦主备的 MAL 链路和同步状态”
- “达梦 Data Watch 同步延迟多少？链路健康吗？”
- “切换前确认一下主备链路和脑裂风险”
- “备库归档同步停了，排查一下链路”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
| --- | --- | --- | --- | --- |
| instance_host | string | 是 | 空 | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

> 主库与备库需分别连接执行，跨库比对请以 instance_host 区分角色。

## 输出示例
```
【MAL 链路检查】host=10.0.0.11:5236
- MAL 链路数: 2，异常链路: 0
- 链路明细: MAL_DW1 -> DM2@10.0.0.12:5237 [OK]
- 守护状态: DW1 DW_STATUS=OPEN DW_MODE=AUTO
【同步延迟】
- 主库 CUR_LSN=128945，备库 FLUSH_LSN=128945
- LSN_GAP=0，归档类型=REALTIME
- 结论: 健康(≈0)
【脑裂风险】
- 确认监视器: 已配置   自动切换: AUTO
- 风险点: 无
```

## 安全边界
- 纯只读诊断，仅执行 SELECT 与动态性能视图查询。
- 不执行主备切换、不修改 MAL/归档/守护配置。
- 不重建备库、不停止守护进程或实例。
- 跨库比对需分别连接主/备，结果以 instance_host 区分，避免误读角色。

## 禁用场景
- 不执行主备切换、不修改 MAL/归档/守护配置
- 不重建备库、不停止守护进程或实例
- 仅只读诊断，不触发任何写操作

## 版本记录
- v1.0.0（2026-08-15）：出厂预置首版，覆盖 MAL 链路、redo 应用、归档同步、守护进程与脑裂风险只读诊断。
