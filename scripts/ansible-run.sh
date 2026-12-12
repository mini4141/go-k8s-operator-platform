#!/usr/bin/env bash
# Run the node prerequisite playbook against the kind node twice (second run proves idempotency).
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
OUT="${1:-proof/phase1-local/logs/ansible-apply.txt}"
docker build -q --label "$LABEL" -t gkop/ansible:2.22 -f ansible/ansible.Dockerfile ansible >/dev/null
run() { docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v "$(winpath "$ROOT/ansible"):/ansible:ro" gkop/ansible:2.22 -i inventory.yml node-prereqs.yml; }
{ echo "### run 1"; run; echo; echo "### run 2 (idempotency: expect changed=0)"; run; } 2>&1 | tee "$OUT"
tail -3 "$OUT" | grep -q 'changed=0' || { echo "second run changed something" >&2; exit 1; }
