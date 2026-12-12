// Command gitserver serves Git repositories over smart HTTP (git http-backend) inside the
// cluster, so ArgoCD can follow a Git repository that the demo scripts push to.
package main

import (
	"log/slog"
	"net/http"
	"net/http/cgi"
	"os"
	"os/exec"
	"path/filepath"
	"time"
)

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	root := envOr("GIT_PROJECT_ROOT", "/srv/git")
	repo := filepath.Join(root, envOr("REPO_NAME", "platform.git"))
	if _, err := os.Stat(repo); os.IsNotExist(err) {
		for _, args := range [][]string{
			{"init", "--bare", "-b", "main", repo},
			{"-C", repo, "config", "http.receivepack", "true"},
		} {
			if out, err := exec.Command("git", args...).CombinedOutput(); err != nil {
				logger.Error("git init", "error", err, "output", string(out))
				os.Exit(1)
			}
		}
		logger.Info("created bare repository", "path", repo)
	}
	backend := &cgi.Handler{
		Path: "/usr/libexec/git-core/git-http-backend",
		Env:  []string{"GIT_PROJECT_ROOT=" + root, "GIT_HTTP_EXPORT_ALL=1"},
	}
	mux := http.NewServeMux()
	mux.HandleFunc("/healthz", func(w http.ResponseWriter, _ *http.Request) { _, _ = w.Write([]byte("ok")) })
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		logger.Info("git request", "method", r.Method, "path", r.URL.Path, "query", r.URL.RawQuery)
		backend.ServeHTTP(w, r)
	})
	logger.Info("git server listening", "addr", ":8080", "repo", repo)
	srv := &http.Server{Addr: ":8080", Handler: mux, ReadHeaderTimeout: 10 * time.Second}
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
