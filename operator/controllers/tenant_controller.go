// Package controllers holds the Tenant reconciler.
package controllers

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"time"

	"github.com/prometheus/client_golang/prometheus"
	appsv1 "k8s.io/api/apps/v1"
	corev1 "k8s.io/api/core/v1"
	networkingv1 "k8s.io/api/networking/v1"
	"k8s.io/apimachinery/pkg/api/equality"
	apierrors "k8s.io/apimachinery/pkg/api/errors"
	ctrl "sigs.k8s.io/controller-runtime"
	"sigs.k8s.io/controller-runtime/pkg/client"
	"sigs.k8s.io/controller-runtime/pkg/controller/controllerutil"
	"sigs.k8s.io/controller-runtime/pkg/log"
	"sigs.k8s.io/controller-runtime/pkg/metrics"

	platformv1 "github.com/mini4141/go-k8s-operator-platform/operator/api/v1alpha1"
	"github.com/mini4141/go-k8s-operator-platform/operator/internal/resources"
)

// Finalizer makes sure the tenant namespace goes away with the Tenant.
const Finalizer = "platform.example.dev/cleanup"

// TemplateHashAnnotation records the hash of the desired pod template on the Deployment.
const TemplateHashAnnotation = "platform.example.dev/template-hash"

func templateHash(t corev1.PodTemplateSpec) string {
	b, _ := json.Marshal(t)
	sum := sha256.Sum256(b)
	return hex.EncodeToString(sum[:8])
}

var (
	tenantsTotal = prometheus.NewGaugeVec(prometheus.GaugeOpts{
		Name: "tenants_total", Help: "Tenants known to the operator, by phase.",
	}, []string{"phase"})
	reconcileErrors = prometheus.NewCounter(prometheus.CounterOpts{
		Name: "reconcile_errors_total", Help: "Tenant reconciles that returned an error.",
	})
)

func init() { metrics.Registry.MustRegister(tenantsTotal, reconcileErrors) }

// TenantReconciler turns a Tenant into a namespace, quota, network policy and workload.
type TenantReconciler struct {
	client.Client
	DefaultImage string
}

// +kubebuilder:rbac:groups=platform.example.dev,resources=tenants;tenants/status;tenants/finalizers,verbs=get;list;watch;create;update;patch;delete
// +kubebuilder:rbac:groups="",resources=namespaces;services;resourcequotas,verbs=get;list;watch;create;update;patch;delete
// +kubebuilder:rbac:groups=apps,resources=deployments,verbs=get;list;watch;create;update;patch;delete
// +kubebuilder:rbac:groups=networking.k8s.io,resources=networkpolicies,verbs=get;list;watch;create;update;patch;delete

// Reconcile is idempotent: every object is created or brought back to the desired state.
// A write conflict (the Tenant changed since it was read) is not an error: it is retried shortly.
func (r *TenantReconciler) Reconcile(ctx context.Context, req ctrl.Request) (ctrl.Result, error) {
	res, err := r.reconcile(ctx, req)
	if apierrors.IsConflict(err) {
		log.FromContext(ctx).V(1).Info("conflict, requeue", "tenant", req.Name)
		res, err = ctrl.Result{RequeueAfter: 500 * time.Millisecond}, nil
	}
	if err != nil {
		reconcileErrors.Inc()
	}
	r.updateGauge(ctx)
	return res, err
}

