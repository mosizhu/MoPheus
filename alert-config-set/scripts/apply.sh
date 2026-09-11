#!/usr/bin/env bash
# 将配置集应用到目标 Mopheus 平台
# 用法: ./scripts/apply.sh <workspace-export-dir>
# 前置: 目标端已 clone 本仓库，并已填写 env/env.prod.json
set -euo pipefail
cd "$(dirname "$0")/.."

EXPORT_DIR="${1:?用法: ./scripts/apply.sh <workspace-export-dir>}"

echo "== 1. 导入平台对象（agents/jobs/skills/teams）=="
# 若已有 workspace export 目录，用原生 import
if [ -d "$EXPORT_DIR" ]; then
  mopheus workspace import "$EXPORT_DIR" --force
else
  echo "未提供 workspace export 目录，跳过平台对象导入"
  echo "提示: 可用 mopheus workspace export <dir> 从源环境导出"
fi

echo "== 2. 部署 Prometheus 规则 =="
cp prometheus/rules/*.yml /opt/prometheus/rules/
cp prometheus/prometheus.yml /opt/prometheus/config/prometheus.yml
echo "  提示: 需 reload Prometheus 生效 (kill -HUP 或 API reload)"

echo "== 3. 部署 Alertmanager 配置 =="
# 用 env.prod.json 中的实际值替换占位符
PLATFORM_HOST=$(python3 -c "import json;print(json.load(open('env/env.prod.json'))['PLATFORM_HOST'])")
PROMETHEUS_JOB_WEBHOOK_URL=$(python3 -c "import json;print(json.load(open('env/env.prod.json'))['PROMETHEUS_JOB_WEBHOOK_URL'])")
sed "s|<PLATFORM_HOST>|${PLATFORM_HOST}|g; s|<WEBHOOK_TOKEN>|${PROMETHEUS_JOB_WEBHOOK_URL##*/}|g" \
  alertmanager/alertmanager.yml > /opt/alertmanager/config/alertmanager.yml
echo "  提示: 需 reload Alertmanager 生效"

echo "== 4. 配置环境变量 =="
WECOM_WEBHOOK_URL=$(python3 -c "import json;print(json.load(open('env/env.prod.json'))['WECOM_WEBHOOK_URL'])")
WECOM_NOTIFIER_JOB_WEBHOOK_URL=$(python3 -c "import json;print(json.load(open('env/env.prod.json'))['WECOM_NOTIFIER_JOB_WEBHOOK_URL'])")
echo "  提示: 手动执行 mopheus agent env set <wecom-notifier-id> --env '{\"WECOM_WEBHOOK_URL\":\"${WECOM_WEBHOOK_URL}\"}'"
echo "  提示: 手动执行 mopheus agent env set <prometheus-controller-id> --env '{\"WECOM_NOTIFIER_WEBHOOK_URL\":\"${WECOM_NOTIFIER_JOB_WEBHOOK_URL}\"}'"

echo "== 5. 配置数据库连接 =="
echo "  提示: 手动用 swissql connections add 注册 DM/OB 连接（凭据在 db-connections/connections.prod.json）"

echo "== 应用完成 =="
echo "后续: 验证告警链路（触发测试告警 → 检查工单 → 检查企业微信推送）"
