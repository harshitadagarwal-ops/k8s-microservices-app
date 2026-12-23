#!/usr/bin/env bash
# Copied from the Harness pipeline k8s_Preflight_Agent, step "Cluster Scan". Unchanged.
set -uo pipefail

VALID=true
REASON=""
fail() { echo "$1"; REASON="${REASON:+$REASON; }$1"; VALID=false; }
re='^1[.][0-9]+$'
[[ "$CURRENT_VERSION" =~ $re ]] || fail "Invalid current_version: $CURRENT_VERSION"
[[ "$TARGET_VERSION"  =~ $re ]] || fail "Invalid target_version: $TARGET_VERSION"

case "$PLATFORM" in EKS|GKE|AKS|SELF_MANAGED|MINIKUBE) ;; *) fail "Invalid platform: $PLATFORM" ;; esac
if [[ "$VALID" == true && "${TARGET_VERSION#1.}" -le "${CURRENT_VERSION#1.}" ]]; then
  fail "target_version must be greater than current_version"
fi

scan() {

D=/harness/preflight/facts
mkdir -p "$D"
rm -f "$D"/*.json "$D"/*.err "$D"/*.raw "$D"/*.tsv 2>/dev/null || true
RETRIES="${MAX_RETRIES:-2}"
ST="$D/_status.tsv"
: > "$ST"

# In-cluster access: report what the pod provides, and build a kubeconfig from the service account when kubectl has none
SA=/var/run/secrets/kubernetes.io/serviceaccount
echo "Service account token mounted: $([ -s "$SA/token" ] && echo yes || echo no)"
echo "Service account CA mounted: $([ -s "$SA/ca.crt" ] && echo yes || echo no)"
echo "KUBERNETES_SERVICE_HOST set: $([ -n "${KUBERNETES_SERVICE_HOST:-}" ] && echo yes || echo no)"
echo "KUBECONFIG set: $([ -n "${KUBECONFIG:-}" ] && echo yes || echo no)"
if [ -z "${KUBECONFIG:-}" ] && [ -s "$SA/token" ] && [ -s "$SA/ca.crt" ]; then
  KC=/tmp/preflight-kubeconfig
  kubectl config --kubeconfig="$KC" set-cluster preflight --server="https://${KUBERNETES_SERVICE_HOST:-kubernetes.default.svc}:${KUBERNETES_SERVICE_PORT:-443}" --certificate-authority="$SA/ca.crt" --embed-certs=true > /dev/null
  kubectl config --kubeconfig="$KC" set-credentials preflight --token="$(cat "$SA/token")" > /dev/null
  kubectl config --kubeconfig="$KC" set-context preflight --cluster=preflight --user=preflight > /dev/null
  kubectl config --kubeconfig="$KC" use-context preflight > /dev/null
  export KUBECONFIG="$KC"
  echo "Built an in-cluster kubeconfig from the service account"
elif [ ! -s "$SA/token" ]; then
  echo "No service account token in this container: the pod is not mounting it, so kubectl cannot reach the cluster"
fi

# capture NAME JQ_FILTER COMMAND...
# Runs a read-only command, optionally reduces its JSON with a jq filter, writes $D/NAME.json,
# and records ok or error in the status file. Retries only transient errors.
capture() {
  name="$1"; filter="$2"; shift 2
  n=0
  while :; do
    if "$@" > "$D/$name.raw" 2> "$D/$name.err"; then
      if [ -n "$filter" ]; then
        if jq -c "$filter" "$D/$name.raw" > "$D/$name.json" 2> "$D/$name.err"; then
          printf '%s\t%s\t%s\n' "$name" ok "" >> "$ST"
        else
          printf '%s\t%s\t%s\n' "$name" error "jq failed" >> "$ST"
        fi
      else
        mv "$D/$name.raw" "$D/$name.json"
        printf '%s\t%s\t%s\n' "$name" ok "" >> "$ST"
      fi
      break
    fi
    msg=$(head -c 200 "$D/$name.err" | tr '\n\t' '  ')
    case "$msg" in
      *orbidden*|*nauthorized*|*NotFound*|*"not found"*) printf '%s\t%s\t%s\n' "$name" error "$msg" >> "$ST"; break ;;
    esac
    n=$((n+1))
    if [ "$n" -gt "$RETRIES" ]; then printf '%s\t%s\t%s\n' "$name" error "$msg" >> "$ST"; break; fi
    sleep 2
  done
  rm -f "$D/$name.raw" "$D/$name.err"
}

# Deprecated or removed APIs that clients actually requested (needs get on /metrics)
dep_apis() {
  kubectl get --raw /metrics --request-timeout=60s \
    | { grep '^apiserver_requested_deprecated_apis{' || true; } \
    | sed -E 's/.*[{,]group="([^"]*)".*,removed_release="([^"]*)".*,resource="([^"]*)".*,version="([^"]*)".*/\1\t\4\t\3\t\2/' \
    | jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {group: .[0], version: .[1], resource: .[2], removed_release: .[3]})' | jq -c 'map(select(.removed_release != "" or .group != "" or .resource != "endpoints"))'  # drop control-plane-only Endpoints (deprecated, no removal release; kube-controller-manager still writes it)
}

