package controllers

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"

	appsv1 "k8s.io/api/apps/v1"
	corev1 "k8s.io/api/core/v1"
	networkingv1 "k8s.io/api/networking/v1"
	apierrors "k8s.io/apimachinery/pkg/api/errors"
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
	"k8s.io/apimachinery/pkg/runtime"
	clientgoscheme "k8s.io/client-go/kubernetes/scheme"
	ctrl "sigs.k8s.io/controller-runtime"
	"sigs.k8s.io/controller-runtime/pkg/client"
	"sigs.k8s.io/controller-runtime/pkg/envtest"
	"sigs.k8s.io/controller-runtime/pkg/log/zap"
	metricsserver "sigs.k8s.io/controller-runtime/pkg/metrics/server"

	platformv1 "github.com/mini4141/go-k8s-operator-platform/operator/api/v1alpha1"
)

// TestReconcileCreatesAndDeletes runs the reconciler against a real API server (envtest).
// It needs KUBEBUILDER_ASSETS; scripts/test-all.sh sets it up.
func TestReconcileCreatesAndDeletes(t *testing.T) {
	if os.Getenv("KUBEBUILDER_ASSETS") == "" {
		t.Skip("KUBEBUILDER_ASSETS not set")
	}
	ctrl.SetLogger(zap.New(zap.UseDevMode(true)))
	env := &envtest.Environment{CRDDirectoryPaths: []string{filepath.Join("..", "..", "charts", "tenant-operator", "crds")}, ErrorIfCRDPathMissing: true}
	cfg, err := env.Start()
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = env.Stop() }()

	scheme := runtime.NewScheme()
	_ = clientgoscheme.AddToScheme(scheme)
	_ = platformv1.AddToScheme(scheme)
	mgr, err := ctrl.NewManager(cfg, ctrl.Options{Scheme: scheme, Metrics: metricsserver.Options{BindAddress: "0"}})
	if err != nil {
		t.Fatal(err)
	}
	if err := (&TenantReconciler{Client: mgr.GetClient(), DefaultImage: "tenant-app:test"}).SetupWithManager(mgr); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go func() { _ = mgr.Start(ctx) }()

	c, _ := client.New(cfg, client.Options{Scheme: scheme})
	tn := &platformv1.Tenant{ObjectMeta: metav1.ObjectMeta{Name: "envtest"}, Spec: platformv1.TenantSpec{Team: "qa"}}
	if err := c.Create(ctx, tn); err != nil {
		t.Fatal(err)
	}

	ns := "tenant-envtest"
	objs := map[string]client.Object{
		"namespace":     &corev1.Namespace{},
		"quota":         &corev1.ResourceQuota{},
		"networkpolicy": &networkingv1.NetworkPolicy{},
		"deployment":    &appsv1.Deployment{},
	}
	keys := map[string]client.ObjectKey{
		"namespace": {Name: ns}, "quota": {Namespace: ns, Name: "tenant-quota"},
		"networkpolicy": {Namespace: ns, Name: "tenant-isolation"}, "deployment": {Namespace: ns, Name: "app"},
	}
	for name, obj := range objs {
		eventually(t, name+" created", func() bool { return c.Get(ctx, keys[name], obj) == nil })
	}

	// No controllers run in envtest, so mark the workload available by hand to reach Ready.
	var dep appsv1.Deployment
	_ = c.Get(ctx, keys["deployment"], &dep)
	dep.Status.Replicas, dep.Status.AvailableReplicas, dep.Status.ReadyReplicas = 1, 1, 1
	if err := c.Status().Update(ctx, &dep); err != nil {
		t.Fatal(err)
	}
	eventually(t, "tenant Ready", func() bool {
		var got platformv1.Tenant
		return c.Get(ctx, client.ObjectKeyFromObject(tn), &got) == nil && got.Status.Phase == platformv1.PhaseReady
	})

	// Idempotent: the reconciles that led to Ready did not rewrite the workload spec.
	_ = c.Get(ctx, keys["deployment"], &dep)
	if dep.Generation != 1 {
		t.Fatalf("deployment spec rewritten by reconcile: generation %d", dep.Generation)
	}
	t.Logf("ok: deployment generation still 1 after repeated reconciles")

	if err := c.Delete(ctx, tn); err != nil {
		t.Fatal(err)
	}
	eventually(t, "tenant gone after finalizer", func() bool {
		return apierrors.IsNotFound(c.Get(ctx, client.ObjectKeyFromObject(tn), &platformv1.Tenant{}))
	})
	eventually(t, "namespace deletion requested", func() bool {
		var got corev1.Namespace
		err := c.Get(ctx, keys["namespace"], &got)
		return apierrors.IsNotFound(err) || (err == nil && !got.DeletionTimestamp.IsZero())
	})
}

func eventually(t *testing.T, what string, ok func() bool) {
	t.Helper()
	deadline := time.Now().Add(30 * time.Second)
	for time.Now().Before(deadline) {
		if ok() {
			t.Logf("ok: %s", what)
			return
		}
		time.Sleep(200 * time.Millisecond)
	}
	t.Fatalf("timed out: %s", what)
}
