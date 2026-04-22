# IBM Fusion Hub - Tenant User Guide

**How to Access and Use Your Tenant Environment**

## Overview

This guide explains how tenant users (like dev-team-alpha) can access and use their allocated environment in IBM Fusion Hub.

## Table of Contents

1. [Getting Access](#getting-access)
2. [Logging In](#logging-in)
3. [Understanding Your Environment](#understanding-your-environment)
4. [Deploying Applications](#deploying-applications)
5. [Using Storage](#using-storage)
6. [Using GPUs](#using-gpus)
7. [Monitoring Resources](#monitoring-resources)
8. [Common Tasks](#common-tasks)
9. [Troubleshooting](#troubleshooting)

## Getting Access

### Step 1: Receive Your Tenant Information

Your cluster administrator will provide you with:

1. **Tenant ID:** `dev-team-alpha` (example)
2. **Namespace:** `fusion-tenant-dev-team-alpha`
3. **OpenShift Cluster URL:** `https://console.openshift.example.com`
4. **Authentication Method:** LDAP, OAuth, or ServiceAccount token

### Step 2: Get Your Credentials

#### Option A: LDAP/OAuth (Recommended)

Your administrator will add you to the appropriate LDAP/OAuth group:

```bash
# Group name format
fusion-tenant-dev-team-alpha-users
```

#### Option B: ServiceAccount Token

Your administrator will provide a ServiceAccount token:

```bash
# Token will be provided securely
export TOKEN="eyJhbGciOiJSUzI1NiIsImtpZCI6..."
```

## Logging In

### Using oc CLI

#### Method 1: Interactive Login (LDAP/OAuth)

```bash
# Login to OpenShift
oc login https://api.openshift.example.com:6443

# Enter your username and password when prompted
Username: john.doe@example.com
Password: ********

# Switch to your tenant namespace
oc project fusion-tenant-dev-team-alpha
```

#### Method 2: Token Login (ServiceAccount)

```bash
# Login with token
oc login --token=$TOKEN --server=https://api.openshift.example.com:6443

# Switch to your tenant namespace
oc project fusion-tenant-dev-team-alpha
```

#### Method 3: Using kubeconfig

```bash
# Your admin provides a kubeconfig file
export KUBECONFIG=/path/to/dev-team-alpha-kubeconfig.yaml

# Verify access
oc whoami
oc project
```

### Using OpenShift Web Console

1. **Navigate to:** `https://console.openshift.example.com`
2. **Login** with your credentials
3. **Select Project:** Choose `fusion-tenant-dev-team-alpha` from the dropdown
4. **Start working!**

### Verify Your Access

```bash
# Check your current project
oc project
# Output: Using project "fusion-tenant-dev-team-alpha" on server "https://api.openshift.example.com:6443"

# Check your permissions
oc auth can-i create pods
# Output: yes

oc auth can-i create deployments
# Output: yes

# View your resource quota
oc describe quota
```

## Understanding Your Environment

### Your Namespace

Everything you create lives in your namespace:

```bash
# View namespace details
oc describe namespace fusion-tenant-dev-team-alpha

# See what's in your namespace
oc get all
```

### Your Resource Quota

Check your allocated resources:

```bash
# View quota
oc describe resourcequota

# Example output:
Name:            dev-team-alpha-quota
Namespace:       fusion-tenant-dev-team-alpha
Resource         Used   Hard
--------         ----   ----
limits.cpu       2      4
limits.memory    8Gi    16Gi
pods             5      50
requests.cpu     1      2
requests.memory  4Gi    8Gi
```

### Your Storage

List available storage:

```bash
# View PVCs
oc get pvc

# Example output:
NAME         STATUS   VOLUME    CAPACITY   ACCESS MODES   STORAGECLASS
dev-data     Bound    pvc-123   50Gi       RWO            ocs-storagecluster-ceph-rbd
dev-shared   Bound    pvc-456   20Gi       RWX            ocs-storagecluster-cephfs
```

## Deploying Applications

### Example 1: Simple Web Application

```bash
# Create a deployment
cat <<EOF | oc apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: my-web-app
  namespace: fusion-tenant-dev-team-alpha
spec:
  replicas: 2
  selector:
    matchLabels:
      app: my-web-app
  template:
    metadata:
      labels:
        app: my-web-app
    spec:
      containers:
      - name: web
        image: nginx:latest
        ports:
        - containerPort: 80
        resources:
          requests:
            cpu: "250m"
            memory: "256Mi"
          limits:
            cpu: "500m"
            memory: "512Mi"
EOF

# Expose the service
oc expose deployment my-web-app --port=80

# Create a route (external access)
oc expose service my-web-app

# Get the URL
oc get route my-web-app
```

### Example 2: Application with Storage

```bash
# Create deployment using your PVC
cat <<EOF | oc apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: data-app
  namespace: fusion-tenant-dev-team-alpha
spec:
  replicas: 1
  selector:
    matchLabels:
      app: data-app
  template:
    metadata:
      labels:
        app: data-app
    spec:
      containers:
      - name: app
        image: postgres:14
        env:
        - name: POSTGRES_PASSWORD
          value: "changeme"
        volumeMounts:
        - name: data
          mountPath: /var/lib/postgresql/data
        resources:
          requests:
            cpu: "500m"
            memory: "1Gi"
          limits:
            cpu: "1"
            memory: "2Gi"
      volumes:
      - name: data
        persistentVolumeClaim:
          claimName: dev-data
EOF
```

### Example 3: Batch Job

```bash
# Run a one-time job
cat <<EOF | oc apply -f -
apiVersion: batch/v1
kind: Job
metadata:
  name: data-processing
  namespace: fusion-tenant-dev-team-alpha
spec:
  template:
    spec:
      containers:
      - name: processor
        image: python:3.9
        command: ["python", "-c"]
        args:
        - |
          import time
          print("Processing data...")
          time.sleep(30)
          print("Done!")
        resources:
          requests:
            cpu: "1"
            memory: "2Gi"
          limits:
            cpu: "2"
            memory: "4Gi"
      restartPolicy: Never
  backoffLimit: 3
EOF

# Watch job progress
oc get jobs -w

# View job logs
oc logs job/data-processing
```

## Using Storage

### Access Your Persistent Volumes

```bash
# List your PVCs
oc get pvc

# Check PVC details
oc describe pvc dev-data

# Create a pod to access storage
cat <<EOF | oc apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: storage-test
  namespace: fusion-tenant-dev-team-alpha
spec:
  containers:
  - name: test
    image: busybox
    command: ["sleep", "3600"]
    volumeMounts:
    - name: data
      mountPath: /data
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: dev-data
EOF

# Access the pod and check storage
oc exec -it storage-test -- sh
# Inside pod:
df -h /data
ls -la /data
echo "test" > /data/test.txt
exit
```

### Shared Storage (RWX)

Multiple pods can access RWX volumes simultaneously:

```bash
# Deploy multiple replicas with shared storage
cat <<EOF | oc apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: shared-app
  namespace: fusion-tenant-dev-team-alpha
spec:
  replicas: 3
  selector:
    matchLabels:
      app: shared-app
  template:
    metadata:
      labels:
        app: shared-app
    spec:
      containers:
      - name: app
        image: nginx:latest
        volumeMounts:
        - name: shared-data
          mountPath: /usr/share/nginx/html
      volumes:
      - name: shared-data
        persistentVolumeClaim:
          claimName: dev-shared  # RWX volume
EOF
```

## Using GPUs

**Note:** Only available if your tenant has GPU allocation.

### Check GPU Availability

```bash
# Check if GPUs are allocated
oc describe resourcequota | grep gpu

# Example output:
nvidia.com/gpu: 0/4
```

### Deploy GPU Workload

```bash
# Create a GPU-enabled pod
cat <<EOF | oc apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: gpu-test
  namespace: fusion-tenant-dev-team-alpha
spec:
  containers:
  - name: cuda
    image: nvidia/cuda:11.8.0-base-ubuntu22.04
    command: ["nvidia-smi"]
    resources:
      limits:
        nvidia.com/gpu: 1  # Request 1 GPU
EOF

# Check GPU usage
oc logs gpu-test
```

### ML Training Example

```bash
# PyTorch training with GPU
cat <<EOF | oc apply -f -
apiVersion: batch/v1
kind: Job
metadata:
  name: ml-training
  namespace: fusion-tenant-dev-team-alpha
spec:
  template:
    spec:
      containers:
      - name: trainer
        image: pytorch/pytorch:2.0.0-cuda11.7-cudnn8-runtime
        command: ["python", "train.py"]
        resources:
          limits:
            nvidia.com/gpu: 2  # Request 2 GPUs
            cpu: "8"
            memory: "32Gi"
        volumeMounts:
        - name: training-data
          mountPath: /data
        - name: models
          mountPath: /models
      volumes:
      - name: training-data
        persistentVolumeClaim:
          claimName: dev-data
      - name: models
        persistentVolumeClaim:
          claimName: dev-shared
      restartPolicy: Never
EOF
```

## Monitoring Resources

### Check Resource Usage

```bash
# CPU and memory usage
oc adm top pods

# Example output:
NAME                          CPU(cores)   MEMORY(bytes)
my-web-app-7d8f9c5b6d-abc12   10m          128Mi
my-web-app-7d8f9c5b6d-def34   12m          132Mi

# Storage usage
oc get pvc
oc exec <pod-name> -- df -h

# GPU usage (inside GPU pod)
oc exec <gpu-pod> -- nvidia-smi
```

### View Quota Status

```bash
# Current quota usage
oc describe resourcequota

# Check if you're near limits
oc get resourcequota -o yaml
```

### View Logs

```bash
# Pod logs
oc logs <pod-name>

# Follow logs
oc logs -f <pod-name>

# Previous container logs
oc logs <pod-name> --previous

# Logs from specific container
oc logs <pod-name> -c <container-name>
```

## Common Tasks

### Scale Your Application

```bash
# Scale deployment
oc scale deployment my-web-app --replicas=5

# Verify scaling
oc get pods -l app=my-web-app
```

### Update Application Image

```bash
# Update image
oc set image deployment/my-web-app web=nginx:1.25

# Check rollout status
oc rollout status deployment/my-web-app

# Rollback if needed
oc rollout undo deployment/my-web-app
```

### Create Secrets

```bash
# Create secret from literal
oc create secret generic my-secret \
  --from-literal=username=admin \
  --from-literal=password=secret123

# Create secret from file
oc create secret generic my-config \
  --from-file=config.json

# Use secret in pod
cat <<EOF | oc apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: secret-test
spec:
  containers:
  - name: app
    image: busybox
    command: ["sleep", "3600"]
    env:
    - name: USERNAME
      valueFrom:
        secretKeyRef:
          name: my-secret
          key: username
EOF
```

### Create ConfigMaps

```bash
# Create configmap
oc create configmap my-config \
  --from-literal=app.env=production \
  --from-literal=log.level=info

# Use in pod
cat <<EOF | oc apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: config-test
spec:
  containers:
  - name: app
    image: busybox
    command: ["sleep", "3600"]
    envFrom:
    - configMapRef:
        name: my-config
EOF
```

### Port Forwarding

```bash
# Forward local port to pod
oc port-forward pod/my-web-app-7d8f9c5b6d-abc12 8080:80

# Access at http://localhost:8080

# Forward to service
oc port-forward service/my-web-app 8080:80
```

### Execute Commands in Pods

```bash
# Run command in pod
oc exec my-web-app-7d8f9c5b6d-abc12 -- ls -la

# Interactive shell
oc exec -it my-web-app-7d8f9c5b6d-abc12 -- /bin/bash

# Run command in specific container
oc exec my-web-app-7d8f9c5b6d-abc12 -c web -- env
```

### Copy Files

```bash
# Copy file to pod
oc cp local-file.txt my-web-app-7d8f9c5b6d-abc12:/tmp/

# Copy file from pod
oc cp my-web-app-7d8f9c5b6d-abc12:/tmp/file.txt ./local-file.txt
```

## Troubleshooting

### Pod Won't Start

```bash
# Check pod status
oc get pods

# Describe pod for events
oc describe pod <pod-name>

# Common issues:
# 1. Image pull errors
# 2. Resource quota exceeded
# 3. PVC not bound
# 4. Invalid configuration
```

### Quota Exceeded

```bash
# Check quota
oc describe resourcequota

# If exceeded, either:
# 1. Delete unused resources
oc delete pod <old-pod>

# 2. Request quota increase from admin
# Contact your cluster administrator
```

### Storage Issues

```bash
# Check PVC status
oc get pvc

# If pending:
oc describe pvc <pvc-name>

# Check if storage class exists
oc get storageclass
```

### Network Issues

```bash
# Test connectivity
oc run test --image=busybox --rm -it -- wget -O- http://my-service

# Check service
oc get svc
oc describe svc my-service

# Check endpoints
oc get endpoints my-service
```

### Permission Denied

```bash
# Check your permissions
oc auth can-i create pods
oc auth can-i delete deployments

# If denied, contact your administrator
```

## Best Practices

### 1. Resource Requests and Limits

Always specify resources:

```yaml
resources:
  requests:
    cpu: "250m"
    memory: "256Mi"
  limits:
    cpu: "500m"
    memory: "512Mi"
```

### 2. Use Labels

Label your resources for easy management:

```yaml
metadata:
  labels:
    app: my-app
    environment: dev
    team: dev-team-alpha
```

### 3. Health Checks

Add liveness and readiness probes:

```yaml
livenessProbe:
  httpGet:
    path: /health
    port: 8080
  initialDelaySeconds: 30
  periodSeconds: 10

readinessProbe:
  httpGet:
    path: /ready
    port: 8080
  initialDelaySeconds: 5
  periodSeconds: 5
```

### 4. Use Secrets for Sensitive Data

Never hardcode passwords:

```yaml
env:
- name: DB_PASSWORD
  valueFrom:
    secretKeyRef:
      name: db-secret
      key: password
```

### 5. Monitor Your Usage

Regularly check resource consumption:

```bash
# Weekly check
oc adm top pods
oc describe resourcequota
```

## Getting Help

### Self-Service

```bash
# oc help
oc --help
oc create --help
oc get --help

# OpenShift documentation
https://docs.openshift.com
```

### Contact Support

- **Cluster Administrator:** admin@example.com
- **Tenant Issues:** Contact your team lead
- **Emergency:** Use your organization's support channel

## Quick Reference

| Task | Command |
|------|---------|
| Login | `oc login <server>` |
| Switch project | `oc project fusion-tenant-dev-team-alpha` |
| List pods | `oc get pods` |
| View logs | `oc logs <pod>` |
| Exec into pod | `oc exec -it <pod> -- bash` |
| Check quota | `oc describe resourcequota` |
| Scale app | `oc scale deployment <name> --replicas=N` |
| Port forward | `oc port-forward <pod> 8080:80` |
| Delete resource | `oc delete <type> <name>` |

---

**Welcome to IBM Fusion Hub!** Your isolated, resource-controlled environment on OpenShift.

For more information, see:
- [Multi-Tenant Guide](MULTI-TENANT-GUIDE.md)
- [Tenant Quick Start](TENANT-QUICKSTART.md)
- [Main README](README.md)