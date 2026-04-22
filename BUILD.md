# IBM Fusion Hub - Build Guide

**Author:** simon.ai@ibm.com  
**Copyright:** © 2026 IBM Corporation

## Building IBM Fusion Hub

Since the container image doesn't exist in a public registry yet, you need to build it locally or push it to your own registry.

## Option 1: Build and Push to Your Registry (Recommended)

### 1. Build the Container Image

```bash
cd ibm-fusion-hub

# Build the image
make build-image REGISTRY=<your-registry> IMAGE_NAME=fusion-hub VERSION=v1.0.0

# Or use docker directly
docker build -t <your-registry>/fusion-hub:v1.0.0 .
docker tag <your-registry>/fusion-hub:v1.0.0 <your-registry>/fusion-hub:latest
```

### 2. Push to Your Registry

```bash
# Login to your registry
docker login <your-registry>

# Push the image
make push-image REGISTRY=<your-registry> IMAGE_NAME=fusion-hub VERSION=v1.0.0

# Or use docker directly
docker push <your-registry>/fusion-hub:v1.0.0
docker push <your-registry>/fusion-hub:latest
```

### 3. Update DaemonSet to Use Your Image

```bash
# Edit the DaemonSet
oc edit daemonset fusion-hub -n fusion-hub-system

# Or use sed to update the image reference
sed -i 's|quay.io/ibm/fusion-hub:latest|<your-registry>/fusion-hub:latest|g' deploy/daemonset.yaml
```

### 4. Apply the Updated DaemonSet

```bash
oc apply -f deploy/daemonset.yaml
```

## Option 2: Build Locally and Load into OpenShift

### 1. Build the Binary Locally

```bash
cd ibm-fusion-hub

# Build static binary
make build-static

# The binary will be in bin/ibm-fusion-hub_static
```

### 2. Create a Simple Deployment Without Container

This approach runs the binary directly on the nodes (not recommended for production):

```bash
# Copy binary to each node
for node in $(oc get nodes -o name); do
  oc debug $node -- chroot /host cp /path/to/bin/ibm-fusion-hub_static /usr/local/bin/fusion-hub
done
```

## Option 3: Use OpenShift Internal Registry

### 1. Enable the Internal Registry (if not already enabled)

```bash
oc patch configs.imageregistry.operator.openshift.io/cluster --type merge --patch '{"spec":{"managementState":"Managed"}}'
```

### 2. Expose the Registry

```bash
oc patch configs.imageregistry.operator.openshift.io/cluster --type merge --patch '{"spec":{"defaultRoute":true}}'

# Get the registry route
REGISTRY=$(oc get route default-route -n openshift-image-registry -o jsonpath='{.spec.host}')
echo $REGISTRY
```

### 3. Login to the Internal Registry

```bash
# Get token
TOKEN=$(oc whoami -t)

# Login
docker login -u $(oc whoami) -p $TOKEN $REGISTRY
```

### 4. Build and Push to Internal Registry

```bash
cd ibm-fusion-hub

# Build with internal registry
docker build -t $REGISTRY/fusion-hub-system/fusion-hub:v1.0.0 .
docker tag $REGISTRY/fusion-hub-system/fusion-hub:v1.0.0 $REGISTRY/fusion-hub-system/fusion-hub:latest

# Push
docker push $REGISTRY/fusion-hub-system/fusion-hub:v1.0.0
docker push $REGISTRY/fusion-hub-system/fusion-hub:latest
```

### 5. Update DaemonSet for Internal Registry

```bash
# Update the image reference
sed -i "s|quay.io/ibm/fusion-hub:latest|image-registry.openshift-image-registry.svc:5000/fusion-hub-system/fusion-hub:latest|g" deploy/daemonset.yaml

# Apply
oc apply -f deploy/daemonset.yaml
```

## Option 4: Build Using OpenShift BuildConfig

### 1. Create BuildConfig

