# Setter miljøvariablene Terraform trenger mot Zabbix i kind. Bruk: source envs/local/kind-env.sh
# Kjør det i hvert nye terminalvindu. Hemmeligheter ligger ikke i skriptet:
#   - varslingspassordet genereres første gang og lagres i envs/local/.env.kind (ligger i .gitignore)
#   - API-tokenet hentes fra clusteret hver gang
_kind_env_dir="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
_kind_env_root="$(cd "$_kind_env_dir/../.." && pwd)"

if [ ! -f "$_kind_env_dir/.env.kind" ]; then
  # Suffikset sikrer store og små bokstaver, tall og spesialtegn
  printf "TF_VAR_varsling_password='%sAa1!'\n" "$(openssl rand -hex 12)" > "$_kind_env_dir/.env.kind"
  echo "Opprettet $_kind_env_dir/.env.kind med et generert passord (kun sandbox)"
fi
set -a
. "$_kind_env_dir/.env.kind"
set +a

# dev_overrides genereres per maskin, slik at ingen hjemmekatalog ligger i git. Overstyr med TF_DEV_DIR.
_kind_tf_dev="${TF_DEV_DIR:-$HOME/tf-dev}"
cat > "$_kind_env_dir/.dev.tfrc" <<EOF
provider_installation {
  dev_overrides {
    "tpretz/zabbix" = "$_kind_tf_dev"
  }
  direct {}
}
EOF
export TF_CLI_CONFIG_FILE="$_kind_env_dir/.dev.tfrc"
[ -x "$_kind_tf_dev/terraform-provider-zabbix" ] || echo "ADVARSEL: $_kind_tf_dev/terraform-provider-zabbix finnes ikke. Kjør envs/local/kind-up.sh eller bygg forken (se README)."
export ZABBIX_URL=http://localhost:8888/api_jsonrpc.php ZABBIX_USER=Admin ZABBIX_PASS=zabbix
export TF_VAR_smtp_server=mailpit.monitoring.svc
export TF_VAR_kube_api_token="$(kubectl get secret zabbix-k8s-zabbix-helm-chart -n monitoring -o jsonpath='{.data.token}' 2>/dev/null | base64 -d)"

if [ -z "$TF_VAR_kube_api_token" ]; then
  echo "ADVARSEL: fant ikke token. Er zabbix-k8s installert og oppe? Kjør source på nytt når den er det."
else
  echo "Miljø satt (token: ${#TF_VAR_kube_api_token} tegn). Gå til providers/tpretz og kjør terraform."
fi
unset _kind_env_dir _kind_env_root _kind_tf_dev
