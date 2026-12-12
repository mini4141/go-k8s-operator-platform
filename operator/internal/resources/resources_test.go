package resources

import (
	"testing"

	corev1 "k8s.io/api/core/v1"
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"

	platformv1 "github.com/mini4141/go-k8s-operator-platform/operator/api/v1alpha1"
)

func TestSpecToObjects(t *testing.T) {
	tn := &platformv1.Tenant{
		ObjectMeta: metav1.ObjectMeta{Name: "alpha"},
		Spec:       platformv1.TenantSpec{Team: "payments", CPU: "1", Memory: "256Mi"},
	}

	if ns := Namespace(tn); ns.Name != "tenant-alpha" || ns.Labels["istio-injection"] != "enabled" || ns.Labels["platform.example.dev/team"] != "payments" {
		t.Fatalf("namespace: %+v", ns.ObjectMeta)
	}
	q, err := Quota(tn)
	if err != nil {
		t.Fatal(err)
	}
	if got := qs(q.Spec.Hard, corev1.ResourceRequestsCPU); got != "1" {
		t.Errorf("quota cpu = %s", got)
	}
	if got := qs(q.Spec.Hard, corev1.ResourceRequestsMemory); got != "256Mi" {
		t.Errorf("quota memory = %s", got)
	}
	if np := NetworkPolicy(tn); len(np.Spec.Ingress[0].From) != 4 {
		t.Errorf("policy peers = %d", len(np.Spec.Ingress[0].From))
	}
	d := Deployment(tn, "registry/tenant-app:1")
	if img := d.Spec.Template.Spec.Containers[0].Image; img != "registry/tenant-app:1" {
		t.Errorf("default image not used: %s", img)
	}
	if d.Spec.Template.Annotations["prometheus.io/scrape"] != "true" {
		t.Error("workload is not scraped")
	}
	if s := Service(tn); s.Spec.Ports[0].Name != "http" {
		t.Error("service port must be named http for Istio")
	}
}

func TestBadQuantity(t *testing.T) {
	tn := &platformv1.Tenant{ObjectMeta: metav1.ObjectMeta{Name: "x"}, Spec: platformv1.TenantSpec{Team: "t", CPU: "lots"}}
	if _, err := Quota(tn); err == nil {
		t.Fatal("expected an error for a bad cpu value")
	}
}

func qs(l corev1.ResourceList, n corev1.ResourceName) string {
	q := l[n]
	return q.String()
}
