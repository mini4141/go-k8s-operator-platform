#!/usr/bin/env bash
# Start Jenkins in a container, let it run the platform-ci pipeline (ci/Jenkinsfile) once,
# save the console log and screenshots, then remove the container.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
P=proof/phase1-local
mkdir -p "$P/logs" "$P/screenshots"
docker build -q --label "$LABEL" -t gkop/jenkins:2.580.3 ci/jenkins >/dev/null
docker rm -f gkop-jenkins >/dev/null 2>&1 || true
docker run -d --name gkop-jenkins --label "$LABEL" -p 18081:8080 --group-add 0 \
  -v /var/run/docker.sock:/var/run/docker.sock -v "$(winpath "$ROOT"):/repo:ro" gkop/jenkins:2.580.3 >/dev/null
trap 'docker rm -f gkop-jenkins >/dev/null 2>&1 || true' EXIT
wait_for "jenkins" 150 curl -sf http://localhost:18081/login
log "waiting for the pipeline run"
state=waiting
for _ in $(seq 1 240); do
  state="$(curl -sf http://localhost:18081/job/platform-ci/lastBuild/api/json 2>/dev/null | python -c "import json,sys; d=json.load(sys.stdin); print('building' if d['building'] else d['result'])" 2>/dev/null || echo waiting)"
  [ "$state" != building ] && [ "$state" != waiting ] && break
  sleep 5
done
curl -sf http://localhost:18081/job/platform-ci/lastBuild/consoleText > "$P/logs/jenkins-run.txt"
tail -5 "$P/logs/jenkins-run.txt"
[ "$state" = SUCCESS ] || { echo "Jenkins build result: $state" >&2; exit 1; }
bash scripts/playwright.sh "$ROOT/$P/screenshots" \
  '[{"url":"http://host.docker.internal:18081/job/platform-ci/","out":"03-ci.png","wait":4000},{"url":"http://host.docker.internal:18081/job/platform-ci/1/console","out":"03c-jenkins-console.png","wait":3000}]'
docker image rm gkop/ci-test:jenkins gkop/tenant-operator:jenkins gkop/platform-api:jenkins gkop/platform-mcp:jenkins gkop/tenant-app:jenkins >/dev/null 2>&1 || true
