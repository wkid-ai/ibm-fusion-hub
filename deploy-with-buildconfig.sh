#!/bin/bash
# Copyright 2026 IBM Corporation
# Author: simon.ai@ibm.com
#
# Alternative deployment using OpenShift BuildConfig (no local docker/podman needed)

set -e

echo "=========================================="
echo "IBM Fusion Hub - Deploy with BuildConfig"
echo "=========================================="
echo ""

# Check if oc is installed
if ! command -v oc &> /dev/null; then
    echo "Error: oc CLI not found. Please install OpenShift CLI."
    exit 1
fi

# Check if logged in
if ! oc whoami &> /dev/null; then
    echo "Error: Not logged into OpenShift. Please run 'oc login' first."
    exit 1
fi

echo "This method uses OpenShift BuildConfig to build the image directly in the cluster."
echo "No local docker/podman required!"
echo ""

# Create namespaces
echo "Step 1: Creating namespaces..."
oc apply -f deploy/namespace.yaml

# Create ImageStream
echo ""
echo "Step 2: Creating ImageStream..."
cat <<EOF | oc apply -f -
apiVersion: image.openshift.io/v1
kind: ImageStream
metadata:
  name: fusion-hub
  namespace: fusion-hub-system
  labels:
    app: fusion-hub
spec:
  lookupPolicy:
    local: true
EOF

# Create BuildConfig from local files
echo ""
echo "Step 3: Creating BuildConfig..."
cat <<EOF | oc apply -f -
apiVersion: build.openshift.io/v1
kind: BuildConfig
metadata:
  name: fusion-hub
  namespace: fusion-hub-system
  labels:
    app: fusion-hub
spec:
  output:
    to:
      kind: ImageStreamTag
      name: fusion-hub:latest
  source:
    type: Binary
    binary: {}
  strategy:
    type: Docker
    dockerStrategy:
      dockerfilePath: Dockerfile
  triggers: []
EOF

# Create binary build from current directory
echo ""
echo "Step 4: Starting binary build (this may take a few minutes)..."
oc start-build fusion-hub --from-dir=. --follow -n fusion-hub-system

# Wait for image to be available
echo ""
echo "Step 5: Waiting for image to be ready..."
echo "Checking if image was pushed to ImageStream..."

# Wait for ImageStreamTag to be available
for i in {1..30}; do
    if oc get imagestreamtag fusion-hub:latest -n fusion-hub-system &>/dev/null; then
        echo "✓ Image is available in ImageStream"
        break
    fi
    echo "Waiting for image... ($i/30)"
    sleep 5
done

# Verify image exists
if ! oc get imagestreamtag fusion-hub:latest -n fusion-hub-system &>/dev/null; then
    echo "Error: Image not found in ImageStream after build"
    echo "Check build logs with: oc logs -f bc/fusion-hub -n fusion-hub-system"
    exit 1
fi

# Get the image SHA
IMAGE_SHA=$(oc get imagestreamtag fusion-hub:latest -n fusion-hub-system -o jsonpath='{.image.dockerImageReference}')
echo "Image reference: $IMAGE_SHA"

# Update DaemonSet to use ImageStream
echo ""
echo "Step 6: Updating DaemonSet configuration..."
INTERNAL_IMAGE="image-registry.openshift-image-registry.svc:5000/fusion-hub-system/fusion-hub:latest"

# Update image reference and set imagePullPolicy to IfNotPresent
sed "s|quay.io/ibm/fusion-hub:latest|$INTERNAL_IMAGE|g" deploy/daemonset.yaml | \
sed "s|imagePullPolicy: Always|imagePullPolicy: IfNotPresent|g" > deploy/daemonset-updated.yaml

# If imagePullPolicy doesn't exist, add it
if ! grep -q "imagePullPolicy:" deploy/daemonset-updated.yaml; then
    sed -i '/image: image-registry/a\        imagePullPolicy: IfNotPresent' deploy/daemonset-updated.yaml
fi

echo "Updated DaemonSet to use: $INTERNAL_IMAGE"

# Apply configurations
echo ""
echo "Step 7: Applying configurations..."
oc apply -f deploy/scc.yaml
oc apply -f deploy/rbac.yaml
oc apply -f deploy/configmap.yaml

# Label nodes
echo ""
echo "Step 8: Labeling worker nodes..."
oc label nodes -l node-role.kubernetes.io/worker fusion-hub=enabled --overwrite

# Deploy DaemonSet
echo ""
echo "Step 9: Deploying Fusion Hub DaemonSet..."
oc apply -f deploy/daemonset-updated.yaml

# Create RuntimeClass
echo ""
echo "Step 10: Creating RuntimeClass..."
oc apply -f examples/runtime-fusion-hub.yaml

# Wait for pods
echo ""
echo "Step 11: Waiting for pods to be ready..."
sleep 10
oc wait --for=condition=ready pod -l app=fusion-hub -n fusion-hub-system --timeout=120s || true

# Show status
echo ""
echo "=========================================="
echo "Deployment Status"
echo "=========================================="
echo ""
echo "ImageStream:"
oc get imagestream -n fusion-hub-system
echo ""
echo "BuildConfig:"
oc get buildconfig -n fusion-hub-system
echo ""
echo "DaemonSet:"
oc get daemonset -n fusion-hub-system
echo ""
echo "Pods:"
oc get pods -n fusion-hub-system
echo ""
echo "RuntimeClass:"
oc get runtimeclass fusion-hub
echo ""

# Check if pods are running
POD_COUNT=$(oc get pods -n fusion-hub-system -l app=fusion-hub --field-selector=status.phase=Running --no-headers 2>/dev/null | wc -l)

if [ "$POD_COUNT" -gt 0 ]; then
    echo "✓ IBM Fusion Hub deployed successfully!"
    echo ""
    echo "Next steps:"
    echo "1. View logs: oc logs -n fusion-hub-system -l app=fusion-hub --tail=50"
    echo "2. Deploy test workload: oc apply -f examples/job-simple-workload.yaml"
    echo "3. Rebuild image: oc start-build fusion-hub --from-dir=. --follow -n fusion-hub-system"
else
    echo "⚠ Warning: No pods are running yet. Check logs with:"
    echo "   oc logs -n fusion-hub-system -l app=fusion-hub --tail=50"
    echo "   oc describe pod -n fusion-hub-system -l app=fusion-hub"
fi

echo ""
echo "=========================================="

# Made with Bob
