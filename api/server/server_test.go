package server

import (
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"k8s.io/apimachinery/pkg/runtime"
	"sigs.k8s.io/controller-runtime/pkg/client"
	"sigs.k8s.io/controller-runtime/pkg/client/fake"

	platformv1 "github.com/mini4141/go-k8s-operator-platform/operator/api/v1alpha1"
)

func newTestServer(t *testing.T) (*httptest.Server, client.Client, *MemoryExporter) {
	t.Helper()
	scheme := runtime.NewScheme()
	_ = platformv1.AddToScheme(scheme)
	c := fake.NewClientBuilder().WithScheme(scheme).WithStatusSubresource(&platformv1.Tenant{}).Build()
	exp := &MemoryExporter{Objects: map[string][]byte{}}
	s := &Server{Client: c, Exporter: exp, Version: "stable", HTTP: http.DefaultClient, Log: slog.New(slog.NewJSONHandler(io.Discard, nil))}
	return httptest.NewServer(s.Handler()), c, exp
}

func TestCreateListExport(t *testing.T) {
	ts, c, exp := newTestServer(t)
	defer ts.Close()

	resp, err := http.Post(ts.URL+"/tenants", "application/json", strings.NewReader(`{"name":"beta","team":"search","cpu":"250m"}`))
	if err != nil || resp.StatusCode != 201 {
		t.Fatalf("create: %v %v", err, resp.Status)
	}
	if resp.Header.Get("X-Api-Version") != "stable" {
		t.Error("missing X-Api-Version")
	}
	var tn platformv1.Tenant
	if err := c.Get(t.Context(), client.ObjectKey{Name: "beta"}, &tn); err != nil || tn.Spec.Team != "search" {
		t.Fatalf("tenant not written: %v %+v", err, tn.Spec)
	}

	resp, _ = http.Get(ts.URL + "/tenants")
	var list []TenantView
	_ = json.NewDecoder(resp.Body).Decode(&list)
	if len(list) != 1 || list[0].Name != "beta" {
		t.Fatalf("list = %+v", list)
	}

	resp, _ = http.Post(ts.URL+"/tenants/beta/export", "application/json", nil)
	if resp.StatusCode != 200 || exp.Objects["tenants/beta.json"] == nil {
		t.Fatalf("export: %s", resp.Status)
	}

	resp, _ = http.Post(ts.URL+"/tenants", "application/json", strings.NewReader(`{"name":"Bad Name"}`))
	if resp.StatusCode != 400 {
		t.Errorf("bad input accepted: %s", resp.Status)
	}
}
