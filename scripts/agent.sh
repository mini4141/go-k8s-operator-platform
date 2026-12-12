#!/usr/bin/env bash
# Plays the AI agent: talks MCP (JSON-RPC over HTTP) to the platform MCP server, creates a
# tenant with create_tenant and polls tenant_status until it is Ready.
#   MCP_URL=http://localhost:18090/mcp scripts/agent.sh <tenant> <team>
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
NAME="${1:-team-beta}"; TEAM="${2:-search}"
MCP_URL="${MCP_URL:-http://localhost:18090/mcp}"
id=0
rpc() { # method params-json
  id=$((id + 1))
  local req="{\"jsonrpc\":\"2.0\",\"id\":$id,\"method\":\"$1\",\"params\":$2}"
  echo ">>> $req"
  local resp; resp="$(curl -sf -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' -d "$req" "$MCP_URL")"
  echo "<<< $resp"
  RESP="$resp"
}
text() { python -c "import json,sys; r=json.loads(sys.argv[1])['result']; print(r['content'][0]['text'])" "$RESP"; }

echo "# agent session against $MCP_URL ($(date -u +%FT%TZ))"
rpc initialize '{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"agent.sh","version":"1"}}'
curl -sf -o /dev/null -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","method":"notifications/initialized"}' "$MCP_URL"
rpc tools/list '{}'
echo; echo "## agent decides to create a tenant for team $TEAM"
rpc tools/call "{\"name\":\"create_tenant\",\"arguments\":{\"name\":\"$NAME\",\"team\":\"$TEAM\",\"cpu\":\"250m\",\"memory\":\"256Mi\"}}"
echo; echo "## agent polls tenant_status until Ready"
for _ in $(seq 1 60); do
  rpc tools/call "{\"name\":\"tenant_status\",\"arguments\":{\"name\":\"$NAME\"}}" >/dev/null
  phase="$(text | python -c "import json,sys; print(json.loads(sys.stdin.read().split('\n(api')[0]).get('phase',''))")"
  echo "tenant_status: phase=${phase:-<none>}"
  [ "$phase" = Ready ] && break
  sleep 3
done
echo "<<< $RESP"
echo; echo "## agent lists all tenants"
rpc tools/call '{"name":"list_tenants","arguments":{}}'
echo; echo "## tool result as the agent reads it"
text
[ "$phase" = Ready ]
