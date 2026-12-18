# Lokal Zabbix 8.0-sandbox (Docker Compose)

Server, web (nginx), Postgres og agent2. Brukes i [plan 01](../../plans/01-provider.md) og senere faser. Kommandoene kjøres manuelt av teamet.

## Start

```sh
cd envs/local
cp .env.example .env        # fyll inn POSTGRES_PASSWORD
docker compose up -d
docker compose ps
docker compose logs -f zabbix-server   # vent til serveren har startet
```

- Web: http://localhost:8080 (standard innlogging `Admin` / `zabbix`, bytt passordet første gang)
- Zabbix-server (trapper): `localhost:10051`
- API: http://localhost:8080/api_jsonrpc.php

## Verifiser versjon og API

```sh
curl -s -X POST http://localhost:8080/api_jsonrpc.php \
  -H 'Content-Type: application/json-rpc' \
  -d '{"jsonrpc":"2.0","method":"apiinfo.version","params":[],"id":1}'
```

Forventet: `"result":"8.0.x"`. Noter eksakt versjon i loggen, og pin den i `.env` (`ZABBIX_TAG`).

## API-tilgang for Terraform

I 8.0 er API-tilgang av som standard for alle roller. Gjør dette i web-UI:

1. *Users → User roles → Create user role* (f.eks. `terraform`). Type: Super admin. Under *Access to API*: Enabled, og la Allow list stå på `*` eller list metodene som trengs.
2. *Users → Users → Create user* (f.eks. `terraform`), tildel rollen og en gruppe, og sett et passord.
3. Alternativt: *Users → API tokens* for brukeren. Token og passord lagres kun i miljøvariabler, aldri i git.

## Rydd opp

```sh
docker compose down -v
```

# Lokal sandbox i kind (alt i kind)

Zabbix-server, web, PostgreSQL, Mailpit og Kubernetes-monitorering kjører i kind. Brukes i [plan 03](../../plans/03-kubernetes.md). Kommandoene kjøres manuelt av teamet. Testet med kind v0.33.0, Helm v4.3.1, kubectl v1.37 og Kubernetes v1.37.0 på Docker Desktop. Chartet `zabbix-community/zabbix` krever Kubernetes 1.34+ og Helm 4.

## Rask start (anbefalt)

Forutsetninger: Docker Desktop, `kind`, `kubectl`, `helm` (v4), `terraform` og Go. Forken `terraform-provider-zabbix` (branch `v2`) må ligge ved siden av dette repoet, eller pekes ut med `ZABBIX_FORK_DIR`.

```sh
envs/local/kind-up.sh                   # cluster, server, Mailpit, k8s-monitorering og bygger forken
source envs/local/kind-env.sh
cd providers/tpretz
terraform init
terraform workspace new <navn>
terraform apply
```

Skriptet [kind-up.sh](./kind-up.sh) gjør det samme som stegene under og venter på at podene er klare.

## Start fra scratch (manuelt)

Kjør fra repo-roten:

```sh
kind create cluster --config envs/local/kind-config.yaml     # 3 control-plane + 2 worker
kubectl create namespace monitoring

helm repo add zabbix-community https://zabbix-community.github.io/helm-zabbix
helm repo add zabbix-chart-8.0 https://cdn.zabbix.com/zabbix/integrations/kubernetes-helm/8.0
helm repo update

helm upgrade --install zabbix zabbix-community/zabbix --version 8.0.1 \
  -n monitoring -f envs/local/zabbix-server-values.yaml
kubectl apply -f envs/local/mailpit-k8s.yaml
kubectl get pods -n monitoring -w                            # vent til server, web og postgres er Running

helm install zabbix-k8s zabbix-chart-8.0/zabbix-helm-chart --dependency-update \
  -f envs/local/zabbix-k8s-values.yaml -n monitoring
```

Ingen port-forward trengs: [kind-config.yaml](./kind-config.yaml) mapper NodePort-tjenestene til verten (`extraPortMappings`).

- Zabbix web: http://localhost:8888 (`Admin` / `zabbix`)
- Mailpit: http://localhost:8025

Verifiser etter oppstart (testet: `zabbix-zabbix-web` 80:30088 og `mailpit` 8025:30025, begge `200` fra verten):

```sh
kubectl get svc -n monitoring
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8888/
```

Chartet tar imot `zabbixWeb.service.nodePort`. Mailpit får også en tilfeldig NodePort på SMTP-porten (1025), som ikke brukes fra verten.

Hvis du heller vil bruke port-forward (for eksempel mot et eksisterende cluster som ble laget uten portmappinger):

```sh
kubectl port-forward -n monitoring service/zabbix-zabbix-web 8888:80
kubectl port-forward -n monitoring service/mailpit 8025:8025
```

## Konfigurasjon som kode (Terraform)

Krever fork-providern, som ligger i `../terraform-provider-zabbix` (branch `v2`) og bygges lokalt:

```sh
cd ../terraform-provider-zabbix && go build -o ~/tf-dev/terraform-provider-zabbix .
```

Fra `providers/tpretz/`. Miljøvariablene settes av et skript, som må kjøres i hvert nye terminalvindu:

```sh
source ../../envs/local/kind-env.sh     # fra repo-roten: source envs/local/kind-env.sh

terraform init
terraform workspace new kind-<dato>     # ferskt workspace per ny database
terraform apply
terraform plan                          # skal vise "No changes"
```

Skriptet [kind-env.sh](./kind-env.sh) setter `TF_CLI_CONFIG_FILE` (dev_overrides, generert i `envs/local/.dev.tfrc` med `$HOME/tf-dev`, overstyres med `TF_DEV_DIR`), `ZABBIX_URL`/`ZABBIX_USER`/`ZABBIX_PASS`, `TF_VAR_smtp_server`, og henter `TF_VAR_kube_api_token` fra clusteret. Varslingspassordet genereres første gang og lagres i `envs/local/.env.kind` (i `.gitignore`).

Dette oppretter hostgrupper, template, hosts, trigger og varslingskjeden, samt proxy og cluster-host. Ingen hemmeligheter ligger i kode.

## Pause og gjenopptak

```sh
docker stop $(docker ps -q --filter "name=zabbix-test")        # pause, beholder volumene
docker start $(docker ps -aq --filter "name=zabbix-test")      # gjenoppta, vent til 5 noder er Ready
kubectl get nodes && kubectl get pods -n monitoring
```

Ikke verifisert: kind kan ha problemer med å starte opp igjen et cluster med flere control-plane-noder. Kommer ikke alle noder `Ready` etter noen minutter, bygg opp på nytt (se over). Uten persistens (`zabbix-server-values.yaml`) går Zabbix-databasen tapt ved restart, med den overlever den en pause.

## Rydd opp

```sh
kind delete cluster --name zabbix-test
```

