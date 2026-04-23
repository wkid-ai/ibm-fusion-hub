#!/bin/bash
# IBM Fusion Hub Tenant Operator
# Manages tenant lifecycle and resource allocation
# Author: simon.ai@ibm.com

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to create tenant namespace and resources
create_tenant() {
    local tenant_file=$1
    
    if [ ! -f "$tenant_file" ]; then
        log_error "Tenant file not found: $tenant_file"
        return 1
    fi
    
    log_info "Creating tenant from: $tenant_file"
    
    # Extract tenant ID
    local tenant_id=$(yq eval '.spec.tenantId' "$tenant_file")
    local namespace="fusion-tenant-${tenant_id}"
    
    log_info "Tenant ID: $tenant_id"
    log_info "Namespace: $namespace"
    
    # Create the FusionTenant resource
    oc apply -f "$tenant_file"
    
    # Create namespace
    cat <<EOF | oc apply -f -
apiVersion: v1
kind: Namespace
metadata:
  name: ${namespace}
  labels:
    fusion-hub.ibm.com/tenant: "${tenant_id}"
    fusion-hub.ibm.com/managed: "true"
EOF
    
    # Extract resource specifications
    local cpu_limit=$(yq eval '.spec.resources.compute.cpuLimit' "$tenant_file")
    local cpu_request=$(yq eval '.spec.resources.compute.cpuRequest' "$tenant_file")
    local memory_limit=$(yq eval '.spec.resources.compute.memoryLimit' "$tenant_file")
    local memory_request=$(yq eval '.spec.resources.compute.memoryRequest' "$tenant_file")
    local max_pods=$(yq eval '.spec.quotas.maxPods' "$tenant_file")
    local ephemeral_storage=$(yq eval '.spec.resources.storage.ephemeralStorage' "$tenant_file")
    
    # Set default ephemeral storage if not specified or null
    if [ "$ephemeral_storage" = "null" ] || [ -z "$ephemeral_storage" ]; then
        ephemeral_storage="50Gi"
    fi
    
    # Create ResourceQuota
    log_info "Creating ResourceQuota..."
    cat <<EOF | oc apply -f -
apiVersion: v1
kind: ResourceQuota
metadata:
  name: ${tenant_id}-quota
  namespace: ${namespace}
spec:
  hard:
    requests.cpu: "${cpu_request}"
    requests.memory: "${memory_request}"
    limits.cpu: "${cpu_limit}"
    limits.memory: "${memory_limit}"
    pods: "${max_pods}"
    persistentvolumeclaims: "10"
    requests.storage: "20Ti"
    services: "$(yq eval '.spec.quotas.maxServices' "$tenant_file")"
    secrets: "$(yq eval '.spec.quotas.maxSecrets' "$tenant_file")"
    configmaps: "$(yq eval '.spec.quotas.maxConfigMaps' "$tenant_file")"
EOF
    
    # Create LimitRange
    log_info "Creating LimitRange..."
    cat <<EOF | oc apply -f -
apiVersion: v1
kind: LimitRange
metadata:
  name: ${tenant_id}-limits
  namespace: ${namespace}
spec:
  limits:
  - max:
      cpu: "${cpu_limit}"
      memory: "${memory_limit}"
      ephemeral-storage: "${ephemeral_storage}"
    min:
      cpu: "100m"
      memory: "128Mi"
      ephemeral-storage: "1Gi"
    default:
      cpu: "500m"
      memory: "512Mi"
      ephemeral-storage: "10Gi"
    defaultRequest:
      cpu: "250m"
      memory: "256Mi"
      ephemeral-storage: "5Gi"
    type: Container
  - max:
      cpu: "${cpu_limit}"
      memory: "${memory_limit}"
    type: Pod
EOF
    
    # Create NetworkPolicy for isolation
    local isolation=$(yq eval '.spec.networking.isolation' "$tenant_file")
    if [ "$isolation" = "true" ]; then
        log_info "Creating NetworkPolicy for isolation..."
        cat <<EOF | oc apply -f -
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: ${tenant_id}-isolation
  namespace: ${namespace}
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  - Egress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          fusion-hub.ibm.com/tenant: "${tenant_id}"
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          fusion-hub.ibm.com/tenant: "${tenant_id}"
  - to:
    - namespaceSelector:
        matchLabels:
          name: fusion-hub-system
  - to:
    - namespaceSelector: {}
    ports:
    - protocol: TCP
      port: 53
    - protocol: UDP
      port: 53
EOF
    fi
    
    # Create PVCs
    log_info "Creating Persistent Volume Claims..."
    local pvc_count=$(yq eval '.spec.resources.storage.persistentVolumes | length' "$tenant_file")
    for ((i=0; i<$pvc_count; i++)); do
        local pvc_name=$(yq eval ".spec.resources.storage.persistentVolumes[$i].name" "$tenant_file")
        local pvc_size=$(yq eval ".spec.resources.storage.persistentVolumes[$i].size" "$tenant_file")
        local storage_class=$(yq eval ".spec.resources.storage.persistentVolumes[$i].storageClass" "$tenant_file")
        local access_mode=$(yq eval ".spec.resources.storage.persistentVolumes[$i].accessModes[0]" "$tenant_file")
        
        log_info "  Creating PVC: $pvc_name ($pvc_size)"
        cat <<EOF | oc apply -f -
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: ${pvc_name}
  namespace: ${namespace}
  labels:
    fusion-hub.ibm.com/tenant: "${tenant_id}"
spec:
  accessModes:
  - ${access_mode}
  resources:
    requests:
      storage: ${pvc_size}
  storageClassName: ${storage_class}
EOF
    done
    
    # Handle GPU resources
    local gpu_enabled=$(yq eval '.spec.resources.gpu.enabled' "$tenant_file")
    if [ "$gpu_enabled" = "true" ]; then
        local gpu_count=$(yq eval '.spec.resources.gpu.count' "$tenant_file")
        local gpu_type=$(yq eval '.spec.resources.gpu.type' "$tenant_file")
        
        log_info "GPU resources enabled: $gpu_count x $gpu_type"
        
        # Update ResourceQuota to include GPU
        # Escape the forward slash in the resource name for JSON patch path
        local gpu_type_escaped="${gpu_type//\//~1}"
        oc patch resourcequota ${tenant_id}-quota -n ${namespace} --type=json -p="[
          {\"op\": \"add\", \"path\": \"/spec/hard/${gpu_type_escaped}\", \"value\": \"${gpu_count}\"}
        ]"
    fi
    
    # Create ServiceAccount for tenant
    log_info "Creating ServiceAccount..."
    cat <<EOF | oc apply -f -
apiVersion: v1
kind: ServiceAccount
metadata:
  name: ${tenant_id}-sa
  namespace: ${namespace}
EOF
    
    # Create Role and RoleBinding
    log_info "Creating RBAC resources..."
    cat <<EOF | oc apply -f -
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: ${tenant_id}-role
  namespace: ${namespace}
rules:
- apiGroups: ["", "apps", "batch"]
  resources: ["*"]
  verbs: ["*"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: ${tenant_id}-rolebinding
  namespace: ${namespace}
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: ${tenant_id}-role
subjects:
- kind: ServiceAccount
  name: ${tenant_id}-sa
  namespace: ${namespace}
EOF
    
    log_success "Tenant ${tenant_id} created successfully!"
    log_info "Namespace: ${namespace}"
    log_info "Resources allocated:"
    log_info "  CPU: ${cpu_request} (request) / ${cpu_limit} (limit)"
    log_info "  Memory: ${memory_request} (request) / ${memory_limit} (limit)"
    if [ "$gpu_enabled" = "true" ]; then
        log_info "  GPU: ${gpu_count} x ${gpu_type}"
    fi
    log_info "  Storage: ${pvc_count} PVCs created"
}

# Function to delete tenant
delete_tenant() {
    local tenant_name=$1
    
    log_warning "Deleting tenant: $tenant_name"
    
    # Get tenant ID
    local tenant_id=$(oc get fusiontenant $tenant_name -o jsonpath='{.spec.tenantId}')
    local namespace="fusion-tenant-${tenant_id}"
    
    # Delete namespace (this will cascade delete all resources)
    log_info "Deleting namespace: $namespace"
    oc delete namespace $namespace --wait=true
    
    # Delete FusionTenant resource
    log_info "Deleting FusionTenant resource"
    oc delete fusiontenant $tenant_name
    
    log_success "Tenant ${tenant_name} deleted successfully!"
}

# Function to list tenants
list_tenants() {
    log_info "Listing all tenants..."
    oc get fusiontenants -o custom-columns=\
NAME:.metadata.name,\
TENANT-ID:.spec.tenantId,\
CPU-LIMIT:.spec.resources.compute.cpuLimit,\
MEMORY-LIMIT:.spec.resources.compute.memoryLimit,\
GPU-COUNT:.spec.resources.gpu.count,\
PHASE:.status.phase,\
AGE:.metadata.creationTimestamp
}

# Function to show tenant details
show_tenant() {
    local tenant_name=$1
    
    log_info "Tenant details for: $tenant_name"
    oc get fusiontenant $tenant_name -o yaml
    
    local tenant_id=$(oc get fusiontenant $tenant_name -o jsonpath='{.spec.tenantId}')
    local namespace="fusion-tenant-${tenant_id}"
    
    echo ""
    log_info "Resource usage in namespace: $namespace"
    oc describe resourcequota -n $namespace
    
    echo ""
    log_info "Persistent Volume Claims:"
    oc get pvc -n $namespace
    
    echo ""
    log_info "Pods:"
    oc get pods -n $namespace
}

# Function to update tenant resources
update_tenant() {
    local tenant_file=$1
    
    log_info "Updating tenant from: $tenant_file"
    oc apply -f "$tenant_file"
    
    # Re-create resources with new specifications
    create_tenant "$tenant_file"
}

# Main script
case "${1:-}" in
    create)
        if [ -z "${2:-}" ]; then
            log_error "Usage: $0 create <tenant-yaml-file>"
            exit 1
        fi
        create_tenant "$2"
        ;;
    delete)
        if [ -z "${2:-}" ]; then
            log_error "Usage: $0 delete <tenant-name>"
            exit 1
        fi
        delete_tenant "$2"
        ;;
    list)
        list_tenants
        ;;
    show)
        if [ -z "${2:-}" ]; then
            log_error "Usage: $0 show <tenant-name>"
            exit 1
        fi
        show_tenant "$2"
        ;;
    update)
        if [ -z "${2:-}" ]; then
            log_error "Usage: $0 update <tenant-yaml-file>"
            exit 1
        fi
        update_tenant "$2"
        ;;
    *)
        echo "IBM Fusion Hub Tenant Operator"
        echo ""
        echo "Usage: $0 {create|delete|list|show|update} [arguments]"
        echo ""
        echo "Commands:"
        echo "  create <tenant-yaml>  - Create a new tenant"
        echo "  delete <tenant-name>  - Delete an existing tenant"
        echo "  list                  - List all tenants"
        echo "  show <tenant-name>    - Show tenant details"
        echo "  update <tenant-yaml>  - Update tenant resources"
        echo ""
        echo "Examples:"
        echo "  $0 create examples/tenant-small.yaml"
        echo "  $0 list"
        echo "  $0 show tenant-small-dev"
        echo "  $0 delete tenant-small-dev"
        exit 1
        ;;
esac

# Made with Bob
