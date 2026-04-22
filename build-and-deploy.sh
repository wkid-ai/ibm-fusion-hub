#!/bin/bash
# Copyright 2026 IBM Corporation
# Author: simon.ai@ibm.com
#
# Quick build and deploy script for IBM Fusion Hub

set -e

echo "=========================================="
echo "IBM Fusion Hub - Build and Deploy"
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

# Check if docker/podman is available
if command -v docker &> /dev/null; then
    CONTAINER_CLI="docker"
elif command -v podman &> /dev/null; then
    CONTAINER_CLI="podman"
else
    echo "Error: Neither docker nor podman found. Please install one."
    exit 1
fi

echo "Using container CLI: $CONTAINER_CLI"
echo ""

# Enable internal registry if not already enabled
echo "Step 1: Enabling OpenShift internal registry..."
oc patch configs.imageregistry.operator.openshift.io/cluster --type merge \
    --patch '{"spec":{"managementState":"Managed"}}' 2>/dev/null || true

oc patch configs.imageregistry.operator.openshift.io/cluster --type merge \
    --patch '{"spec":{"defaultRoute":true}}' 2>/dev/null || true

echo "Waiting for registry to be ready..."
sleep 15

# Get registry route
REGISTRY=$(oc get route default-route -n openshift-image-registry -o jsonpath='{.spec.host}' 2>/dev/null)

if [ -z "$REGISTRY" ]; then
    echo "Error: Could not get registry route. Please check if the internal registry is enabled."
    exit 1
fi

echo "Registry: $REGISTRY"
echo ""

# Create namespaces
echo "Step 2: Creating namespaces..."
oc apply -f deploy/namespace.yaml

# Login to registry
echo "Step 3: Logging into registry..."
TOKEN=$(oc whoami -t)
USERNAME=$(oc whoami)

# Try to login with different methods
if [ "$CONTAINER_CLI" = "podman" ]; then
    # Podman often works better with OpenShift internal registry
    echo "$TOKEN" | $CONTAINER_CLI login -u $USERNAME --password-stdin --tls-verify=false $REGISTRY
elif [ "$CONTAINER_CLI" = "docker" ]; then
    # Docker may need insecure registry configuration
    echo "$TOKEN" | $CONTAINER_CLI login -u $USERNAME --password-stdin $REGISTRY 2>/dev/null || \
    echo "$TOKEN" | $CONTAINER_CLI login -u $USERNAME --password-stdin $REGISTRY --tls-verify=false 2>/dev/null || \
    {
        echo "Warning: Standard login failed. Trying alternative method..."
        # Alternative: use oc registry login
        oc registry login --insecure=true 2>/dev/null || true
    }
fi

# Verify login
if ! $CONTAINER_CLI login --get-login $REGISTRY &>/dev/null; then
    echo "Warning: Registry login verification failed, but continuing..."
    echo "If push fails, you may need to configure insecure registry or use 'oc registry login'"
fi

# Build image
echo ""
echo "Step 4: Building container image..."
IMAGE_NAME="$REGISTRY/fusion-hub-system/fusion-hub"
$CONTAINER_CLI build -t $IMAGE_NAME:v1.0.0 .
$CONTAINER_CLI tag $IMAGE_NAME:v1.0.0 $IMAGE_NAME:latest

# Push image
echo ""
echo "Step 5: Pushing image to registry..."
if [ "$CONTAINER_CLI" = "podman" ]; then
    $CONTAINER_CLI push --tls-verify=false $IMAGE_NAME:v1.0.0
    $CONTAINER_CLI push --tls-verify=false $IMAGE_NAME:latest
else
    $CONTAINER_CLI push $IMAGE_NAME:v1.0.0 || $CONTAINER_CLI push --tls-verify=false $IMAGE_NAME:v1.0.0
    $CONTAINER_CLI push $IMAGE_NAME:latest || $CONTAINER_CLI push --tls-verify=false $IMAGE_NAME:latest
fi

# Update DaemonSet with correct image
echo ""
echo "Step 6: Updating DaemonSet configuration..."
INTERNAL_IMAGE="image-registry.openshift-image-registry.svc:5000/fusion-hub-system/fusion-hub:latest"
sed "s|quay.io/ibm/fusion-hub:latest|$INTERNAL_IMAGE|g" deploy/daemonset.yaml > deploy/daemonset-updated.yaml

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
    echo "3. Check INSTALL.md for configuration options"
else
    echo "⚠ Warning: No pods are running yet. Check logs with:"
    echo "   oc logs -n fusion-hub-system -l app=fusion-hub --tail=50"
    echo "   oc describe pod -n fusion-hub-system -l app=fusion-hub"
fi

echo ""
echo "=========================================="

# Made with Bob