```bash
cat <<EOF | oc apply -f -
apiVersion: build.openshift.io/v1
kind: BuildConfig
metadata:
  name: fusion-hub
  namespace: fusion-hub-system
spec:
  output:
    to:
      kind: ImageStreamTag
      name: fusion-hub:latest
  source:
    type: Git
    git:
      uri: https://github.com/your-org/ibm-fusion-hub.git
      ref: main
    contextDir: /
  strategy:
    type: Docker
    dockerStrategy:
      dockerfilePath: Dockerfile
  triggers:
  - type: ConfigChange
  - type: ImageChange
EOF
```

### 2. Create ImageStream

```bash
cat <<EOF | oc apply -f -
apiVersion: image.openshift.io/v1
kind: ImageStream
metadata:
  name: fusion-hub
  namespace: fusion-hub-system
spec:
  lookupPolicy:
    local: true
EOF
```

### 3. Start Build

```bash
oc start-build fusion-hub -n fusion-hub-system --follow
```

### 4. Update DaemonSet to Use ImageStream

```bash
sed -i 's|quay.io/ibm/fusion-hub:latest|image-registry.openshift-image-registry.svc:5000/fusion-hub-system/fusion-hub:latest|g' deploy/daemonset.yaml

oc apply -f deploy/daemonset.yaml
```

## Verification

After building and deploying, verify the image is being used:

```bash
# Check DaemonSet
oc get daemonset fusion-hub -n fusion-hub-system

# Check pods
oc get pods -n fusion-hub-system

# Check image being used
oc describe pod -n fusion-hub-system <pod-name> | grep Image:

# View logs
oc logs -n fusion-hub-system -l app=fusion-hub --tail=50
```

## Troubleshooting Build Issues

### Go Module Issues

If you encounter Go module errors:

```bash
cd ibm-fusion-hub
go mod tidy
go mod vendor
```

### Docker Build Issues

If the build fails, try building with more verbose output:

```bash
docker build --progress=plain -t fusion-hub:test .
```

### Permission Issues

If you get permission errors when pushing:

```bash
# For Quay.io
docker login quay.io

# For OpenShift internal registry
oc policy add-role-to-user system:image-builder $(oc whoami) -n fusion-hub-system
```

## Quick Start Script

Here's a complete script to build and deploy using the internal registry:

```bash
#!/bin/bash
set -e

echo "Building IBM Fusion Hub..."

# Enable internal registry
oc patch configs.imageregistry.operator.openshift.io/cluster --type merge --patch '{"spec":{"managementState":"Managed","defaultRoute":true}}'

# Wait for registry
sleep 10

# Get registry route
REGISTRY=$(oc get route default-route -n openshift-image-registry -o jsonpath='{.spec.host}')
echo "Registry: $REGISTRY"

# Login
TOKEN=$(oc whoami -t)
docker login -u $(oc whoami) -p $TOKEN $REGISTRY

# Build
cd ibm-fusion-hub
docker build -t $REGISTRY/fusion-hub-system/fusion-hub:v1.0.0 .
docker tag $REGISTRY/fusion-hub-system/fusion-hub:v1.0.0 $REGISTRY/fusion-hub-system/fusion-hub:latest

# Push
docker push $REGISTRY/fusion-hub-system/fusion-hub:v1.0.0
docker push $REGISTRY/fusion-hub-system/fusion-hub:latest

# Update DaemonSet
sed -i "s|quay.io/ibm/fusion-hub:latest|image-registry.openshift-image-registry.svc:5000/fusion-hub-system/fusion-hub:latest|g" deploy/daemonset.yaml

# Deploy
oc apply -f deploy/daemonset.yaml

echo "Build and deployment complete!"
echo "Check status with: oc get pods -n fusion-hub-system"
```

Save this as `build-and-deploy.sh`, make it executable, and run it:

```bash
chmod +x build-and-deploy.sh
./build-and-deploy.sh
```

## Next Steps

After successfully building and deploying:

1. Follow the [INSTALL.md](INSTALL.md) guide for configuration
2. Deploy test workloads from [examples/](examples/)
3. Monitor the deployment with `oc logs` and `oc describe`

## Support

For build issues, contact: simon.ai@ibm.com