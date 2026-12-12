// Command mcp serves the tenant MCP tools over HTTP.
package main

import (
	"log/slog"
	"net/http"
	"os"
	"time"

	"github.com/mini4141/go-k8s-operator-platform/mcp/server"
)

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	api := os.Getenv("API_URL")
	if api == "" {
		api = "http://platform-api.platform.svc.cluster.local"
	}
	s := &server.Server{APIURL: api, HTTP: server.NewHTTPClient(), Log: logger}
	addr := ":8080"
	if p := os.Getenv("PORT"); p != "" {
		addr = ":" + p
	}
	logger.Info("mcp listening", "addr", addr, "api", api)
	srv := &http.Server{Addr: addr, Handler: s.Handler(), ReadHeaderTimeout: 5 * time.Second}
	if err := srv.ListenAndServe(); err != nil {
		logger.Error("server stopped", "error", err)
		os.Exit(1)
	}
}
