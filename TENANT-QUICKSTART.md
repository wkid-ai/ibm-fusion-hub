# IBM Fusion Hub - Tenant Quick Start Guide

**5-Minute Guide to Creating and Managing Tenants**

## Prerequisites

```bash
# 1. Install the Tenant CRD
oc apply -f deploy/tenant-crd.yaml

# 2. Verify installation
oc get crd fusiontenants.fusion.ibm.com
```

## Quick Start: Create Your First Tenant

### Option 1: Small Development Tenant (Recommended for Testing)

```bash
# Create a small tenant for development
./scripts/tenant-operator.sh create examples/tenant-small.yaml

# Verify creation
oc get fusiontenants
oc get namespace | grep fusion-tenant

# Check resources
oc get all -n fusion-tenant-dev-team-alpha
```

**Resources Allocated:**
- 2-4 CPU cores
- 8-16 GiB memory
- 70 GiB storage (2 PVCs)
- 50 max pods

### Option 2: GPU-Enabled ML Tenant

```bash
# Create a GPU tenant for ML workloads
./scripts/tenant-operator.sh create examples/tenant-gpu-large.yaml

# Verify GPU allocation
oc describe resourcequota -n fusion-tenant-ml-team-prod | grep gpu
```

**Resources Allocated:**
- 16-32 CPU cores
- 64-128 GiB memory
- 4x NVIDIA A100 GPUs
- 4 TiB storage (4 PVCs)
- 200 max pods

### Option 3: Storage-Heavy Analytics Tenant

```bash
# Create a storage-optimized tenant
./scripts/tenant-operator.sh create examples/tenant-medium-storage.yaml

# Check storage allocation
oc get pvc -n fusion-tenant-analytics-prod
```

**Resources Allocated:**
- 8-16 CPU cores
- 32-64 GiB memory
- 11.5 TiB storage (5 PVCs)
- 100 max pods

## Common Operations

### List All Tenants

```bash
./scripts/tenant-operator.sh list
```

### View Tenant Details

```bash
./scripts/tenant-operator.sh show tenant-small-dev
```

### Check Resource Usage

```bash
# Get tenant namespace
TENANT_NS="fusion-tenant-dev-team-alpha"

# CPU and memory usage
oc adm top pods -n $TENANT_NS

# Storage usage
oc get pvc -n $TENANT_NS

# Quota status
oc describe resourcequota -n $TENANT_NS
```

### Deploy a Workload to Tenant

```bash
# Switch to tenant namespace
oc project fusion-tenant-dev-team-alpha

# Deploy your application
oc apply -f my-app.yaml

# Or create a simple test pod
cat <<EOF | oc apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: test-pod
  namespace: fusion-tenant-dev-team-alpha
spec:
  containers:
  - name: test
    image: nginx:latest
    resources:
      requests:
        cpu: "500m"
        memory: "512Mi"
      limits:
        cpu: "1"
        memory: "1Gi"
EOF
```

### Scale Tenant Resources

```bash
# 1. Get current config
oc get fusiontenant tenant-small-dev -o yaml > tenant-updated.yaml

# 2. Edit the file (increase CPU from 4 to 8)
sed -i 's/cpuLimit: "4"/cpuLimit: "8"/' tenant-updated.yaml

# 3. Apply changes
./scripts/tenant-operator.sh update tenant-updated.yaml
```

### Delete a Tenant

```bash
# WARNING: This deletes all data!
./scripts/tenant-operator.sh delete tenant-small-dev
```

## Custom Tenant Configuration

### Create a Custom Tenant

```bash
# Copy a template
cp examples/tenant-small.yaml my-custom-tenant.yaml

# Edit the configuration
vim my-custom-tenant.yaml
```

**Key fields to customize:**

```yaml
metadata:
  name: my-custom-tenant          # Unique name

spec:
  tenantId: "my-team-001"         # Unique ID (lowercase, alphanumeric)
  displayName: "My Team"          # Human-readable name
  
  resources:
    compute:
      cpuLimit: "8"               # Max CPU cores
      cpuRequest: "4"             # Guaranteed CPU
      memoryLimit: "32Gi"         # Max memory
      memoryRequest: "16Gi"       # Guaranteed memory
    
    gpu:
      enabled: true               # Enable GPU
      count: 2                    # Number of GPUs
      type: "nvidia.com/gpu"      # GPU type
    
    storage:
      persistentVolumes:
      - name: my-data             # PVC name
        size: "100Gi"             # Size
        storageClass: "ocs-storagecluster-ceph-rbd"
        accessModes:
        - ReadWriteOnce
```

### Apply Custom Tenant

```bash
./scripts/tenant-operator.sh create my-custom-tenant.yaml
```

## Resource Sizing Guide

### Small (Development/Testing)
- **CPU:** 2-4 cores
- **Memory:** 8-16 GiB
- **Storage:** 50-100 GiB
- **Use Case:** Dev teams, testing, small apps

### Medium (Production Apps)
- **CPU:** 8-16 cores
- **Memory:** 32-64 GiB
- **Storage:** 500 GiB - 2 TiB
- **Use Case:** Production apps, data processing

