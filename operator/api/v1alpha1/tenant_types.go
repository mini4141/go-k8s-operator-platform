// Package v1alpha1 holds the Tenant custom resource.
// +kubebuilder:object:generate=true
// +groupName=platform.example.dev
package v1alpha1

import (
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
	"k8s.io/apimachinery/pkg/runtime/schema"
	"sigs.k8s.io/controller-runtime/pkg/scheme"
)

var (
	// GroupVersion is the API group and version of the Tenant resource.
	GroupVersion = schema.GroupVersion{Group: "platform.example.dev", Version: "v1alpha1"}
	// SchemeBuilder registers the types with a runtime scheme.
	SchemeBuilder = &scheme.Builder{GroupVersion: GroupVersion}
	// AddToScheme adds the types of this group to a scheme.
	AddToScheme = SchemeBuilder.AddToScheme
)

// Phases a Tenant moves through.
const (
	PhasePending = "Pending"
	PhaseReady   = "Ready"
	PhaseFailed  = "Failed"
)

// TenantSpec describes the environment a team asks for.
type TenantSpec struct {
	// Team that owns the environment.
	// +kubebuilder:validation:MinLength=1
	Team string `json:"team"`
	// CPU requests allowed in the namespace, for example "500m".
	// +kubebuilder:default="500m"
	CPU string `json:"cpu,omitempty"`
	// Memory requests allowed in the namespace, for example "512Mi".
	// +kubebuilder:default="512Mi"
	Memory string `json:"memory,omitempty"`
	// Image of the sample workload. Empty means the operator default.
	// +optional
	Image string `json:"image,omitempty"`
}

// TenantStatus is written by the operator.
type TenantStatus struct {
	Phase     string `json:"phase,omitempty"`
	Namespace string `json:"namespace,omitempty"`
	Message   string `json:"message,omitempty"`
}

// Tenant is an isolated team environment.
// +kubebuilder:object:root=true
// +kubebuilder:subresource:status
// +kubebuilder:resource:scope=Cluster,shortName=tn
// +kubebuilder:printcolumn:name="Team",type=string,JSONPath=`.spec.team`
// +kubebuilder:printcolumn:name="Phase",type=string,JSONPath=`.status.phase`
// +kubebuilder:printcolumn:name="Namespace",type=string,JSONPath=`.status.namespace`
// +kubebuilder:printcolumn:name="Age",type=date,JSONPath=`.metadata.creationTimestamp`
type Tenant struct {
	metav1.TypeMeta   `json:",inline"`
	metav1.ObjectMeta `json:"metadata,omitempty"`

	Spec   TenantSpec   `json:"spec,omitempty"`
	Status TenantStatus `json:"status,omitempty"`
}

// TenantList is a list of Tenants.
// +kubebuilder:object:root=true
type TenantList struct {
	metav1.TypeMeta `json:",inline"`
	metav1.ListMeta `json:"metadata,omitempty"`
	Items           []Tenant `json:"items"`
}

func init() {
	SchemeBuilder.Register(&Tenant{}, &TenantList{})
}
