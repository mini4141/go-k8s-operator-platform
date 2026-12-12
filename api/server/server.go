// Package server is the REST API in front of the Tenant resource.
package server

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"regexp"
	"time"

	apierrors "k8s.io/apimachinery/pkg/api/errors"
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
	"sigs.k8s.io/controller-runtime/pkg/client"

	platformv1 "github.com/mini4141/go-k8s-operator-platform/operator/api/v1alpha1"
)

// Exporter stores a tenant snapshot (S3 in the cloud, an S3 stand-in locally).
type Exporter interface {
	Put(ctx context.Context, key string, body []byte) (string, error)
}

// Server serves /tenants.
type Server struct {
	Client   client.Client
	Exporter Exporter
	Version  string       // "stable" or "canary", returned in X-Api-Version
	HTTP     *http.Client // used to call tenant workloads through the mesh
	Log      *slog.Logger
}

// TenantView is the JSON shape of a tenant.
type TenantView struct {
	Name      string `json:"name"`
	Team      string `json:"team"`
	CPU       string `json:"cpu,omitempty"`
	Memory    string `json:"memory,omitempty"`
	Image     string `json:"image,omitempty"`
	Phase     string `json:"phase,omitempty"`
	Namespace string `json:"namespace,omitempty"`
	Message   string `json:"message,omitempty"`
}

var validName = regexp.MustCompile(`^[a-z0-9]([-a-z0-9]{0,30}[a-z0-9])?$`)

// Handler returns the routes.
func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) { s.json(w, 200, map[string]string{"status": "ok"}) })
	mux.HandleFunc("GET /tenants", s.list)
	mux.HandleFunc("POST /tenants", s.create)
	mux.HandleFunc("GET /tenants/{name}", s.get)
	mux.HandleFunc("GET /tenants/{name}/ping", s.ping)
	mux.HandleFunc("POST /tenants/{name}/export", s.export)
	return s.logRequests(mux)
}

func (s *Server) list(w http.ResponseWriter, r *http.Request) {
	var list platformv1.TenantList
	if err := s.Client.List(r.Context(), &list); err != nil {
		s.fail(w, err)
		return
	}
	out := make([]TenantView, 0, len(list.Items))
	for i := range list.Items {
		out = append(out, view(&list.Items[i]))
	}
	s.json(w, 200, out)
}

func (s *Server) create(w http.ResponseWriter, r *http.Request) {
	var in TenantView
	if err := json.NewDecoder(r.Body).Decode(&in); err != nil || !validName.MatchString(in.Name) || in.Team == "" {
		s.json(w, 400, map[string]string{"error": "name (lowercase, max 32) and team are required"})
		return
	}
	t := &platformv1.Tenant{
		ObjectMeta: metav1.ObjectMeta{Name: in.Name, Labels: map[string]string{"platform.example.dev/created-by": "api"}},
		Spec:       platformv1.TenantSpec{Team: in.Team, CPU: in.CPU, Memory: in.Memory, Image: in.Image},
	}
	if err := s.Client.Create(r.Context(), t); err != nil {
		if apierrors.IsAlreadyExists(err) {
			s.json(w, 409, map[string]string{"error": "tenant exists"})
			return
		}
		s.fail(w, err)
		return
	}
	s.json(w, 201, view(t))
}

func (s *Server) get(w http.ResponseWriter, r *http.Request) {
	t, ok := s.lookup(w, r)
	if ok {
		s.json(w, 200, view(t))
	}
}

// ping calls the tenant workload. In the mesh the call is mutual TLS, and the workload
// echoes the client certificate header Istio adds, which proves it.
func (s *Server) ping(w http.ResponseWriter, r *http.Request) {
	t, ok := s.lookup(w, r)
	if !ok {
		return
	}
	url := fmt.Sprintf("http://app.%s.svc.cluster.local/", t.Status.Namespace)
	ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
	defer cancel()
	req, _ := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	resp, err := s.HTTP.Do(req)
	if err != nil {
		s.json(w, 502, map[string]string{"error": err.Error()})
		return
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 64<<10))
	var parsed any
	if json.Unmarshal(body, &parsed) != nil {
		parsed = string(body)
	}
	s.json(w, 200, map[string]any{"url": url, "status": resp.StatusCode, "response": parsed})
}

func (s *Server) export(w http.ResponseWriter, r *http.Request) {
	t, ok := s.lookup(w, r)
	if !ok {
		return
	}
	snap := map[string]any{"tenant": view(t), "exportedAt": time.Now().UTC().Format(time.RFC3339), "exportedBy": s.Version}
	body, _ := json.MarshalIndent(snap, "", "  ")
	uri, err := s.Exporter.Put(r.Context(), "tenants/"+t.Name+".json", body)
	if err != nil {
		s.fail(w, err)
		return
	}
	s.json(w, 200, map[string]string{"exported": uri})
}

func (s *Server) lookup(w http.ResponseWriter, r *http.Request) (*platformv1.Tenant, bool) {
	var t platformv1.Tenant
	if err := s.Client.Get(r.Context(), client.ObjectKey{Name: r.PathValue("name")}, &t); err != nil {
		if apierrors.IsNotFound(err) {
			s.json(w, 404, map[string]string{"error": "tenant not found"})
		} else {
			s.fail(w, err)
		}
		return nil, false
	}
	return &t, true
}

func view(t *platformv1.Tenant) TenantView {
	return TenantView{Name: t.Name, Team: t.Spec.Team, CPU: t.Spec.CPU, Memory: t.Spec.Memory, Image: t.Spec.Image,
		Phase: t.Status.Phase, Namespace: t.Status.Namespace, Message: t.Status.Message}
}

func (s *Server) json(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

func (s *Server) fail(w http.ResponseWriter, err error) {
	s.Log.Error("request failed", "error", err)
	s.json(w, 500, map[string]string{"error": err.Error()})
}

type statusRecorder struct {
	http.ResponseWriter
	code int
}

func (r *statusRecorder) WriteHeader(code int) { r.code = code; r.ResponseWriter.WriteHeader(code) }

func (s *Server) logRequests(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Api-Version", s.Version)
		rec := &statusRecorder{ResponseWriter: w, code: 200}
		start := time.Now()
		next.ServeHTTP(rec, r)
		if r.URL.Path != "/healthz" {
			s.Log.Info("request", "method", r.Method, "path", r.URL.Path, "status", rec.code, "ms", time.Since(start).Milliseconds(), "version", s.Version)
		}
	})
}

// MemoryExporter keeps exports in memory (tests).
type MemoryExporter struct{ Objects map[string][]byte }

// Put stores the body.
func (m *MemoryExporter) Put(_ context.Context, key string, body []byte) (string, error) {
	if m.Objects == nil {
		return "", errors.New("not initialised")
	}
	m.Objects[key] = bytes.Clone(body)
	return "mem://" + key, nil
}
