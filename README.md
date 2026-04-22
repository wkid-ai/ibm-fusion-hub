# IBM Fusion Hub

IBM Fusion Hub is a modular container runtime interface (CRI) for OpenShift that manages pod lifecycle in single-tenant environments. It provides a flexible runtime adapter system that allows different container runtimes and resource managers to be configured within an OpenShift cluster.

**Author:** simon.ai@ibm.com  
**Copyright:** © 2026 IBM Corporation. All rights reserved.

## Overview

IBM Fusion Hub enables:
- **Single-tenant isolation** within OpenShift clusters
- **Multi-CRI support** through RuntimeClass configuration
- **Flexible adapter system** for different workload types
- **OpenShift-native integration** with security contexts and namespaces
- **Resource management** for specialized workloads

## OpenShift Version

IBM Fusion Hub is designed for OpenShift 4.12+ (Kubernetes v1.25+)

## Architecture

```
┌─────────────────────────────────────────┐
│         OpenShift Cluster               │
│  ┌───────────────────────────────────┐  │
│  │   IBM Fusion Hub CRI              │  │
│  │  ┌─────────────┐  ┌─────────────┐ │  │
│  │  │  Adapter 1  │  │  Adapter 2  │ │  │
│  │  │  (Default)  │  │  (Custom)   │ │  │
│  │  └─────────────┘  └─────────────┘ │  │
│  └───────────────────────────────────┘  │
│           │                              │
│  ┌────────▼──────────────────────────┐  │
│  │   Container Runtime (CRI-O)       │  │
│  └───────────────────────────────────┘  │
└─────────────────────────────────────────┘
```

## Command Line Options

IBM Fusion Hub execution creates a unix socket with the following configuration options:

```bash
--adapter-name                     Adapter name (default: "openshift")
--enable-pod-network               Enable pod network namespace
--enable-pod-persistence           Enable pod and container persistence in cache
--network-bin-dir string           Directory for network binaries (default: "/opt/cni/bin")
--network-conf-dir string          Directory for network plugin configs (default: "/etc/cni/net.d")
--remote-runtime-endpoints         Remote runtime endpoints for RuntimeClass support
                                   Format: "default:/var/run/crio/crio.sock"
--resources-cache-path string      Path for image, container, and sandbox cache (default: "/var/lib/fusion-hub/")
--root-dir string                  Root directory for Fusion Hub metadata (default: "/var/lib/fusion-hub")
--sandbox-image string             Sandbox container image (default: "registry.redhat.io/openshift4/ose-pause:latest")
--socket-path string               Socket path for Fusion Hub (default: "/var/run/fusion-hub.sock")
--stream-addr string               IP address for streaming server
--stream-port string               Port for streaming server (default: "10010")
--tenant-id string                 Tenant identifier for single-tenant isolation
--openshift-namespace string       OpenShift namespace for tenant workloads
```

## Network Namespace

IBM Fusion Hub supports pod network namespace configuration using CNI plugins. Enable with `--enable-pod-network`.

## Pod Persistence

Pod and container metadata can be persisted to disk by enabling `--enable-pod-persistence`.

## OpenShift Multi-CRI Support

