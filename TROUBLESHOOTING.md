# IBM Fusion Hub - Troubleshooting Guide

**Author:** simon.ai@ibm.com  
**Copyright:** © 2026 IBM Corporation

## Common Deployment Issues

### Issue 1: Image Pull Errors

#### Error: "manifest unknown" or "unauthorized: access to the requested resource is not authorized"

**Cause:** The container image hasn't been built yet or isn't available in the registry.

**Solution:**

1. **Use the BuildConfig deployment method** (recommended):
   ```bash
   ./deploy-with-buildconfig.sh
   ```

2. **Or verify the build completed**:
   ```bash
   # Check if ImageStream exists
   oc get imagestream fusion-hub -n fusion-hub-system
   
   # Check if image tag exists
   oc get imagestreamtag fusion-hub:latest -n fusion-hub-system
   
   # View build logs
   oc logs -f bc/fusion-hub -n fusion-hub-system
   ```

3. **If build failed, rebuild**:
   ```bash
   oc start-build fusion-hub --from-dir=. --follow -n fusion-hub-system
   ```

4. **Wait for image to be available before deploying DaemonSet**:
   ```bash
   # Wait for image
   oc wait --for=condition=ready imagestreamtag/fusion-hub:latest -n fusion-hub-system --timeout=300s
   
   # Then deploy
   oc apply -f deploy/daemonset-updated.yaml
   ```

### Issue 2: Registry Authentication Failed

#### Error: "invalid username/password" when logging into registry

**Cause:** Authentication issues with OpenShift internal registry.

**Solutions:**

1. **Use BuildConfig method** (no authentication needed):
   ```bash
   ./deploy-with-buildconfig.sh
   ```

2. **Use oc registry login**:
   ```bash
   oc registry login --insecure=true
   ```

3. **For Podman users**:
   ```bash
   REGISTRY=$(oc get route default-route -n openshift-image-registry -o jsonpath='{.spec.host}')
   TOKEN=$(oc whoami -t)
   echo $TOKEN | podman login -u $(oc whoami) --password-stdin --tls-verify=false $REGISTRY
   ```

4. **For Docker users with self-signed certs**:
   ```bash
   # Add insecure registry to Docker daemon
   # Edit /etc/docker/daemon.json
   {
     "insecure-registries": ["default-route-openshift-image-registry.apps.your-cluster.com"]
   }
   
   # Restart Docker
   sudo systemctl restart docker
   ```

### Issue 3: DaemonSet Pods Not Starting

#### Error: Pods stuck in "Pending" or "ImagePullBackOff"

**Diagnosis:**
```bash
# Check pod status
oc get pods -n fusion-hub-system

# Describe pod for details
oc describe pod -n fusion-hub-system <pod-name>

# Check events
oc get events -n fusion-hub-system --sort-by='.lastTimestamp'
```

**Solutions:**

1. **If image pull error**:
   ```bash
   # Verify image exists
   oc get imagestream fusion-hub -n fusion-hub-system -o yaml
   
   # Check image reference in DaemonSet
   oc get daemonset fusion-hub -n fusion-hub-system -o yaml | grep image:
   
   # Update to correct image
   oc set image daemonset/fusion-hub fusion-hub=image-registry.openshift-image-registry.svc:5000/fusion-hub-system/fusion-hub:latest -n fusion-hub-system
   ```

2. **If SCC issues**:
   ```bash
   # Verify SCC exists
   oc get scc fusion-hub-scc
   
   # Check if service account can use SCC
   oc adm policy who-can use scc fusion-hub-scc
   
   # Re-apply SCC
   oc apply -f deploy/scc.yaml
   
   # Add service account to SCC if needed
   oc adm policy add-scc-to-user fusion-hub-scc -z fusion-hub -n fusion-hub-system
   ```

3. **If node selector issues**:
   ```bash
   # Check if nodes are labeled
   oc get nodes -l fusion-hub=enabled
   
   # Label nodes
   oc label nodes -l node-role.kubernetes.io/worker fusion-hub=enabled
   ```

### Issue 4: Build Failures

#### Error: Build fails with Go module errors

**Solution:**
```bash
# Update go.mod locally
cd ibm-fusion-hub
go mod tidy
go mod vendor

# Rebuild
oc start-build fusion-hub --from-dir=. --follow -n fusion-hub-system
```

#### Error: Build fails with "no space left on device"

**Solution:**
```bash
# Check builder pod storage
oc get pods -n fusion-hub-system | grep build

# Delete old builds
oc delete build --all -n fusion-hub-system

# Increase build resources
oc patch bc/fusion-hub -n fusion-hub-system --type=json -p='[{"op": "replace", "path": "/spec/resources/limits/memory", "value": "2Gi"}]'
```

### Issue 5: Runtime Socket Not Created

#### Error: "test -S /var/run/fusion-hub/fusion-hub.sock" fails

**Diagnosis:**
```bash
# Check pod logs
oc logs -n fusion-hub-system <pod-name>

# Debug on node
oc debug node/<node-name>
chroot /host
ls -la /var/run/fusion-hub/
ls -la /var/lib/fusion-hub/
```

**Solutions:**

