# Copyright 2026 IBM Corporation
# Author: simon.ai@ibm.com
#
# Multi-stage Dockerfile for IBM Fusion Hub

# Build stage - Use latest Go from official image for best compatibility
FROM golang:1.23-alpine AS builder

# Install build dependencies
RUN apk add --no-cache git ca-certificates

WORKDIR /workspace

# Copy go mod file and source
COPY go.mod ./
COPY . .

# Download dependencies and build
# Set GOTOOLCHAIN=auto to allow Go toolchain upgrades if needed
RUN export GOTOOLCHAIN=auto && \
    go mod download && \
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build \
    -a -ldflags '-extldflags "-static" -w -s' -mod=mod \
    -o fusion-hub main.go

# Runtime stage
FROM registry.access.redhat.com/ubi9/ubi-minimal:latest

LABEL name="IBM Fusion Hub" \
      vendor="IBM" \
      version="1.0.0" \
      release="1" \
      summary="IBM Fusion Hub - Single Tenant OpenShift Runtime" \
      description="A modular container runtime interface for OpenShift that manages pod lifecycle in single-tenant environments" \
      maintainer="simon.ai@ibm.com" \
      io.k8s.description="IBM Fusion Hub CRI for OpenShift" \
      io.k8s.display-name="IBM Fusion Hub" \
      io.openshift.tags="openshift,runtime,cri,fusion-hub"

# Install required packages
RUN microdnf install -y \
    shadow-utils \
    && microdnf clean all

# Create fusion-hub user and directories
RUN useradd -r -u 1001 -g 0 -s /sbin/nologin \
    -c "IBM Fusion Hub user" fusion-hub && \
    mkdir -p /var/lib/fusion-hub /var/run/fusion-hub /opt/cni/bin /etc/cni/net.d && \
    chown -R 1001:0 /var/lib/fusion-hub /var/run/fusion-hub && \
    chmod -R g=u /var/lib/fusion-hub /var/run/fusion-hub

# Copy binary from builder
COPY --from=builder /workspace/fusion-hub /usr/local/bin/fusion-hub

# Copy license
COPY LICENSE /licenses/LICENSE

# Set permissions
RUN chmod +x /usr/local/bin/fusion-hub

# Use non-root user
USER 1001

# Expose streaming port
EXPOSE 10010

# Health check
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD [ -S /var/run/fusion-hub/fusion-hub.sock ] || exit 1

# Set entrypoint
ENTRYPOINT ["/usr/local/bin/fusion-hub"]

# Default arguments
CMD ["--socket-path=/var/run/fusion-hub/fusion-hub.sock", \
     "--root-dir=/var/lib/fusion-hub", \
     "--resources-cache-path=/var/lib/fusion-hub/cache", \
     "--adapter-name=openshift"]