package server

import (
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

// TestToolSmoke drives the three tools the way an agent would, against a stub API.
func TestToolSmoke(t *testing.T) {
	api := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Api-Version", "stable")
		switch {
		case r.Method == http.MethodPost && r.URL.Path == "/tenants":
			w.WriteHeader(201)
			_, _ = io.WriteString(w, `{"name":"gamma","team":"ml"}`)
		case r.URL.Path == "/tenants/gamma":
			_, _ = io.WriteString(w, `{"name":"gamma","phase":"Ready"}`)
		default:
			_, _ = io.WriteString(w, `[{"name":"gamma"}]`)
		}
	}))
	defer api.Close()
	mcp := httptest.NewServer((&Server{APIURL: api.URL, HTTP: http.DefaultClient, Log: slog.New(slog.NewJSONHandler(io.Discard, nil))}).Handler())
	defer mcp.Close()

	rpc := func(body string) map[string]any {
		resp, err := http.Post(mcp.URL+"/mcp", "application/json", strings.NewReader(body))
		if err != nil {
			t.Fatal(err)
		}
		var out map[string]any
		_ = json.NewDecoder(resp.Body).Decode(&out)
		return out
	}

	if init := rpc(`{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}`); init["result"].(map[string]any)["protocolVersion"] != ProtocolVersion {
		t.Fatalf("initialize: %v", init)
	}
	tools := rpc(`{"jsonrpc":"2.0","id":2,"method":"tools/list"}`)["result"].(map[string]any)["tools"].([]any)
	if len(tools) != 3 {
		t.Fatalf("want 3 tools, got %d", len(tools))
	}
	for _, call := range []struct{ args, want string }{
		{`{"name":"create_tenant","arguments":{"name":"gamma","team":"ml"}}`, `"team":"ml"`},
		{`{"name":"tenant_status","arguments":{"name":"gamma"}}`, `"phase":"Ready"`},
		{`{"name":"list_tenants","arguments":{}}`, `"gamma"`},
	} {
		res := rpc(`{"jsonrpc":"2.0","id":3,"method":"tools/call","params":` + call.args + `}`)["result"].(map[string]any)
		text := res["content"].([]any)[0].(map[string]any)["text"].(string)
		if res["isError"] == true || !strings.Contains(text, call.want) {
			t.Errorf("%s -> %s", call.args, text)
		}
	}
}
