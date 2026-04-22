# IBM Fusion Hub - Quick Start Guide

**Author:** simon.ai@ibm.com  
**Copyright:** © 2026 IBM Corporation

## Prerequisites

- OpenShift 4.12+ cluster
- Cluster admin access
- `oc` CLI installed
- Docker or Podman installed locally

## Quick Deployment (5 minutes)

### Step 1: Clone or Download

```bash
cd ibm-fusion-hub
```

### Step 2: Login to OpenShift

```bash
oc login <your-openshift-cluster>
```

### Step 3: Run the Automated Build and Deploy Script

```bash
./build-and-deploy.sh
```

This script will:
1. Enable the OpenShift internal registry
2. Create required namespaces
3. Build the container image
4. Push to the internal registry
5. Deploy all components
6. Label worker nodes
7. Create RuntimeClass

### Step 4: Verify Deployment

```bash
# Check DaemonSet
oc get daemonset -n fusion-hub-system

# Check pods
oc get pods -n fusion-hub-system

# View logs
oc logs -n fusion-hub-system -l app=fusion-hub --tail=50
```

## Deploy a Test Workload

### Step 1: Create Storage

```bash
oc apply -f examples/pvc-storage.yaml
```

### Step 2: Create Secrets (Optional)

```bash
oc create secret generic fusion-hub-secret \
  --from-literal=token=test-token \
  --from-literal=api-url=https://api.example.com \
  --from-literal=tenant-id=tenant-001 \
  -n fusion-tenant
```

### Step 3: Deploy Test Job

```bash
oc apply -f examples/job-simple-workload.yaml
```

### Step 4: Check Job Status

```bash
# Watch job
oc get jobs -n fusion-tenant -w

# Check pod
oc get pods -n fusion-tenant

# View logs
oc logs -n fusion-tenant <pod-name>
```

## Troubleshooting

### Image Pull Error

If you see "unauthorized: access to the requested resource is not authorized":

**Solution:** The image needs to be built first. Run:
```bash
./build-and-deploy.sh
```

### DaemonSet Not Starting

Check if nodes are labeled:
```bash
oc get nodes -l fusion-hub=enabled
```

If no nodes are labeled:
```bash
oc label nodes -l node-role.kubernetes.io/worker fusion-hub=enabled
```

### Pod Stuck in Pending

Check events:
```bash
oc describe pod -n fusion-hub-system <pod-name>
```

Common issues:
- SCC not applied: `oc apply -f deploy/scc.yaml`
- RBAC not configured: `oc apply -f deploy/rbac.yaml`

### Socket Not Created

Check pod logs:
```bash
oc logs -n fusion-hub-system <pod-name>
```

Verify hostPath permissions:
```bash
oc debug node/<node-name>
chroot /host
ls -la /var/run/fusion-hub
ls -la /var/lib/fusion-hub
```

## Manual Build (Alternative)

If the automated script doesn't work, follow these manual steps:

### 1. Enable Internal Registry

```bash
oc patch configs.imageregistry.operator.openshift.io/cluster --type merge \
  --patch '{"spec":{"managementState":"Managed","defaultRoute":true}}'
```

### 2. Get Registry Route

```bash
REGISTRY=$(oc get route default-route -n openshift-image-registry -o jsonpath='{.spec.host}')
echo $REGISTRY
```

### 3. Login to Registry

```bash
TOKEN=$(oc whoami -t)
docker login -u $(oc whoami) -p $TOKEN $REGISTRY
```

### 4. Build and Push

```bash
docker build -t $REGISTRY/fusion-hub-system/fusion-hub:v1.0.0 .
docker push $REGISTRY/fusion-hub-system/fusion-hub:v1.0.0
```

### 5. Update DaemonSet

```bash
sed -i 's|quay.io/ibm/fusion-hub:latest|image-registry.openshift-image-registry.svc:5000/fusion-hub-system/fusion-hub:v1.0.0|g' deploy/daemonset.yaml
```

### 6. Deploy

```bash
oc apply -f deploy/namespace.yaml
oc apply -f deploy/scc.yaml
oc apply -f deploy/rbac.yaml
oc apply -f deploy/configmap.yaml
oc label nodes -l node-role.kubernetes.io/worker fusion-hub=enabled
oc apply -f deploy/daemonset.yaml
oc apply -f examples/runtime-fusion-hub.yaml
```

## Verification Commands

```bash
# Check all components
oc get all -n fusion-hub-system

# Check RuntimeClass
oc get runtimeclass

# Check node labels
oc get nodes --show-labels | grep fusion-hub

# Check SCC
oc get scc fusion-hub-scc

# Check service account
oc get sa -n fusion-hub-system

# View detailed pod info
oc describe pod -n fusion-hub-system -l app=fusion-hub
```

## Next Steps

1. **Read Full Documentation**: See [README.md](README.md) for complete features
2. **Installation Guide**: See [INSTALL.md](INSTALL.md) for detailed setup
3. **Build Guide**: See [BUILD.md](BUILD.md) for advanced build options
4. **Deploy Workloads**: Check [examples/](examples/) directory

## Getting Help

- **Email**: simon.ai@ibm.com
- **Logs**: `oc logs -n fusion-hub-system -l app=fusion-hub`
- **Events**: `oc get events -n fusion-hub-system --sort-by='.lastTimestamp'`
- **Debug**: `oc debug node/<node-name>`

## Clean Up

To remove IBM Fusion Hub:

```bash
oc delete -f deploy/daemonset.yaml
oc delete -f examples/runtime-fusion-hub.yaml
oc delete -f deploy/configmap.yaml
oc delete -f deploy/rbac.yaml
oc delete -f deploy/scc.yaml
oc delete -f deploy/namespace.yaml
oc label nodes -l fusion-hub=enabled fusion-hub-
```

---

**IBM Fusion Hub** - Single Tenant OpenShift Runtime