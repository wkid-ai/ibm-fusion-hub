# IBM Fusion Hub - Multi-Tenant Management Guide

**Author:** simon.ai@ibm.com  
**Version:** 1.0.0

## Table of Contents

1. [Overview](#overview)
2. [Architecture](#architecture)
3. [Getting Started](#getting-started)
4. [Tenant Configuration](#tenant-configuration)
5. [Resource Allocation](#resource-allocation)
6. [GPU Configuration](#gpu-configuration)
7. [Storage Management](#storage-management)
8. [Network Isolation](#network-isolation)
9. [Security](#security)
10. [Operations](#operations)
11. [Monitoring](#monitoring)
12. [Best Practices](#best-practices)

## Overview

IBM Fusion Hub provides a robust multi-tenant architecture for OpenShift clusters, enabling you to:

- **Isolate workloads** across multiple tenants
- **Allocate resources** (CPU, memory, GPU, storage) per tenant
- **Enforce quotas** and limits automatically
- **Manage lifecycle** of tenant environments
- **Monitor usage** and performance per tenant

### Key Features

- ✅ **Custom Resource Definition (CRD)** for declarative tenant management
- ✅ **Automated resource provisioning** (namespaces, quotas, PVCs, RBAC)
- ✅ **GPU support** with configurable allocation
- ✅ **Storage profiles** for different workload types
- ✅ **Network isolation** with NetworkPolicies
- ✅ **Security controls** with Pod Security Standards

## Architecture

### Multi-Tenant Model

```
┌─────────────────────────────────────────────────────────────┐
│                    OpenShift Cluster                         │
│                                                              │
│  ┌────────────────────────────────────────────────────┐    │
│  │         Fusion Hub System (fusion-hub-system)      │    │
│  │  - CRI Runtime (DaemonSet)                         │    │
│  │  - Tenant Operator                                 │    │
│  │  - Monitoring & Metrics                            │    │
│  └────────────────────────────────────────────────────┘    │
│                                                              │
│  ┌──────────────────┐  ┌──────────────────┐  ┌──────────┐ │
│  │  Tenant A        │  │  Tenant B        │  │ Tenant C │ │
│  │  (dev-team)      │  │  (ml-training)   │  │ (data)   │ │
│  │                  │  │                  │  │          │ │
│  │  Resources:      │  │  Resources:      │  │ Res:     │ │
│  │  - 4 CPU         │  │  - 32 CPU        │  │ - 16 CPU │ │
│  │  - 16Gi RAM      │  │  - 128Gi RAM     │  │ - 64Gi   │ │
│  │  - 50Gi Storage  │  │  - 4x A100 GPU   │  │ - 5Ti    │ │
│  │                  │  │  - 2Ti Storage   │  │          │ │
│  └──────────────────┘  └──────────────────┘  └──────────┘ │
└─────────────────────────────────────────────────────────────┘
```

### Resource Hierarchy

```
FusionTenant (CRD)
    ↓
Namespace (fusion-tenant-{id})
    ↓
├── ResourceQuota (enforces limits)
├── LimitRange (default limits)
├── NetworkPolicy (isolation)
├── PersistentVolumeClaims (storage)
├── ServiceAccount (identity)
└── RoleBinding (permissions)
```

## Getting Started

### Prerequisites

1. **OpenShift cluster** with admin access
2. **IBM Fusion Hub** installed (see [INSTALL.md](INSTALL.md))
3. **yq** tool installed for YAML processing
4. **oc** CLI configured and authenticated

### Install Tenant CRD

```bash
# Install the FusionTenant Custom Resource Definition
oc apply -f deploy/tenant-crd.yaml

# Verify CRD installation
oc get crd fusiontenants.fusion.ibm.com
```

### Install Tenant Operator

The tenant operator automates tenant lifecycle management:

```bash
# The operator script is located at:
scripts/tenant-operator.sh

# Make it executable (already done)
chmod +x scripts/tenant-operator.sh
```

## Tenant Configuration

### Tenant Specification

A tenant is defined using the `FusionTenant` CRD:

```yaml
apiVersion: fusion.ibm.com/v1alpha1
kind: FusionTenant
metadata:
  name: my-tenant
spec:
  tenantId: "unique-tenant-id"
  displayName: "My Tenant"
  resources:
    compute: {...}
    gpu: {...}
    storage: {...}
  networking: {...}
  security: {...}
  quotas: {...}
```

### Tenant Profiles

We provide three pre-configured tenant profiles:

#### 1. Small Development Tenant

**Use Case:** Development teams, testing, small workloads

```bash
# Create from template
oc apply -f examples/tenant-small.yaml
```

**Resources:**
- CPU: 2-4 cores
- Memory: 8-16 GiB
- Storage: 70 GiB (2 PVCs)
- Max Pods: 50

#### 2. Large GPU Tenant

**Use Case:** ML training, AI workloads, GPU-intensive tasks

```bash
# Create from template
oc apply -f examples/tenant-gpu-large.yaml
```

**Resources:**
- CPU: 16-32 cores
- Memory: 64-128 GiB
- GPU: 4x NVIDIA A100
- Storage: 4 TiB (4 PVCs)
- Max Pods: 200

#### 3. Medium Storage Tenant

**Use Case:** Data analytics, ETL, storage-intensive workloads

```bash
# Create from template
oc apply -f examples/tenant-medium-storage.yaml
```

**Resources:**
- CPU: 8-16 cores
- Memory: 32-64 GiB
- Storage: 11.5 TiB (5 PVCs)
- Max Pods: 100

## Resource Allocation

### Compute Resources

Configure CPU and memory allocation:

```yaml
spec:
  resources:
    compute:
      cpuLimit: "16"          # Maximum CPU cores
      cpuRequest: "8"         # Guaranteed CPU cores
      memoryLimit: "64Gi"     # Maximum memory
      memoryRequest: "32Gi"   # Guaranteed memory
      nodeSelector:           # Target specific nodes
        workload-type: "compute-intensive"
```

**Resource Units:**
- CPU: Cores (e.g., "4", "8", "16")
- Memory: Gi, Mi, Ti (e.g., "16Gi", "512Mi", "1Ti")

### Resource Quotas

Quotas are automatically enforced:

```yaml
spec:
  quotas:
    maxPods: 100           # Maximum pods
    maxServices: 20        # Maximum services
    maxSecrets: 30         # Maximum secrets
    maxConfigMaps: 40      # Maximum configmaps
```

### Node Selection

Target specific node types:

```yaml
spec:
  resources:
    compute:
      nodeSelector:
        node-role.kubernetes.io/worker: ""
        storage-optimized: "true"
        zone: "us-east-1a"
```

## GPU Configuration

### Enable GPU Resources

```yaml
spec:
  resources:
    gpu:
      enabled: true
      count: 4                    # Number of GPUs
      type: "nvidia.com/gpu"      # GPU resource type
      model: "A100"               # Specific GPU model
      nodeSelector:
        nvidia.com/gpu.present: "true"
        gpu-model: "A100"
```

### Supported GPU Types

- **NVIDIA:** `nvidia.com/gpu`
- **AMD:** `amd.com/gpu`
- **Intel:** `intel.com/gpu`

### GPU Models

Common GPU models:
- **NVIDIA A100** - High-performance AI/ML training
- **NVIDIA V100** - General-purpose GPU computing
- **NVIDIA T4** - Inference and edge computing
- **AMD MI250** - High-performance computing

### GPU Node Requirements

Ensure nodes have:

1. **GPU drivers installed**
2. **NVIDIA Device Plugin** (for NVIDIA GPUs)
3. **Appropriate node labels:**
   ```bash
   oc label node <node-name> nvidia.com/gpu.present=true
   oc label node <node-name> gpu-model=A100
   ```

### Example: ML Training Tenant with GPUs

```yaml
apiVersion: fusion.ibm.com/v1alpha1
kind: FusionTenant
metadata:
  name: ml-training-prod
spec:
  tenantId: "ml-prod-001"
  displayName: "ML Training Production"
  
  resources:
    compute:
      cpuLimit: "32"
      cpuRequest: "16"
      memoryLimit: "128Gi"
      memoryRequest: "64Gi"
    
    gpu:
      enabled: true
      count: 8              # 8 GPUs for distributed training
      type: "nvidia.com/gpu"
      model: "A100"
      nodeSelector:
        nvidia.com/gpu.present: "true"
        gpu-model: "A100"
        gpu-memory: "80GB"  # A100 80GB variant
```

## Storage Management

### Storage Types

Configure multiple storage volumes per tenant:

```yaml
spec:
  resources:
    storage:
      persistentVolumes:
      - name: data-volume
        size: "1Ti"
        storageClass: "ocs-storagecluster-ceph-rbd"
        accessModes:
        - ReadWriteOnce
      
      - name: shared-workspace
        size: "500Gi"
        storageClass: "ocs-storagecluster-cephfs"
        accessModes:
        - ReadWriteMany
      
      ephemeralStorage: "100Gi"
```

### Storage Classes

Common OpenShift storage classes:

| Storage Class | Type | Use Case | Access Mode |
|--------------|------|----------|-------------|
| `ocs-storagecluster-ceph-rbd` | Block | Databases, single-pod | RWO |
| `ocs-storagecluster-cephfs` | File | Shared data | RWX |
| `local-ssd` | Local | High-performance cache | RWO |
| `nfs-storage` | NFS | Legacy apps | RWX |

### Access Modes

- **ReadWriteOnce (RWO):** Single node read-write
- **ReadOnlyMany (ROX):** Multiple nodes read-only
- **ReadWriteMany (RWX):** Multiple nodes read-write

### Storage Profiles

#### High-Performance Storage (ML/AI)

```yaml
storage:
  persistentVolumes:
  - name: training-data
    size: "2Ti"
    storageClass: "local-ssd"  # Fast local storage
    accessModes:
    - ReadWriteOnce
  
  - name: model-checkpoints
    size: "500Gi"
    storageClass: "ocs-storagecluster-ceph-rbd"
    accessModes:
    - ReadWriteOnce
```

#### Shared Data Storage (Analytics)

```yaml
storage:
  persistentVolumes:
  - name: raw-data
    size: "5Ti"
    storageClass: "ocs-storagecluster-cephfs"
    accessModes:
    - ReadWriteMany  # Multiple pods can access
  
  - name: processed-data
    size: "3Ti"
    storageClass: "ocs-storagecluster-cephfs"
    accessModes:
    - ReadWriteMany
```

## Network Isolation

### Enable Network Isolation

```yaml
spec:
  networking:
    isolation: true
    allowedNamespaces:
    - "fusion-hub-system"
    - "shared-services"
    ingressEnabled: true
    egressEnabled: true
```

### Network Policies

Automatically created NetworkPolicies:

1. **Default Deny:** Block all traffic by default
2. **Allow Same Tenant:** Allow traffic within tenant namespace
3. **Allow System:** Allow traffic to/from fusion-hub-system
4. **Allow DNS:** Allow DNS queries

### Custom Network Rules

Add custom ingress/egress rules:

```yaml
# Custom NetworkPolicy for specific access
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-database
  namespace: fusion-tenant-myapp
spec:
  podSelector:
    matchLabels:
      app: web
  policyTypes:
  - Egress
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          name: database-namespace
    ports:
    - protocol: TCP
      port: 5432
```

## Security

### Pod Security Standards

Configure security level:

```yaml
spec:
  security:
    podSecurityStandard: baseline  # privileged, baseline, or restricted
    allowPrivileged: false
    allowHostNetwork: false
    allowHostPID: false
```

### Security Levels

| Level | Description | Use Case |
|-------|-------------|----------|
| `privileged` | No restrictions | System components |
| `baseline` | Minimal restrictions | Most workloads |
| `restricted` | Highly restricted | Untrusted workloads |

### Security Best Practices

1. **Use `baseline` or `restricted`** for tenant workloads
2. **Enable network isolation** by default
3. **Limit privileged containers** to specific use cases
4. **Use ServiceAccounts** for pod identity
5. **Rotate secrets** regularly

## Operations

### Create a Tenant

```bash
# Using the operator script
./scripts/tenant-operator.sh create examples/tenant-small.yaml

# Or directly with oc
oc apply -f examples/tenant-small.yaml
```

### List All Tenants

```bash
./scripts/tenant-operator.sh list

# Or with oc
oc get fusiontenants
```

### Show Tenant Details

```bash
./scripts/tenant-operator.sh show tenant-small-dev

# Check resource usage
oc describe resourcequota -n fusion-tenant-dev-team-alpha
```

### Update Tenant Resources

```bash
# Edit the tenant YAML file
vim examples/tenant-small.yaml

# Apply changes
./scripts/tenant-operator.sh update examples/tenant-small.yaml
```

### Delete a Tenant

```bash
./scripts/tenant-operator.sh delete tenant-small-dev

# This will:
# - Delete the namespace and all resources
# - Delete the FusionTenant CR
# - Clean up PVCs (data will be lost!)
```

### Scale Tenant Resources

To increase resources for an existing tenant:

```bash
# 1. Get current tenant config
oc get fusiontenant my-tenant -o yaml > my-tenant-updated.yaml

# 2. Edit resources
vim my-tenant-updated.yaml
# Change cpuLimit from "4" to "8"
# Change memoryLimit from "16Gi" to "32Gi"

# 3. Apply changes
oc apply -f my-tenant-updated.yaml

# 4. Update quotas
./scripts/tenant-operator.sh update my-tenant-updated.yaml
```

## Monitoring

### Resource Usage

Check tenant resource consumption:

```bash
# CPU and Memory usage
oc adm top pods -n fusion-tenant-{tenant-id}

# Storage usage
oc get pvc -n fusion-tenant-{tenant-id}

# Quota status
oc describe resourcequota -n fusion-tenant-{tenant-id}
```

### GPU Monitoring

For GPU-enabled tenants:

```bash
# Check GPU allocation
oc describe node <gpu-node> | grep nvidia.com/gpu

# Monitor GPU usage (requires NVIDIA DCGM)
oc exec -n fusion-tenant-{tenant-id} <pod-name> -- nvidia-smi
```

### Metrics and Alerts

Set up Prometheus alerts for:

- **CPU/Memory usage** > 80% of quota
- **Storage usage** > 90% of PVC size
- **Pod count** approaching quota limit
- **GPU utilization** < 20% (underutilization)

## Best Practices

### 1. Resource Planning

- **Start small:** Begin with conservative resource allocations
- **Monitor usage:** Track actual consumption before scaling
- **Plan for growth:** Leave 20-30% headroom in quotas
- **Use requests wisely:** Set requests at 50-70% of limits

### 2. Storage Strategy

- **Separate concerns:** Use different PVCs for different data types
- **Choose appropriate storage class:** Match performance to workload
- **Plan for backups:** Use storage classes with snapshot support
- **Monitor growth:** Set up alerts for storage usage

### 3. GPU Optimization

- **Right-size GPU allocation:** Don't over-provision
- **Use GPU scheduling:** Leverage node selectors and taints
- **Monitor utilization:** Track GPU usage to optimize allocation
- **Consider time-slicing:** For development workloads

### 4. Security Hardening

- **Principle of least privilege:** Grant minimum necessary permissions
- **Network isolation:** Enable by default, open selectively
- **Regular audits:** Review tenant configurations quarterly
- **Secrets management:** Use external secret stores (Vault, etc.)

### 5. Multi-Tenancy Patterns

#### Pattern 1: Team-Based Tenants
```
tenant-dev-team-a
tenant-dev-team-b
tenant-qa-team-a
tenant-prod-team-a
```

#### Pattern 2: Environment-Based Tenants
```
tenant-dev-shared
tenant-staging-shared
tenant-prod-app1
tenant-prod-app2
```

#### Pattern 3: Customer-Based Tenants (SaaS)
```
tenant-customer-acme
tenant-customer-globex
tenant-customer-initech
```

### 6. Cost Optimization

- **Use node selectors:** Target cost-effective node types
- **Implement autoscaling:** Scale resources based on demand
- **Monitor idle resources:** Identify and reclaim unused capacity
- **Use spot instances:** For non-critical workloads

## Troubleshooting

### Tenant Creation Fails

```bash
# Check CRD installation
oc get crd fusiontenants.fusion.ibm.com

# Check operator logs
oc logs -n fusion-hub-system -l app=fusion-hub

# Validate tenant YAML
oc apply --dry-run=client -f examples/tenant-small.yaml
```

### Resource Quota Exceeded

```bash
# Check current usage
oc describe resourcequota -n fusion-tenant-{id}

# Increase quota
# Edit tenant YAML and update
./scripts/tenant-operator.sh update examples/tenant-updated.yaml
```

### GPU Not Available

```bash
# Check GPU nodes
oc get nodes -l nvidia.com/gpu.present=true

# Check GPU device plugin
oc get pods -n nvidia-gpu-operator

# Verify node labels
oc describe node <gpu-node> | grep nvidia
```

### Storage Issues

```bash
# Check PVC status
oc get pvc -n fusion-tenant-{id}

# Check storage class
oc get storageclass

# Check PV availability
oc get pv | grep Available
```

## Next Steps

1. **Deploy your first tenant:** Start with `tenant-small.yaml`
2. **Monitor resource usage:** Set up dashboards
3. **Implement automation:** Integrate with CI/CD
4. **Scale gradually:** Add more tenants as needed
5. **Review and optimize:** Regular performance reviews

## Support

For issues or questions:
- **Email:** simon.ai@ibm.com
- **Documentation:** See [README.md](README.md)
- **Troubleshooting:** See [TROUBLESHOOTING.md](TROUBLESHOOTING.md)

---

**IBM Fusion Hub** - Enterprise Multi-Tenant Container Runtime for OpenShift  
Copyright © 2024 IBM Corporation. All rights reserved.