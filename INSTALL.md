# IBM Fusion Hub Installation Guide

**Author:** simon.ai@ibm.com  
**Copyright:** © 2026 IBM Corporation

## Prerequisites

Before installing IBM Fusion Hub, ensure you have:

- OpenShift 4.12 or later
- Cluster administrator access
- `oc` CLI tool installed and configured
- CRI-O runtime (default in OpenShift)
- At least one worker node with 4 CPU cores and 8GB RAM

## Quick Start

### 1. Label Nodes for Fusion Hub

Label the nodes where you want to run IBM Fusion Hub:

```bash
oc label node <node-name> fusion-hub=enabled
```

To label all worker nodes:

```bash
oc label nodes -l node-role.kubernetes.io/worker fusion-hub=enabled
```

### 2. Create Namespaces

```bash
oc apply -f deploy/namespace.yaml
```

### 3. Apply Security Context Constraints

```bash
oc apply -f deploy/scc.yaml
```

### 4. Create Service Accounts and RBAC

```bash
oc apply -f deploy/rbac.yaml
```

### 5. Create ConfigMap

```bash
oc apply -f deploy/configmap.yaml
```

### 6. Deploy Fusion Hub DaemonSet

```bash
oc apply -f deploy/daemonset.yaml
```

### 7. Create RuntimeClass

```bash
oc apply -f examples/runtime-fusion-hub.yaml
```

### 8. Verify Installation

Check that the DaemonSet is running:

```bash
oc get daemonset -n fusion-hub-system
oc get pods -n fusion-hub-system
```

Check RuntimeClass:

```bash
oc get runtimeclass fusion-hub
```

View logs:

```bash
oc logs -n fusion-hub-system -l app=fusion-hub --tail=50
```

## Tenant Setup

### 1. Create Tenant Namespace

The tenant namespace is already created by `deploy/namespace.yaml`. If you need additional tenants:

```bash
oc create namespace fusion-tenant-002
oc label namespace fusion-tenant-002 tenant=tenant-002
```

### 2. Create Service Account for Tenant

```bash
oc create serviceaccount fusion-hub-sa -n fusion-tenant-002
```

### 3. Create Storage

```bash
oc apply -f examples/pvc-storage.yaml
```

### 4. Create Secrets (Optional)

If your workloads need credentials:

```bash
# Create from file
oc create secret generic fusion-hub-secret \
  --from-literal=token=<your-token> \
  --from-literal=api-url=<api-url> \
  --from-literal=tenant-id=tenant-001 \
  -n fusion-tenant

# Or apply the example (update values first)
oc apply -f examples/secret-credentials.yaml
```

## Testing the Installation

### Deploy a Test Workload

```bash
oc apply -f examples/job-simple-workload.yaml
```

### Check Job Status

```bash
oc get jobs -n fusion-tenant
oc get pods -n fusion-tenant
oc logs -n fusion-tenant <pod-name>
```

### Verify Runtime

```bash
oc describe pod -n fusion-tenant <pod-name> | grep "Runtime Class"
```

## Configuration

### Customize Fusion Hub Configuration

Edit the ConfigMap:

```bash
oc edit configmap fusion-hub-config -n fusion-hub-system
```

After editing, restart the DaemonSet:

```bash
oc rollout restart daemonset/fusion-hub -n fusion-hub-system
```

### Adjust Resource Limits

Edit the DaemonSet:

```bash
oc edit daemonset fusion-hub -n fusion-hub-system
```

Update the `resources` section as needed.

### Configure Tenant Resources

Edit the tenant configuration in the ConfigMap:

```bash
oc edit configmap fusion-hub-config -n fusion-hub-system
```

Update the `tenant-config.yaml` section.

## Monitoring

### Enable Prometheus Monitoring

If you have Prometheus Operator installed:

```bash
cat <<EOF | oc apply -f -
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: fusion-hub
  namespace: fusion-hub-system
  labels:
    app: fusion-hub
spec:
  selector:
    matchLabels:
      app: fusion-hub
  endpoints:
  - port: metrics
    interval: 30s
EOF
```

### View Metrics

Access Prometheus in OpenShift:

```bash
oc get route -n openshift-monitoring
```

Query for Fusion Hub metrics:
- `fusion_hub_pods_total`
- `fusion_hub_containers_total`
- `fusion_hub_runtime_operations_total`

## Troubleshooting

### DaemonSet Not Starting

Check events:

```bash
oc describe daemonset fusion-hub -n fusion-hub-system
oc get events -n fusion-hub-system --sort-by='.lastTimestamp'
```

Check node labels:

```bash
oc get nodes -l fusion-hub=enabled
```

### Pods Not Using Fusion Hub Runtime

Verify RuntimeClass exists:

```bash
oc get runtimeclass fusion-hub -o yaml
```

Check pod specification includes `runtimeClassName: fusion-hub`

### Socket Permission Issues

Check SCC is applied:

```bash
oc get scc fusion-hub-scc
oc describe scc fusion-hub-scc
```

Verify service account has SCC:

```bash
oc adm policy who-can use scc fusion-hub-scc
```

### Network Issues

Check CNI configuration:

```bash
oc exec -n fusion-hub-system <fusion-hub-pod> -- ls -la /etc/cni/net.d/
```

View network logs:

```bash
oc logs -n fusion-hub-system <fusion-hub-pod> | grep -i network
```

## Upgrading

### Upgrade Fusion Hub

1. Update the image version in the DaemonSet:

```bash
oc set image daemonset/fusion-hub \
  fusion-hub=quay.io/ibm/fusion-hub:v1.1.0 \
  -n fusion-hub-system
```

2. Monitor the rollout:

```bash
oc rollout status daemonset/fusion-hub -n fusion-hub-system
```

### Rollback

If issues occur:

```bash
oc rollout undo daemonset/fusion-hub -n fusion-hub-system
```

## Uninstallation

### Remove Fusion Hub

```bash
# Delete DaemonSet
oc delete -f deploy/daemonset.yaml

# Delete RuntimeClass
oc delete -f examples/runtime-fusion-hub.yaml

# Delete ConfigMap
oc delete -f deploy/configmap.yaml

# Delete RBAC
oc delete -f deploy/rbac.yaml

# Delete SCC
oc delete -f deploy/scc.yaml

# Delete Namespaces (optional)
oc delete -f deploy/namespace.yaml
```

### Clean Up Node Resources

On each node where Fusion Hub was running:

```bash
# Remove socket
rm -rf /var/run/fusion-hub

# Remove data (optional - only if you want to remove all data)
rm -rf /var/lib/fusion-hub
```

## Advanced Configuration

### Multi-Tenant Setup

For multiple tenants, create additional namespaces and configure isolation:

```bash
# Create tenant namespace
oc create namespace fusion-tenant-002

# Apply network policy
cat <<EOF | oc apply -f -
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: fusion-hub-isolation
  namespace: fusion-tenant-002
spec:
  podSelector:
    matchLabels:
      runtime: fusion-hub
  policyTypes:
  - Ingress
  - Egress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          tenant: tenant-002
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          tenant: tenant-002
EOF
```

### Custom Adapter Configuration

To use a custom adapter, update the DaemonSet args:

```bash
oc set env daemonset/fusion-hub \
  --containers=fusion-hub \
  FUSION_HUB_ADAPTER=custom-adapter \
  -n fusion-hub-system
```

## Support

For issues and support:
- Email: simon.ai@ibm.com
- IBM Support Portal: https://www.ibm.com/support

## Additional Resources

- [README.md](README.md) - Main documentation
- [Examples](examples/) - Example configurations
- [OpenShift Documentation](https://docs.openshift.com/)