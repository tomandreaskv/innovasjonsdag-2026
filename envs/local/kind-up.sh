#!/usr/bin/env bash
# Bygger hele kind-sandboxen fra scratch: cluster, Zabbix-server, Mailpit og Kubernetes-monitorering.
# Bruk fra hvilken som helst mappe: envs/local/kind-up.sh
# Terraform kjøres etterpå, se envs/local/README.md.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$root"

# Container-runtime for kind: auto-detekteres (docker hvis den fungerer, ellers podman).
# Kan overstyres med KIND_EXPERIMENTAL_PROVIDER=docker|podman.
if [ -z "${KIND_EXPERIMENTAL_PROVIDER:-}" ]; then
  if command -v docker >/dev/null && docker info >/dev/null 2>&1; then
    KIND_EXPERIMENTAL_PROVIDER=docker
  elif command -v podman >/dev/null && podman info >/dev/null 2>&1; then
    KIND_EXPERIMENTAL_PROVIDER=podman
  else
    echo "Fant ingen fungerende container-runtime (docker eller podman)."
    exit 1
  fi
fi
export KIND_EXPERIMENTAL_PROVIDER
echo "Bruker container-runtime: $KIND_EXPERIMENTAL_PROVIDER"

for cmd in kind kubectl helm "$KIND_EXPERIMENTAL_PROVIDER"; do
  command -v "$cmd" >/dev/null || { echo "Mangler $cmd"; exit 1; }
done

if kind get clusters 2>/dev/null | grep -qx zabbix-test; then
  echo "Clusteret zabbix-test finnes allerede. Slett det først: kind delete cluster --name zabbix-test"
  exit 1
fi

kind create cluster --config envs/local/kind-config.yaml
kubectl create namespace monitoring

helm repo add zabbix-community https://zabbix-community.github.io/helm-zabbix
helm repo add zabbix-chart-8.0 https://cdn.zabbix.com/zabbix/integrations/kubernetes-helm/8.0
helm repo update

helm upgrade --install zabbix zabbix-community/zabbix --version 8.0.1 \
  -n monitoring -f envs/local/zabbix-server-values.yaml
kubectl apply -f envs/local/mailpit-k8s.yaml

echo "Venter på Zabbix-server, web og Mailpit..."
kubectl rollout status deployment/zabbix-zabbix-server -n monitoring --timeout=10m
kubectl rollout status deployment/zabbix-zabbix-web -n monitoring --timeout=10m
kubectl rollout status deployment/mailpit -n monitoring --timeout=5m

helm upgrade --install zabbix-k8s zabbix-chart-8.0/zabbix-helm-chart --dependency-update \
  -f envs/local/zabbix-k8s-values.yaml -n monitoring
kubectl rollout status deployment/zabbix-k8s-kube-state-metrics -n monitoring --timeout=5m

# Forken må bygges før terraform kan kjøre. Sti kan overstyres med ZABBIX_FORK_DIR.
fork="${ZABBIX_FORK_DIR:-$root/../terraform-provider-zabbix}"
if [ -d "$fork" ]; then
  (cd "$fork" && go build -o "${TF_DEV_DIR:-$HOME/tf-dev}/terraform-provider-zabbix" .)
else
  echo "ADVARSEL: fant ikke forken i $fork. Klon den og sett ZABBIX_FORK_DIR."
fi

echo
echo "Ferdig. Zabbix: http://localhost:8888 (Admin/zabbix), Mailpit: http://localhost:8025"
echo "Neste: source envs/local/kind-env.sh, deretter fra providers/tpretz: terraform init && terraform workspace new <navn> && terraform apply"