1. **Check hostPath permissions**:
   ```bash
   oc debug node/<node-name>
   chroot /host
   mkdir -p /var/run/fusion-hub /var/lib/fusion-hub
   chmod 755 /var/run/fusion-hub /var/lib/fusion-hub
   ```

2. **Verify privileged container**:
   ```bash
   oc get pod <pod-name> -n fusion-hub-system -o yaml | grep privileged
   # Should show: privileged: true
   ```

3. **Check SELinux context**:
   ```bash
   oc debug node/<node-name>
   chroot /host
   ls -laZ /var/run/fusion-hub/
   # If SELinux is blocking, check audit logs
   ausearch -m avc -ts recent
   ```

### Issue 6: Network Issues

#### Error: Pods can't communicate or CNI errors

**Solutions:**

1. **Check CNI configuration**:
   ```bash
   oc debug node/<node-name>
   chroot /host
   ls -la /etc/cni/net.d/
   ls -la /opt/cni/bin/
   ```

2. **Verify network plugin**:
   ```bash
   oc get network.config.openshift.io cluster -o yaml
   ```

3. **Check pod network**:
   ```bash
   oc exec -n fusion-hub-system <pod-name> -- ip addr
   oc exec -n fusion-hub-system <pod-name> -- ip route
   ```

### Issue 7: Permission Denied Errors

#### Error: "permission denied" in logs

**Solutions:**

1. **Verify service account**:
   ```bash
   oc get sa fusion-hub -n fusion-hub-system
   oc describe sa fusion-hub -n fusion-hub-system
   ```

2. **Check RBAC**:
   ```bash
   oc get clusterrole fusion-hub-role
   oc get clusterrolebinding fusion-hub-rolebinding
   
   # Re-apply if needed
   oc apply -f deploy/rbac.yaml
   ```

3. **Verify SCC assignment**:
   ```bash
   oc describe scc fusion-hub-scc
   oc get pod <pod-name> -n fusion-hub-system -o yaml | grep scc
   ```

## Debugging Commands

### View All Resources
```bash
oc get all -n fusion-hub-system
oc get imagestream,buildconfig,scc,runtimeclass
```

### Check Logs
```bash
# DaemonSet logs
oc logs -n fusion-hub-system -l app=fusion-hub --tail=100

# Follow logs
oc logs -n fusion-hub-system -l app=fusion-hub -f

# Previous container logs (if crashed)
oc logs -n fusion-hub-system <pod-name> --previous
```

### Describe Resources
```bash
oc describe daemonset fusion-hub -n fusion-hub-system
oc describe pod <pod-name> -n fusion-hub-system
oc describe node <node-name>
```

### Check Events
```bash
oc get events -n fusion-hub-system --sort-by='.lastTimestamp'
oc get events --all-namespaces --sort-by='.lastTimestamp' | grep fusion-hub
```

### Debug Pod
```bash
# Run debug pod on same node
oc debug node/<node-name>

# Inside debug pod
chroot /host
systemctl status crio
journalctl -u crio -n 100
```

### Check Image
```bash
# List images in ImageStream
oc get imagestream fusion-hub -n fusion-hub-system -o yaml

# Get image details
oc describe imagestreamtag fusion-hub:latest -n fusion-hub-system

# Check if image can be pulled
oc run test --image=image-registry.openshift-image-registry.svc:5000/fusion-hub-system/fusion-hub:latest --rm -it -- /bin/sh
```

## Complete Cleanup and Redeploy

If all else fails, clean up and start fresh:

```bash
# Delete everything
oc delete daemonset fusion-hub -n fusion-hub-system
oc delete buildconfig fusion-hub -n fusion-hub-system
oc delete imagestream fusion-hub -n fusion-hub-system
oc delete runtimeclass fusion-hub
oc delete configmap fusion-hub-config -n fusion-hub-system
oc delete -f deploy/rbac.yaml
oc delete -f deploy/scc.yaml
oc delete namespace fusion-hub-system

# Wait a moment
sleep 10

# Redeploy
./deploy-with-buildconfig.sh
```

## Getting Help

### Collect Diagnostic Information

```bash
# Create diagnostic bundle
mkdir fusion-hub-diagnostics
oc get all -n fusion-hub-system -o yaml > fusion-hub-diagnostics/resources.yaml
oc logs -n fusion-hub-system -l app=fusion-hub --tail=500 > fusion-hub-diagnostics/logs.txt
oc get events -n fusion-hub-system --sort-by='.lastTimestamp' > fusion-hub-diagnostics/events.txt
oc describe daemonset fusion-hub -n fusion-hub-system > fusion-hub-diagnostics/daemonset.txt
oc get nodes -o yaml > fusion-hub-diagnostics/nodes.yaml

# Create tarball
tar -czf fusion-hub-diagnostics.tar.gz fusion-hub-diagnostics/
```

### Contact Support

Email: simon.ai@ibm.com

Include:
- OpenShift version: `oc version`
- Cluster info: `oc get clusterversion`
- Diagnostic bundle: `fusion-hub-diagnostics.tar.gz`
- Description of the issue and steps to reproduce

## Additional Resources

- [README.md](README.md) - Main documentation
- [QUICKSTART.md](QUICKSTART.md) - Quick start guide
- [INSTALL.md](INSTALL.md) - Installation guide
- [BUILD.md](BUILD.md) - Build options