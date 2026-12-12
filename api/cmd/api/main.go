// Command api serves the tenant REST API.
package main

import (
	"context"
	"log/slog"
	"net/http"
	"os"
	"time"

	"k8s.io/apimachinery/pkg/runtime"
	ctrl "sigs.k8s.io/controller-runtime"
	"sigs.k8s.io/controller-runtime/pkg/client"

	"github.com/mini4141/go-k8s-operator-platform/api/server"
	platformv1 "github.com/mini4141/go-k8s-operator-platform/operator/api/v1alpha1"
)

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	scheme := runtime.NewScheme()
	_ = platformv1.AddToScheme(scheme)
	c, err := client.New(ctrl.GetConfigOrDie(), client.Options{Scheme: scheme})
	if err != nil {
		logger.Error("kubernetes client", "error", err)
		os.Exit(1)
	}
	exp, err := server.NewS3Exporter(context.Background())
	if err != nil {
		logger.Error("s3 exporter", "error", err)
		os.Exit(1)
	}
	version := os.Getenv("API_VERSION")
	if version == "" {
		version = "stable"
	}
	s := &server.Server{Client: c, Exporter: exp, Version: version, HTTP: &http.Client{Timeout: 5 * time.Second}, Log: logger}
	addr := ":" + envOr("PORT", "8080")
	logger.Info("api listening", "addr", addr, "version", version, "bucket", exp.Bucket)
	srv := &http.Server{Addr: addr, Handler: s.Handler(), ReadHeaderTimeout: 5 * time.Second}
	if err := srv.ListenAndServe(); err != nil {
		logger.Error("server stopped", "error", err)
		os.Exit(1)
	}
}

func envOr(k, d string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return d
}