IBM Fusion Hub leverages [RuntimeClass](https://kubernetes.io/docs/concepts/containers/runtime-class/) to provide multi-CRI support in OpenShift:

### Configuration Scenarios

1. **Default Remote CRI**: Configure a default CRI (CRI-O) for standard workloads
2. **Fusion Hub as Default**: Use Fusion Hub for all workloads by default
3. **Multiple Runtime Endpoints**: Configure multiple CRI endpoints for different workload types

### RuntimeClass Configuration

```yaml
apiVersion: node.k8s.io/v1
kind: RuntimeClass
metadata:
  name: fusion-hub
handler: fusion-hub
```

Apply the RuntimeClass:
```bash
oc apply -f examples/runtime-fusion-hub.yaml
```

### Pod Specification

To use IBM Fusion Hub runtime, specify the `runtimeClassName` in your pod spec:

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: my-workload
spec:
  runtimeClassName: fusion-hub
  containers:
  - name: app
    image: fusion-hub/registry.access.redhat.com/ubi9/ubi:latest
```

## Image Specification

IBM Fusion Hub supports multiple image repositories. Images must be prefixed with `fusion-hub/` to identify them for the Fusion Hub runtime.

### Supported Repositories

#### 1. Container Registry (Default)
Standard container registries (Quay.io, Docker Hub, Red Hat Registry):

```yaml
image: fusion-hub/registry.access.redhat.com/ubi9/ubi:latest
```

#### 2. OpenShift Internal Registry
Images from OpenShift's internal registry:

```yaml
image: fusion-hub/image-registry.openshift-image-registry.svc:5000/myproject/myapp:latest
```

#### 3. Local Images
Pre-loaded images from persistent volumes:

```yaml
image: fusion-hub/local-image.myapp.img
```

## Adapters

IBM Fusion Hub uses adapters to support different runtime environments. Configure with `--adapter-name`.

### OpenShift Adapter (Default)

The OpenShift adapter provides native integration with OpenShift features:

#### Features
- **Security Context Constraints (SCC)** integration
- **OpenShift SDN/OVN** networking support
- **Service mesh** compatibility
- **Multi-tenancy** with namespace isolation
- **Resource quotas** and limits enforcement

#### Configuration

Environment variables for OpenShift adapter:

- **FUSION_HUB_TENANT_ID**: Tenant identifier for isolation
- **FUSION_HUB_NAMESPACE**: OpenShift namespace for workloads
- **FUSION_HUB_SCC**: Security Context Constraint to apply
- **FUSION_HUB_NETWORK_POLICY**: Network policy enforcement (true/false)

#### Container Environment Variables

Configure workload execution with these environment variables:

**OpenShift Authentication:**
- **OPENSHIFT_TOKEN**: Service account token
- **OPENSHIFT_API_URL**: OpenShift API server URL
- **OPENSHIFT_NAMESPACE**: Target namespace

**Resource Configuration:**
- **RESOURCE_CPU_REQUEST**: CPU request (e.g., "500m")
- **RESOURCE_CPU_LIMIT**: CPU limit (e.g., "2")
- **RESOURCE_MEMORY_REQUEST**: Memory request (e.g., "512Mi")
- **RESOURCE_MEMORY_LIMIT**: Memory limit (e.g., "2Gi")

**Storage Configuration:**
- **STORAGE_CLASS**: StorageClass for PVCs
- **STORAGE_SIZE**: Storage size request

## Persistent Storage

### OpenShift Storage Configuration

IBM Fusion Hub integrates with OpenShift storage:

1. **Create PersistentVolumeClaim:**
```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: fusion-hub-storage
  namespace: fusion-tenant
spec:
  accessModes:
  - ReadWriteMany
  resources:
    requests:
      storage: 10Gi
  storageClassName: ocs-storagecluster-cephfs
```

2. **Mount in Pod:**
```yaml
volumeMounts:
- name: fusion-storage
  mountPath: "/fusion-hub"
volumes:
- name: fusion-storage
  persistentVolumeClaim:
    claimName: fusion-hub-storage
```

## Job Results

Job results are stored in the configured persistent volume at:
```
/<PVC_MOUNT>/<TENANT_ID>/<POD_ID>/<CONTAINER_ID>
```

Retrieve results using:
```bash
oc cp <pod-name>:/fusion-hub/<tenant>/<pod-id>/<container-id> ./local-path
```

## Example Deployments

### Simple Workload with Storage

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: fusion-hub-job
  namespace: fusion-tenant
spec:
  template:
    spec:
      runtimeClassName: fusion-hub
      serviceAccountName: fusion-hub-sa
      containers:
      - name: workload
        image: fusion-hub/registry.access.redhat.com/ubi9/ubi:latest
        command: ["bash", "-c", "echo 'Hello from Fusion Hub' > /fusion-hub/output.txt"]
        env:
        - name: OPENSHIFT_TOKEN
          valueFrom:
            secretKeyRef:
              name: fusion-hub-secret
              key: token
        - name: RESOURCE_CPU_REQUEST
          value: "500m"
        - name: RESOURCE_MEMORY_REQUEST
          value: "512Mi"
        volumeMounts:
        - name: fusion-storage
          mountPath: "/fusion-hub"
      restartPolicy: Never
      volumes:
      - name: fusion-storage
        persistentVolumeClaim:
          claimName: fusion-hub-storage
```

### Multi-Container Workload

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: fusion-hub-multi
  namespace: fusion-tenant
spec:
  runtimeClassName: fusion-hub
  serviceAccountName: fusion-hub-sa
  containers:
  - name: app
    image: fusion-hub/registry.access.redhat.com/ubi9/ubi:latest
    command: ["sleep", "3600"]
    env:
    - name: FUSION_HUB_TENANT_ID
      value: "tenant-001"
  - name: sidecar
    image: fusion-hub/registry.access.redhat.com/ubi9/ubi-minimal:latest
    command: ["sleep", "3600"]
```

## Installation

### Prerequisites

- OpenShift 4.12 or later
- Cluster admin access
- CRI-O runtime (default in OpenShift)

### Deployment Steps

1. **Create Namespace:**
```bash
oc create namespace fusion-hub-system
```

2. **Create Service Account:**
```bash
oc create serviceaccount fusion-hub -n fusion-hub-system
```

3. **Apply RBAC:**
```bash
oc apply -f deploy/rbac.yaml
```

4. **Deploy Fusion Hub:**
```bash
oc apply -f deploy/daemonset.yaml
```

5. **Create RuntimeClass:**
```bash
oc apply -f examples/runtime-fusion-hub.yaml
```

### Verification

```bash
# Check DaemonSet status
oc get daemonset -n fusion-hub-system

# Check RuntimeClass
oc get runtimeclass fusion-hub

# View logs
oc logs -n fusion-hub-system -l app=fusion-hub
```

## Security

### Security Context Constraints

IBM Fusion Hub requires specific SCCs for operation:

```yaml
apiVersion: security.openshift.io/v1
kind: SecurityContextConstraints
metadata:
  name: fusion-hub-scc
allowPrivilegedContainer: true
allowHostDirVolumePlugin: true
allowHostNetwork: true
allowHostPID: true
allowHostPorts: true
runAsUser:
  type: RunAsAny
seLinuxContext:
  type: RunAsAny
fsGroup:
  type: RunAsAny
```

### Network Policies

Implement network policies for tenant isolation:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: fusion-hub-isolation
  namespace: fusion-tenant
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
          tenant: fusion-tenant
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          tenant: fusion-tenant
```

## Monitoring

### Metrics

IBM Fusion Hub exposes Prometheus metrics:

- `fusion_hub_pods_total`: Total number of pods managed
- `fusion_hub_containers_total`: Total number of containers
- `fusion_hub_runtime_operations_total`: Runtime operation count
- `fusion_hub_runtime_operation_duration_seconds`: Operation duration

### Logging

Logs are available through OpenShift logging:

```bash
oc logs -n fusion-hub-system -l app=fusion-hub --tail=100 -f
```

## Troubleshooting

### Common Issues

1. **Pod fails to start:**
   - Check RuntimeClass configuration
   - Verify image prefix includes `fusion-hub/`
   - Review pod events: `oc describe pod <pod-name>`

2. **Network connectivity issues:**
   - Verify CNI plugin configuration
   - Check network policies
   - Review SDN/OVN logs

3. **Storage access problems:**
   - Verify PVC is bound
   - Check StorageClass availability
   - Review volume mount permissions

### Debug Mode

Enable debug logging:

```bash
oc set env daemonset/fusion-hub -n fusion-hub-system KLOG_V=5
```

## Contributing

Contributions are welcome! Please contact simon.ai@ibm.com for contribution guidelines.

## License

Licensed under the Apache License, Version 2.0. See LICENSE file for details.

## Support

For support and questions:
- Email: simon.ai@ibm.com
- IBM Support Portal: https://www.ibm.com/support

---

**IBM Fusion Hub** - Empowering Single-Tenant OpenShift Environments