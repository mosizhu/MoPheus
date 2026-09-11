#!/usr/bin/env bash
# 从当前环境导出配置到配置集仓库（脱敏）
# 用法: ./scripts/export.sh
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== 导出 Prometheus 规则 =="
cp /opt/prometheus/rules/*.yml prometheus/rules/
cp /opt/prometheus/config/prometheus.yml prometheus/prometheus.yml

echo "== 导出 Alertmanager 配置（脱敏 webhook URL）=="
sed 's|http://[^/]*:8080/api/v1/webhooks/jobs/[a-f0-9]*|http://<PLATFORM_HOST>:8080/api/v1/webhooks/jobs/<WEBHOOK_TOKEN>|g' \
  /opt/alertmanager/config/alertmanager.yml > alertmanager/alertmanager.yml

echo "== 导出 Agent 指令 =="
declare -A AGENTS=(
  [prom-controller]="c662874b-9202-43f1-be7a-75a30fb0f6aa"
  [prom-wecom-notifier]="a76257fc-61e4-4417-9c0b-e4dfdc310b58"
  [prom-archiver]="d0f84741-daf5-4a46-b308-eebbf007df36"
  [prom-health-check]="578431b7-2914-48c2-9852-77f11173efe6"
  [prom-dm-diagnose]="eb8fcbec-e063-469c-97f3-542f40b394a0"
  [prom-linux-diagnose]="ceab75ec-a03b-4f29-b924-e201d288c6fb"
  [prom-ob-diagnose]="ceea5ef2-494d-4951-8ef9-1d8dd35a4b01"
)
for name in "${!AGENTS[@]}"; do
  mopheus agent get "${AGENTS[$name]}" --output json 2>/dev/null | python3 -c "
import sys,json
d=json.load(sys.stdin)
inst=d.get('instructions') or ''
desc=d.get('description') or ''
out='## Agent: '+str(d.get('name',''))+' ('+str(d.get('id',''))+')\n'
out+='## Description: '+desc+'\n\n'+inst
open('agents/${name}.md','w').write(out)
"
done

echo "== 导出 Job 配置 =="
declare -A JOBS=(
  [prom-webhook-job]="23ba019c-78cf-4433-8b76-ef21954b3203"
  [prom-wecom-notifier-job]="33c1b04b-aff1-4c18-ba36-f1aa88c3f117"
  [prom-archive-job]="e8b40ec3-f21e-43fa-8389-91971035b8d9"
  [prom-health-check-job]="eae29e54-cfff-4590-a6e3-257a6a548407"
)
for name in "${!JOBS[@]}"; do
  mopheus job get "${JOBS[$name]}" --output json 2>/dev/null | python3 -c "
import sys,json
d=json.load(sys.stdin)
out={'name':d.get('name'),'description':d.get('description'),'triggerType':d.get('triggerType'),'triggerTypeName':d.get('triggerTypeName'),'actionType':d.get('actionType'),'actionConfig':d.get('actionConfig'),'goal':d.get('goal')}
json.dump(out, open('jobs/${name}.json','w'), ensure_ascii=False, indent=2)
"
done

echo "== 导出技能 =="
declare -A SKILLS=(
  [prom-alert-handling-linux]="901c12bd-5fc4-4c7c-9cf5-765167b985af"
  [prom-alert-handling-dm]="14506acd-cfae-4937-bc09-b3a5a06ec090"
  [prom-alert-handling-ob]="7984a33b-cd6f-4c12-ac2c-ae9c3b3decb1"
  [prom-alert-handling-postgres]="1846294f-15d9-4443-b302-37f58a6fafdc"
)
for name in "${!SKILLS[@]}"; do
  mopheus skill export "${SKILLS[$name]}" --output "/tmp/${name}" >/dev/null 2>&1
  rm -rf "skills/${name}"
  mv "/tmp/${name}" "skills/${name}"
done

echo "== 导出完成 =="
echo "提示: 检查 env/env.prod.json 是否包含敏感值（该文件已被 .gitignore 排除）"
