// Package server is a small MCP server (JSON-RPC 2.0 over streamable HTTP, JSON responses)
// with three tools that call the tenant REST API.
package server

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"time"
)

// ProtocolVersion is the MCP revision this server speaks.
const ProtocolVersion = "2025-06-18"

// Server answers POST /mcp.
type Server struct {
	APIURL string
	HTTP   *http.Client
	Log    *slog.Logger
}

type rpcRequest struct {
	JSONRPC string          `json:"jsonrpc"`
	ID      json.RawMessage `json:"id,omitempty"`
	Method  string          `json:"method"`
	Params  json.RawMessage `json:"params,omitempty"`
}

type rpcError struct {
	Code    int    `json:"code"`
	Message string `json:"message"`
}

type rpcResponse struct {
	JSONRPC string          `json:"jsonrpc"`
	ID      json.RawMessage `json:"id"`
	Result  any             `json:"result,omitempty"`
	Error   *rpcError       `json:"error,omitempty"`
}

type tool struct {
	Name        string         `json:"name"`
	Description string         `json:"description"`
	InputSchema map[string]any `json:"inputSchema"`
}

func schema(props map[string]any, required ...string) map[string]any {
	if required == nil {
		required = []string{}
	}
	return map[string]any{"type": "object", "properties": props, "required": required}
}

var str = map[string]any{"type": "string"}

// Tools is the full tool list: exactly three tools.
var Tools = []tool{
	{"list_tenants", "List all tenant environments with their phase.", schema(map[string]any{})},
	{"create_tenant", "Create an isolated tenant environment for a team.", schema(map[string]any{
		"name": str, "team": str, "cpu": str, "memory": str,
	}, "name", "team")},
	{"tenant_status", "Read the phase and namespace of one tenant.", schema(map[string]any{"name": str}, "name")},
}

// Handler returns the routes.
func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) { _, _ = w.Write([]byte(`{"status":"ok"}`)) })
	mux.HandleFunc("POST /mcp", s.serveMCP)
	return mux
}

func (s *Server) serveMCP(w http.ResponseWriter, r *http.Request) {
	var req rpcRequest
	if err := json.NewDecoder(io.LimitReader(r.Body, 1<<20)).Decode(&req); err != nil {
		s.reply(w, rpcResponse{JSONRPC: "2.0", ID: json.RawMessage("null"), Error: &rpcError{-32700, "parse error"}})
		return
	}
	if req.ID == nil { // a notification, such as notifications/initialized
		w.WriteHeader(http.StatusAccepted)
		return
	}
	resp := rpcResponse{JSONRPC: "2.0", ID: req.ID}
	switch req.Method {
	case "initialize":
		resp.Result = map[string]any{
			"protocolVersion": ProtocolVersion,
			"capabilities":    map[string]any{"tools": map[string]any{}},
			"serverInfo":      map[string]string{"name": "tenant-platform-mcp", "version": "0.1.0"},
		}
	case "ping":
		resp.Result = map[string]any{}
	case "tools/list":
		resp.Result = map[string]any{"tools": Tools}
	case "tools/call":
		var p struct {
			Name      string            `json:"name"`
			Arguments map[string]string `json:"arguments"`
		}
		if err := json.Unmarshal(req.Params, &p); err != nil {
			resp.Error = &rpcError{-32602, "invalid params"}
			break
		}
		text, isErr := s.call(p.Name, p.Arguments)
		s.Log.Info("tool call", "tool", p.Name, "error", isErr)
		resp.Result = map[string]any{"content": []map[string]string{{"type": "text", "text": text}}, "isError": isErr}
	default:
		resp.Error = &rpcError{-32601, "method not found: " + req.Method}
	}
	s.reply(w, resp)
}

// call runs one tool against the REST API and returns its text result.
func (s *Server) call(name string, args map[string]string) (string, bool) {
	switch name {
	case "list_tenants":
		return s.api(http.MethodGet, "/tenants", nil)
	case "create_tenant":
		if args["name"] == "" || args["team"] == "" {
			return "name and team are required", true
		}
		body, _ := json.Marshal(map[string]string{"name": args["name"], "team": args["team"], "cpu": args["cpu"], "memory": args["memory"]})
		return s.api(http.MethodPost, "/tenants", body)
	case "tenant_status":
		if args["name"] == "" {
			return "name is required", true
		}
		return s.api(http.MethodGet, "/tenants/"+args["name"], nil)
	}
	return "unknown tool: " + name, true
}

func (s *Server) api(method, path string, body []byte) (string, bool) {
	req, _ := http.NewRequest(method, s.APIURL+path, bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	resp, err := s.HTTP.Do(req)
	if err != nil {
		return err.Error(), true
	}
	defer resp.Body.Close()
	out, _ := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	text := string(bytes.TrimSpace(out))
	if v := resp.Header.Get("X-Api-Version"); v != "" {
		text = fmt.Sprintf("%s\n(api version: %s)", text, v)
	}
	return text, resp.StatusCode >= 400
}

func (s *Server) reply(w http.ResponseWriter, resp rpcResponse) {
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(resp)
}

// NewHTTPClient is the client used to reach the API.
func NewHTTPClient() *http.Client { return &http.Client{Timeout: 10 * time.Second} }
