# db-dm-log-level-adjust

## 能力简介
达梦轻量日志参数微调技能。核心能力：对 SVR_LOG、SVR_LOG_FILE_NUM、SVR_LOG_FILE_SIZE、SVR_LOG_BUF_SIZE、LOG_BUF_SIZE 等日志与异步刷盘相关动态参数执行 SP_SET_PARA_VALUE / ALTER SYSTEM SET 轻量调整，自动记录原值并生成回滚语句。适用场景：系统诊断日志开关调整、SQL日志开关临时开启、日志滚动参数微调、日志写入缓冲临时调整。禁用场景：不修改影响业务的非日志参数（内存池/连接数/优化器/字符集等）、不修改安全与认证配置、不直接编辑 dm.ini、不修改需重启生效且未在变更窗口内的核心参数。

## 适用场景
系统诊断日志开关临时开启、SQL日志开关调整、日志文件轮转数量/大小微调、日志写入缓冲临时调整。

## 触发话术
- 「临时打开达梦的系统诊断日志 SVR_LOG」
- 「把 <host:port> 的日志轮转文件数和大小调一下」
- 「db-dm-log-level-adjust：微调达梦日志/异步刷盘参数」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-log-level-adjust",
  "instance": "192.168.1.10:5236",
  "status": "ok",
  "changed": [
    {"para": "SVR_LOG", "old_value": "0", "new_value": "1", "rollback": "CALL SP_SET_PARA_VALUE(1,'SVR_LOG',0);"}
  ],
  "note": "日志参数已在线调整，原值与回滚语句已记录"
}
```

## 安全边界
修改安全（modify）：仅限动态日志/异步刷盘参数（IS_DYNAMIC=1）的轻量调整；每次变更原子、可回滚，需记录原值与回滚语句并在业务低峰执行；不直接编辑 dm.ini；禁止触及内存/连接/优化器/安全等核心参数。

## 禁用场景
不修改影响业务的非日志参数（BUFFER/MAX_SESSIONS/OPTIMIZER_MODE/CHARSET 等）、不修改安全与认证配置、不直接编辑 dm.ini、不修改需重启生效且未在变更窗口内的核心参数。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
