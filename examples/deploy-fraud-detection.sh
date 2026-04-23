#!/bin/bash
# Deploy Fraud Detection Training to OpenShift
# Pushes local Podman image to OpenShift registry and deploys workload

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Configuration
LOCAL_IMAGE="nvcr.io/nvidia/cugraph/financial-fraud-training:2.0.0"
NAMESPACE="fusion-tenant-fraud-team-prod"
APP_NAME="fraud-detection-training"

echo "=========================================="
echo "Fraud Detection Training Deployment"
echo "=========================================="
echo ""

# Step 1: Verify local image exists
log_info "Checking if local image exists..."
if ! podman image exists "$LOCAL_IMAGE"; then
    log_error "Image not found in local Podman registry: $LOCAL_IMAGE"
    log_info "Pull the image first: podman pull $LOCAL_IMAGE"
    exit 1
fi
log_success "Local image found"

# Step 2: Get OpenShift registry
log_info "Getting OpenShift internal registry..."
REGISTRY=$(oc get route default-route -n openshift-image-registry -o jsonpath='{.spec.host}' 2>/dev/null)

if [ -z "$REGISTRY" ]; then
    log_warning "External registry route not found, using internal service"
    REGISTRY="image-registry.openshift-image-registry.svc:5000"
fi

log_info "Registry: $REGISTRY"

# Step 3: Login to OpenShift registry
log_info "Logging into OpenShift registry..."
TOKEN=$(oc whoami -t)

if [ -n "$REGISTRY" ] && [[ "$REGISTRY" != *"svc:5000"* ]]; then
    # External registry - use podman login with token
    if ! echo "$TOKEN" | podman login -u "$(oc whoami)" --password-stdin "$REGISTRY" --tls-verify=false 2>/dev/null; then
        log_warning "Podman login failed, trying with 'kubeadmin' user..."
        if ! echo "$TOKEN" | podman login -u kubeadmin --password-stdin "$REGISTRY" --tls-verify=false 2>/dev/null; then
            log_warning "External registry login failed, will use port-forward method instead"
            # Force internal registry method
            REGISTRY="image-registry.openshift-image-registry.svc:5000"
        else
            log_success "Logged into external registry with kubeadmin"
        fi
    else
        log_success "Logged into external registry"
    fi
else
    log_info "Using internal registry (no external login needed)"
fi

# Step 4: Tag image for OpenShift
TARGET_IMAGE="$REGISTRY/$NAMESPACE/fraud-detection-training:latest"
log_info "Tagging image for OpenShift..."
log_info "  Source: $LOCAL_IMAGE"
log_info "  Target: $TARGET_IMAGE"

podman tag "$LOCAL_IMAGE" "$TARGET_IMAGE"
log_success "Image tagged"

# Step 5: Push image to OpenShift registry
log_info "Pushing image to OpenShift registry..."
log_warning "This may take several minutes depending on image size..."

if [[ "$REGISTRY" == *"svc:5000"* ]]; then
    # Internal registry - need to port-forward
    log_info "Setting up port-forward to internal registry..."
    
    # Kill any existing port-forward
    pkill -f "port-forward.*image-registry" 2>/dev/null || true
    
    # Start port-forward in background
    oc port-forward -n openshift-image-registry svc/image-registry 5000:5000 &
    PF_PID=$!
    sleep 3
    
    # Push to localhost:5000
    LOCAL_TARGET="localhost:5000/$NAMESPACE/fraud-detection-training:latest"
    podman tag "$LOCAL_IMAGE" "$LOCAL_TARGET"
    podman push "$LOCAL_TARGET" --tls-verify=false
    
    # Cleanup port-forward
    kill $PF_PID 2>/dev/null || true
else
    # External registry - direct push
    podman push "$TARGET_IMAGE" --tls-verify=false
fi

log_success "Image pushed to OpenShift registry"

# Step 6: Update deployment YAML with correct image
log_info "Updating deployment YAML..."
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY_FILE="$SCRIPT_DIR/fraud-detection-training.yaml"

# Create temporary file with updated image reference
if [[ "$REGISTRY" == *"svc:5000"* ]]; then
    IMAGE_REF="image-registry.openshift-image-registry.svc:5000/$NAMESPACE/fraud-detection-training:latest"
else
    IMAGE_REF="$TARGET_IMAGE"
fi

sed "s|image: nvcr.io/nvidia/cugraph/financial-fraud-training:2.0.0|image: $IMAGE_REF|g" \
    "$DEPLOY_FILE" > /tmp/fraud-detection-training-updated.yaml

log_success "Deployment YAML updated"

# Step 7: Deploy to OpenShift
log_info "Deploying to namespace: $NAMESPACE"
oc apply -f /tmp/fraud-detection-training-updated.yaml

log_success "Deployment created!"

# Step 8: Wait for deployment
log_info "Waiting for deployment to be ready..."
oc rollout status deployment/$APP_NAME -n $NAMESPACE --timeout=5m

# Step 9: Show status
echo ""
log_success "Fraud Detection Training deployed successfully!"
echo ""
log_info "Deployment Status:"
oc get deployment $APP_NAME -n $NAMESPACE

echo ""
log_info "Pods:"
oc get pods -n $NAMESPACE -l app=fraud-detection

echo ""
log_info "GPU Allocation:"
oc describe pod -n $NAMESPACE -l app=fraud-detection | grep -A 5 "Limits:"

echo ""
log_info "Volume Mounts:"
oc describe pod -n $NAMESPACE -l app=fraud-detection | grep -A 10 "Mounts:"

echo ""
log_info "Useful Commands:"
echo "  View logs:        oc logs -f -n $NAMESPACE -l app=fraud-detection"
echo "  Check GPU usage:  oc exec -n $NAMESPACE -l app=fraud-detection -- nvidia-smi"
echo "  Shell access:     oc exec -it -n $NAMESPACE -l app=fraud-detection -- /bin/bash"
echo "  Delete:           oc delete -f $DEPLOY_FILE"
echo ""

# Made with Bob
