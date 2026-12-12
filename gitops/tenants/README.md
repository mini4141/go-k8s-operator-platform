# Tenants

Every `Tenant` YAML committed here is synced by the ArgoCD `tenants` application.
Removing a file deletes the Tenant, and the operator's finalizer removes its namespace.
The demo (`scripts/gitops-tenant.sh add team-alpha`) commits `../examples/team-alpha.yaml` here.