### Large (ML/AI, Big Data)
- **CPU:** 16-32+ cores
- **Memory:** 64-128+ GiB
- **GPU:** 2-8 GPUs
- **Storage:** 2-10 TiB
- **Use Case:** ML training, big data analytics

## GPU Configuration Examples

### Single GPU for Inference

```yaml
gpu:
  enabled: true
  count: 1
  type: "nvidia.com/gpu"
  model: "T4"
```

### Multiple GPUs for Training

```yaml
gpu:
  enabled: true
  count: 4
  type: "nvidia.com/gpu"
  model: "A100"
  nodeSelector:
    gpu-model: "A100"
    gpu-memory: "80GB"
```

### AMD GPUs

```yaml
gpu:
  enabled: true
  count: 2
  type: "amd.com/gpu"
  model: "MI250"
```

## Storage Configuration Examples

### Single RWO Volume (Database)

```yaml
storage:
  persistentVolumes:
  - name: db-data
    size: "500Gi"
    storageClass: "ocs-storagecluster-ceph-rbd"
    accessModes:
    - ReadWriteOnce
```

### Shared RWX Volume (Multi-Pod Access)

```yaml
storage:
  persistentVolumes:
  - name: shared-data
    size: "1Ti"
    storageClass: "ocs-storagecluster-cephfs"
    accessModes:
    - ReadWriteMany
```

### High-Performance Local Storage

```yaml
storage:
  persistentVolumes:
  - name: cache
    size: "200Gi"
    storageClass: "local-ssd"
    accessModes:
    - ReadWriteOnce
```

### Multiple Volumes for Different Purposes

```yaml
storage:
  persistentVolumes:
  - name: app-data
    size: "100Gi"
    storageClass: "ocs-storagecluster-ceph-rbd"
    accessModes:
    - ReadWriteOnce
  
  - name: shared-config
    size: "10Gi"
    storageClass: "ocs-storagecluster-cephfs"
    accessModes:
    - ReadWriteMany
  
  - name: logs
    size: "50Gi"
    storageClass: "ocs-storagecluster-ceph-rbd"
    accessModes:
    - ReadWriteOnce
```

## Troubleshooting

### Tenant Creation Fails

```bash
# Check if CRD is installed
oc get crd fusiontenants.fusion.ibm.com

# Validate YAML syntax
oc apply --dry-run=client -f my-tenant.yaml

# Check for errors
oc describe fusiontenant my-tenant
```

### Pods Can't Start (Quota Exceeded)

```bash
# Check quota usage
oc describe resourcequota -n fusion-tenant-{id}

# Increase quota by updating tenant
./scripts/tenant-operator.sh update my-tenant-updated.yaml
```

### Storage Not Available

```bash
# Check PVC status
oc get pvc -n fusion-tenant-{id}

# Check storage class exists
oc get storageclass

# Describe PVC for errors
oc describe pvc <pvc-name> -n fusion-tenant-{id}
```

### GPU Not Allocated

```bash
# Check GPU nodes
oc get nodes -l nvidia.com/gpu.present=true

# Check node labels
oc describe node <node-name> | grep nvidia

# Verify GPU device plugin
oc get pods -n nvidia-gpu-operator
```

## Monitoring Commands

```bash
# Resource usage
oc adm top pods -n fusion-tenant-{id}
oc adm top nodes

# Quota status
oc get resourcequota -n fusion-tenant-{id}

# Storage usage
oc get pvc -n fusion-tenant-{id}
df -h  # Inside pod

# GPU usage (inside GPU pod)
nvidia-smi
```

## Best Practices

1. **Start Small:** Begin with conservative resource allocations
2. **Monitor First:** Track usage before scaling up
3. **Use Labels:** Tag tenants with environment, team, cost-center
4. **Enable Isolation:** Keep network isolation enabled by default
5. **Plan Storage:** Choose appropriate storage class for workload
6. **Document:** Keep tenant configurations in version control

## Next Steps

1. ✅ Create your first tenant
2. ✅ Deploy a test workload
3. ✅ Monitor resource usage
4. ✅ Scale as needed
5. 📖 Read full guide: [MULTI-TENANT-GUIDE.md](MULTI-TENANT-GUIDE.md)

## Quick Reference

| Command | Description |
|---------|-------------|
| `./scripts/tenant-operator.sh create <file>` | Create tenant |
| `./scripts/tenant-operator.sh list` | List all tenants |
| `./scripts/tenant-operator.sh show <name>` | Show tenant details |
| `./scripts/tenant-operator.sh update <file>` | Update tenant |
| `./scripts/tenant-operator.sh delete <name>` | Delete tenant |
| `oc get fusiontenants` | List tenants (short) |
| `oc describe fusiontenant <name>` | Tenant details |
| `oc get pvc -n fusion-tenant-{id}` | List storage |
| `oc adm top pods -n fusion-tenant-{id}` | Resource usage |

---

**Need Help?** See [MULTI-TENANT-GUIDE.md](MULTI-TENANT-GUIDE.md) for detailed documentation.