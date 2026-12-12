// Command tenant-app is the sample workload every tenant gets. It answers with its
// tenant name and the client identity Istio passes in X-Forwarded-Client-Cert.
package main

import (
	"encoding/json"
	"log/slog"
	"net/http"
	"os"
	"strings"
	"sync/atomic"
	"time"

	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/promhttp"
)

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	tenant, team := os.Getenv("TENANT"), os.Getenv("TEAM")
	requests := prometheus.NewCounterVec(prometheus.CounterOpts{
		Name: "tenant_app_requests_total", Help: "Requests served by the tenant workload.",
	}, []string{"tenant"})
	prometheus.MustRegister(requests)
	var served atomic.Int64

	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) { _, _ = w.Write([]byte(`{"status":"ok"}`)) })
	mux.Handle("GET /metrics", promhttp.Handler())
	mux.HandleFunc("GET /", func(w http.ResponseWriter, r *http.Request) {
		requests.WithLabelValues(tenant).Inc()
		xfcc := r.Header.Get("X-Forwarded-Client-Cert")
		peer := ""
		for _, part := range strings.Split(xfcc, ";") {
			if strings.HasPrefix(part, "URI=") {
				peer = strings.TrimPrefix(part, "URI=")
			}
		}
		logger.Info("request", "tenant", tenant, "peer", peer)
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{
			"tenant": tenant, "team": team, "served": served.Add(1),
			"mtls": xfcc != "", "peerIdentity": peer, "time": time.Now().UTC().Format(time.RFC3339),
		})
	})
	logger.Info("tenant app listening", "tenant", tenant)
	srv := &http.Server{Addr: ":8080", Handler: mux, ReadHeaderTimeout: 5 * time.Second}
	if err := srv.ListenAndServe(); err != nil {
		logger.Error("server stopped", "error", err)
		os.Exit(1)
	}
}
