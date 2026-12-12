// Package resources maps a Tenant spec to the Kubernetes objects the operator owns.
package resources

import (
	"fmt"

	appsv1 "k8s.io/api/apps/v1"
	corev1 "k8s.io/api/core/v1"
	networkingv1 "k8s.io/api/networking/v1"
	"k8s.io/apimachinery/pkg/api/resource"
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
	"k8s.io/apimachinery/pkg/util/intstr"

	platformv1 "github.com/mini4141/go-k8s-operator-platform/operator/api/v1alpha1"
)

// Labels and names shared by the operator, the API and the mesh config.
const (
	TenantLabel   = "platform.example.dev/tenant"
	RoleLabel     = "platform.example.dev/role"
	ManagedBy     = "tenant-operator"
	QuotaName     = "tenant-quota"
	PolicyName    = "tenant-isolation"
	AppName       = "app"
	AppPort       = 8080
	DefaultCPU    = "500m"
	DefaultMemory = "512Mi"
)

// NamespaceName is the namespace a tenant gets.
func NamespaceName(t *platformv1.Tenant) string { return "tenant-" + t.Name }

func labels(t *platformv1.Tenant) map[string]string {
	return map[string]string{
		TenantLabel:                    t.Name,
		"app.kubernetes.io/managed-by": ManagedBy,
	}
}

// Namespace for the tenant, in the mesh (sidecar injection on).
func Namespace(t *platformv1.Tenant) *corev1.Namespace {
	l := labels(t)
	l["istio-injection"] = "enabled"
	l["platform.example.dev/team"] = t.Spec.Team
	return &corev1.Namespace{ObjectMeta: metav1.ObjectMeta{Name: NamespaceName(t), Labels: l}}
}

// Quota caps the requests of all pods in the namespace.
func Quota(t *platformv1.Tenant) (*corev1.ResourceQuota, error) {
	cpu, err := resource.ParseQuantity(orDefault(t.Spec.CPU, DefaultCPU))
	if err != nil {
		return nil, fmt.Errorf("spec.cpu: %w", err)
	}
	mem, err := resource.ParseQuantity(orDefault(t.Spec.Memory, DefaultMemory))
	if err != nil {
		return nil, fmt.Errorf("spec.memory: %w", err)
	}
	return &corev1.ResourceQuota{
		ObjectMeta: metav1.ObjectMeta{Name: QuotaName, Namespace: NamespaceName(t), Labels: labels(t)},
		Spec: corev1.ResourceQuotaSpec{Hard: corev1.ResourceList{
			corev1.ResourceRequestsCPU:    cpu,
			corev1.ResourceRequestsMemory: mem,
			corev1.ResourcePods:           resource.MustParse("10"),
		}},
	}, nil
}

// NetworkPolicy allows ingress only from the tenant itself, the platform namespace,
// monitoring and the mesh control plane. Egress stays open.
func NetworkPolicy(t *platformv1.Tenant) *networkingv1.NetworkPolicy {
	fromNS := func(key, value string) networkingv1.NetworkPolicyPeer {
		return networkingv1.NetworkPolicyPeer{NamespaceSelector: &metav1.LabelSelector{MatchLabels: map[string]string{key: value}}}
	}
	return &networkingv1.NetworkPolicy{
		ObjectMeta: metav1.ObjectMeta{Name: PolicyName, Namespace: NamespaceName(t), Labels: labels(t)},
		Spec: networkingv1.NetworkPolicySpec{
			PodSelector: metav1.LabelSelector{},
			PolicyTypes: []networkingv1.PolicyType{networkingv1.PolicyTypeIngress},
			Ingress: []networkingv1.NetworkPolicyIngressRule{{From: []networkingv1.NetworkPolicyPeer{
				{PodSelector: &metav1.LabelSelector{}},
				fromNS(RoleLabel, "platform"),
				fromNS(RoleLabel, "monitoring"),
				fromNS("kubernetes.io/metadata.name", "istio-system"),
			}}},
		},
	}
}

// Deployment is the sample workload, scraped by Prometheus.
func Deployment(t *platformv1.Tenant, defaultImage string) *appsv1.Deployment {
	one := int32(1)
	sel := map[string]string{"app": AppName, TenantLabel: t.Name}
	podLabels := map[string]string{"app": AppName, TenantLabel: t.Name, "version": "v1"}
	return &appsv1.Deployment{
		ObjectMeta: metav1.ObjectMeta{Name: AppName, Namespace: NamespaceName(t), Labels: labels(t)},
		Spec: appsv1.DeploymentSpec{
			Replicas: &one,
			Selector: &metav1.LabelSelector{MatchLabels: sel},
			Template: corev1.PodTemplateSpec{
				ObjectMeta: metav1.ObjectMeta{
					Labels: podLabels,
					Annotations: map[string]string{
						"prometheus.io/scrape":              "true",
						"prometheus.io/port":                fmt.Sprint(AppPort),
						"prometheus.io/path":                "/metrics",
						"sidecar.istio.io/proxyCPU":         "10m",
						"sidecar.istio.io/proxyMemory":      "40Mi",
						"sidecar.istio.io/proxyCPULimit":    "200m",
						"sidecar.istio.io/proxyMemoryLimit": "128Mi",
					},
				},
				Spec: corev1.PodSpec{Containers: []corev1.Container{{
					Name:  AppName,
					Image: orDefault(t.Spec.Image, defaultImage),
					Ports: []corev1.ContainerPort{{Name: "http", ContainerPort: AppPort}},
					Env: []corev1.EnvVar{
						{Name: "TENANT", Value: t.Name},
						{Name: "TEAM", Value: t.Spec.Team},
					},
					Resources: corev1.ResourceRequirements{
						Requests: corev1.ResourceList{corev1.ResourceCPU: resource.MustParse("20m"), corev1.ResourceMemory: resource.MustParse("16Mi")},
						Limits:   corev1.ResourceList{corev1.ResourceCPU: resource.MustParse("200m"), corev1.ResourceMemory: resource.MustParse("64Mi")},
					},
					ReadinessProbe: &corev1.Probe{ProbeHandler: corev1.ProbeHandler{HTTPGet: &corev1.HTTPGetAction{Path: "/healthz", Port: intstr.FromInt32(AppPort)}}},
				}}},
			},
		},
	}
}

// Service in front of the workload; the port name tells Istio it is HTTP.
func Service(t *platformv1.Tenant) *corev1.Service {
	return &corev1.Service{
		ObjectMeta: metav1.ObjectMeta{Name: AppName, Namespace: NamespaceName(t), Labels: labels(t)},
		Spec: corev1.ServiceSpec{
			Selector: map[string]string{"app": AppName, TenantLabel: t.Name},
			Ports:    []corev1.ServicePort{{Name: "http", Port: 80, TargetPort: intstr.FromInt32(AppPort)}},
		},
	}
}

func orDefault(v, d string) string {
	if v == "" {
		return d
	}
	return v
}