func (r *TenantReconciler) reconcile(ctx context.Context, req ctrl.Request) (ctrl.Result, error) {
	logger := log.FromContext(ctx).WithValues("tenant", req.Name)

	var t platformv1.Tenant
	if err := r.Get(ctx, req.NamespacedName, &t); err != nil {
		return ctrl.Result{}, client.IgnoreNotFound(err)
	}

	if !t.DeletionTimestamp.IsZero() {
		return ctrl.Result{}, r.finalize(ctx, &t)
	}
	if controllerutil.AddFinalizer(&t, Finalizer) {
		if err := r.Update(ctx, &t); err != nil {
			return ctrl.Result{}, err
		}
		logger.Info("finalizer added")
	}

	quota, err := resources.Quota(&t)
	if err != nil {
		return ctrl.Result{}, r.setStatus(ctx, &t, platformv1.PhaseFailed, err.Error())
	}
	// Each mutate function only writes what differs from the desired state, ignoring fields the
	// API server defaults, so a reconcile of an unchanged tenant is a no-op ("unchanged" in the log).
	same := equality.Semantic.DeepDerivative
	desired := []struct {
		obj    client.Object
		mutate func(client.Object)
	}{
		{resources.Namespace(&t), func(o client.Object) {
			labels := o.GetLabels()
			if labels == nil {
				labels = map[string]string{}
			}
			for k, v := range resources.Namespace(&t).Labels {
				labels[k] = v
			}
			o.SetLabels(labels)
		}},
		{quota, func(o client.Object) {
			if q := o.(*corev1.ResourceQuota); !same(quota.Spec, q.Spec) {
				q.Spec = quota.Spec
			}
		}},
		{resources.NetworkPolicy(&t), func(o client.Object) {
			if np, want := o.(*networkingv1.NetworkPolicy), resources.NetworkPolicy(&t).Spec; !same(want, np.Spec) {
				np.Spec = want
			}
		}},
		{resources.Deployment(&t, r.DefaultImage), func(o client.Object) {
			want := resources.Deployment(&t, r.DefaultImage)
			d := o.(*appsv1.Deployment)
			if !same(want.Spec.Replicas, d.Spec.Replicas) {
				d.Spec.Replicas = want.Spec.Replicas
			}
			if d.Spec.Selector == nil {
				d.Spec.Selector = want.Spec.Selector
			}
			// The API server fills many pod defaults, so compare a hash of what we asked for.
			hash := templateHash(want.Spec.Template)
			if d.Annotations[TemplateHashAnnotation] != hash {
				d.Spec.Template = want.Spec.Template
				if d.Annotations == nil {
					d.Annotations = map[string]string{}
				}
				d.Annotations[TemplateHashAnnotation] = hash
			}
		}},
		{resources.Service(&t), func(o client.Object) {
			s, want := o.(*corev1.Service), resources.Service(&t)
			if !same(want.Spec.Selector, s.Spec.Selector) {
				s.Spec.Selector = want.Spec.Selector
			}
			if !same(want.Spec.Ports, s.Spec.Ports) {
				s.Spec.Ports = want.Spec.Ports
			}
		}},
	}
	for _, d := range desired {
		obj, mutate := d.obj, d.mutate
		op, err := controllerutil.CreateOrUpdate(ctx, r.Client, obj, func() error {
			mutate(obj)
			return controllerutil.SetControllerReference(&t, obj, r.Scheme())
		})
		if err != nil {
			return ctrl.Result{}, err
		}
		if op == controllerutil.OperationResultNone {
			op = "unchanged"
		}
		logger.Info("object reconciled", "kind", kindOf(obj), "name", obj.GetName(), "namespace", obj.GetNamespace(), "operation", op)
	}

	var dep appsv1.Deployment
	if err := r.Get(ctx, client.ObjectKey{Namespace: resources.NamespaceName(&t), Name: resources.AppName}, &dep); err != nil {
		return ctrl.Result{}, err
	}
	if dep.Status.AvailableReplicas < 1 {
		return ctrl.Result{RequeueAfter: 5 * time.Second}, r.setStatus(ctx, &t, platformv1.PhasePending, "waiting for the workload")
	}
	if t.Status.Phase != platformv1.PhaseReady {
		logger.Info("tenant ready", "namespace", resources.NamespaceName(&t))
	}
	return ctrl.Result{}, r.setStatus(ctx, &t, platformv1.PhaseReady, "namespace, quota, network policy and workload in place")
}

// finalize deletes the tenant namespace (and with it everything inside), then releases the Tenant.
func (r *TenantReconciler) finalize(ctx context.Context, t *platformv1.Tenant) error {
	logger := log.FromContext(ctx).WithValues("tenant", t.Name)
	if !controllerutil.ContainsFinalizer(t, Finalizer) {
		return nil
	}
	ns := resources.Namespace(t)
	if err := r.Delete(ctx, ns); err != nil && !apierrors.IsNotFound(err) {
		return err
	}
	logger.Info("finalizer: namespace deletion requested", "namespace", ns.Name)
	controllerutil.RemoveFinalizer(t, Finalizer)
	if err := r.Update(ctx, t); err != nil {
		return err
	}
	logger.Info("finalizer removed, tenant released")
	return nil
}

func (r *TenantReconciler) setStatus(ctx context.Context, t *platformv1.Tenant, phase, msg string) error {
	if t.Status.Phase == phase && t.Status.Message == msg && t.Status.Namespace == resources.NamespaceName(t) {
		return nil
	}
	t.Status = platformv1.TenantStatus{Phase: phase, Namespace: resources.NamespaceName(t), Message: msg}
	return r.Status().Update(ctx, t)
}

func (r *TenantReconciler) updateGauge(ctx context.Context) {
	var list platformv1.TenantList
	if err := r.List(ctx, &list); err != nil {
		return
	}
	counts := map[string]float64{platformv1.PhasePending: 0, platformv1.PhaseReady: 0, platformv1.PhaseFailed: 0}
	for _, t := range list.Items {
		if t.DeletionTimestamp.IsZero() && t.Status.Phase != "" {
			counts[t.Status.Phase]++
		}
	}
	for phase, n := range counts {
		tenantsTotal.WithLabelValues(phase).Set(n)
	}
}

func kindOf(o client.Object) string {
	switch o.(type) {
	case *corev1.Namespace:
		return "Namespace"
	case *corev1.ResourceQuota:
		return "ResourceQuota"
	case *networkingv1.NetworkPolicy:
		return "NetworkPolicy"
	case *appsv1.Deployment:
		return "Deployment"
	case *corev1.Service:
		return "Service"
	}
	return "Object"
}

// SetupWithManager watches Tenants and the objects they own.
func (r *TenantReconciler) SetupWithManager(mgr ctrl.Manager) error {
	return ctrl.NewControllerManagedBy(mgr).
		For(&platformv1.Tenant{}).
		Owns(&corev1.Namespace{}).
		Owns(&appsv1.Deployment{}).
		Owns(&corev1.ResourceQuota{}).
		Owns(&networkingv1.NetworkPolicy{}).
		Owns(&corev1.Service{}).
		Named("tenant").
		Complete(r)
}