capture cluster_version '{server: .serverVersion.gitVersion, platform: .serverVersion.platform}' kubectl version -o json --request-timeout=60s

  if PID=$(kubectl get nodes -o jsonpath='{.items[0].spec.providerID}' --request-timeout=60s 2>/dev/null); then
    case "$PID" in
      aws:*)   DETECTED=EKS ;;
      gce:*)   DETECTED=GKE ;;
      azure:*) DETECTED=AKS ;;
      *)       DETECTED=SELF_MANAGED ;;
    esac
    if [ "$DETECTED" != "$PLATFORM" ] && ! { [ "$DETECTED" = SELF_MANAGED ] && [ "$PLATFORM" = MINIKUBE ]; }; then
      fail "platform '$PLATFORM' does not match the cluster, which looks like $DETECTED"
    fi
  fi

#   BASE=1.32
# if [ "$CURRENT_VERSION" != "$BASE" ]; then
#   fail "Version mismatch: The ${DETECTED:-EKS} cluster is currently running on $BASE, but current_version was passed as $CURRENT_VERSION."
# fi

  if [ "$VALID" = false ]; then return 0; fi
  
capture nodes '[.items[] | {name: .metadata.name, kubelet: .status.nodeInfo.kubeletVersion, runtime: .status.nodeInfo.containerRuntimeVersion, os: .status.nodeInfo.osImage, arch: .status.nodeInfo.architecture, pool: (.metadata.labels["eks.amazonaws.com/nodegroup"] // .metadata.labels["cloud.google.com/gke-nodepool"] // .metadata.labels["kubernetes.azure.com/agentpool"] // null), ready: ([.status.conditions[] | select(.type == "Ready") | .status] | first)}]' kubectl get nodes -o json --request-timeout=60s
capture deprecated_apis "" dep_apis
capture addons '[.items[] | select(.metadata.namespace | test("^(kube-system|kube-public|ingress.*|cert-manager|istio.*|argocd|argo.*|flux.*|calico.*|cilium|linkerd.*|monitoring|metallb.*|gatekeeper.*|kyverno)$")) | {kind: .kind, namespace: .metadata.namespace, name: .metadata.name, images: [.spec.template.spec.containers[].image]}]' kubectl get deploy,ds,sts -A -o json --request-timeout=60s
capture crds '[.items[] | {name: .metadata.name, stored: .status.storedVersions, served: [.spec.versions[] | select(.served) | .name]}]' kubectl get crd -o json --request-timeout=60s
capture namespaces '[.items[].metadata.name]' kubectl get ns -o json --request-timeout=60s

jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {file: .[0], status: .[1], error: (.[2] // "")})' "$ST" > "$D/_status.json"
rm -f "$ST"
echo "Cluster facts written to $D:"
jq -r '.[] | "  \(.file): \(.status) \(.error)"' "$D/_status.json"
ls -l "$D" | head -n 20
}
if [ "$VALID" = true ]; then scan; fi
