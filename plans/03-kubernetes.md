# Plan 03: Kubernetes-monitorering med Zabbix i et lokalt kind-cluster

- **Tester hypotese:** 3 (Kubernetes) i [hypotese.md](../docs/hypotese.md). Delspørsmål: kan Zabbix dekke de alarmene vi i dag bruker Grafana/Mimir til, for et Kubernetes-cluster?
- **Del av:** [kjoreplan.md](../docs/kjoreplan.md), fase 3
- **Research:** [05-kind.md](../docs/research/05-kind.md) og [04-exit-hindringer.md](../docs/research/04-exit-hindringer.md)
- **Logg:** `logs/03-kubernetes.md` (lages fra [_mal.md](../logs/_mal.md) når planen startes)
- **Forutsetning:** Plan 02 er ferdig for e-postkjeden (Mailpit). Zabbix 8.0 kjører i Docker Compose ([envs/local/](../envs/local/)).

## Avgrensning (besluttet 2026-12-17)

- Container-runtime er Docker Desktop. Clusteret er kind med 3 control-plane og 2 worker, skrevet i [envs/local/kind-config.yaml](../envs/local/kind-config.yaml). Teamet har bekreftet at 5 noder går.
- **Alt kjører i kind:** Zabbix server, web og PostgreSQL (community-chartet `zabbix-community/zabbix`), Zabbix proxy og kube-state-metrics (offisielt chart), og Mailpit. Docker Compose-miljøet i [envs/local/](../envs/local/) står urørt som referanse og fallback.
- **Dashboards venter.** Denne planen tester metrikker, triggere og varsling, ikke visualisering.
- Alarmer er ikke valgt fra produksjon ennå. Vi bruker et realistisk scenario i stedet, beskrevet under. Produksjonsalarmene byttes inn senere.
- Varsling bruker kjeden fra plan 02 (e-post), men mot en Mailpit i clusteret.
- To Helm-charts brukes, og begge må ha sin egen release:
  - `zabbix-community/zabbix` (server): community-vedlikeholdt, ikke offisielt fra Zabbix **[V]**. Krever Kubernetes 1.34+ og Helm 4, og er bare testet med Helm 4 **[V]**.
  - `zabbix-chart-8.0/zabbix-helm-chart` (offisielt): kube-state-metrics, node-exporter og proxy for clustermonitorering **[V]**.

## Scenario: fire feil et Kubernetes-team faktisk får

En liten applikasjon (`demo`-namespace) rulles ut i clusteret. Vi provoserer fire feil og måler om og når Zabbix varsler. Dette er de vanligste driftshendelsene i et cluster **[A]**:

| Nr | Feil | Slik provoseres den | Forventet Zabbix-signal (må verifiseres mot templaten, se steg 3) |
|----|------|---------------------|-------------------------------------------------------------------|
| S1 | **Pod i CrashLoopBackOff** | Deployment med kommando som avslutter med feil | Trigger på restarts eller pod-status |
| S2 | **Deployment har færre ready-replikaer enn ønsket** | `kubectl scale deploy/demo --replicas=0`, eller image som ikke finnes (ImagePullBackOff) | Trigger på replica mismatch (`{$KUBE.REPLICA.MISMATCH.EVAL_PERIOD}`) |
| S3 | **Pod står i Pending** | Be om mer CPU/minne enn noden har | Trigger på pending pods (`{$KUBE.NAMESPACE.POD.PENDING.THRESHOLD}`) |
| S4 | **Node blir NotReady** | `docker stop` på en worker-container | Trigger på node-status eller antall noder |

Hvilke triggere template faktisk har, er ikke lest ferdig (research 05, §1.1). Steg 3 avklarer det. Dekker ikke templaten et scenario, er det et funn om at vi må skrive en egen trigger, og det noteres.

## Steg

Teamet kjører alle kommandoer (se [AGENTS.md](../AGENTS.md)). Maks 1 time per blokkering.

### Steg 0: Forhåndssjekk (10 min)

1. `docker info | grep -E "CPUs|Total Memory"`. Skriv tallene i loggen. Nå kjører også server og database i clusteret, så minnebehovet er høyere enn bare proxy.
2. `kind version`, `kubectl version --client`, `helm version`. **Helm må være 4.x** og kind-noden må være Kubernetes **1.34 eller nyere** (chartet håndhever dette med `kubeVersion`). Er Helm 3 installert, oppgraderes det først (`brew upgrade helm`).
3. Stans Compose-miljøet hvis minnet er trangt (`docker compose down`, uten `-v`, så dataene beholdes).

### Steg 1: Opprett cluster (10 min)

```sh
kind create cluster --config envs/local/kind-config.yaml
kubectl get nodes
```

Ferdig når: 5 noder er `Ready` (3 `control-plane`, 2 uten rolle), og `kubectl version` viser servertversjon 1.34 eller nyere. Er den eldre, settes `image: kindest/node:v1.34.x@sha256:...` på hver node i kind-config (digest fra kind sine release notes).

### Steg 2: Installer Zabbix server, Mailpit og clusteroppsett (30 min)

```sh
kubectl create namespace monitoring

# 2a. Zabbix server, web og PostgreSQL
helm repo add zabbix-community https://zabbix-community.github.io/helm-zabbix
helm repo update
helm upgrade --install zabbix zabbix-community/zabbix --version 8.0.1 \
  --dependency-update -n monitoring -f envs/local/zabbix-server-values.yaml
kubectl get pods -n monitoring -w

# 2b. Mailpit
kubectl apply -f envs/local/mailpit-k8s.yaml

# 2c. Tilgang fra verten (to terminaler, la dem stå)
kubectl port-forward -n monitoring service/zabbix-zabbix-web 8888:80
kubectl port-forward -n monitoring service/mailpit 8025:8025
```

Zabbix-UI: `http://localhost:8888`, innlogging `Admin` / `zabbix` (standard i chartet **[V]**, bytt passord før andre enn teamet kommer til). Mailpit: `http://localhost:8025`.

Ferdig når: server, web og PostgreSQL er `Running`, og innlogging på 8888 fungerer. Navn på tjenestene (`zabbix-zabbix-web`, serverens service for 10051) er avledet fra release-navnet og må bekreftes med `kubectl get svc -n monitoring`.

```sh
# 2d. Offisielt chart: kube-state-metrics, node-exporter og proxy mot serveren i clusteret
helm repo add zabbix-chart-8.0 https://cdn.zabbix.com/zabbix/integrations/kubernetes-helm/8.0
helm install zabbix-k8s zabbix-chart-8.0/zabbix-helm-chart --dependency-update \
  -f envs/local/zabbix-k8s-values.yaml -n monitoring
kubectl get pods -n monitoring
kubectl get secret zabbix-k8s-zabbix-helm-chart -n monitoring -o jsonpath={.data.token} | base64 -d
```

Ferdig når: kube-state-metrics, node-exporter (én per node) og proxy er `Running`. Tokenet limes **ikke** inn i logg eller kode. Det settes i `TF_VAR_kube_api_token`. Secretnavnet avhenger av release-navnet (`zabbix-k8s`), og bekreftes med `kubectl get secret -n monitoring`.

Merk: `ZBX_SERVER_HOST` i [zabbix-k8s-values.yaml](../envs/local/zabbix-k8s-values.yaml) må være serverens service i clusteret (utkast: `zabbix-zabbix-server.monitoring.svc:10051`). Tjenestenavnet må bekreftes med `kubectl get svc -n monitoring` før `helm install`.

### Steg 3: Koble clusteret til Zabbix (20 min)

Kun lesing og manuell sjekk i UI først, deretter som kode.

1. Legg proxyen til: Administration → Proxies, navn `zabbix-proxy`, active. (Som kode senere: `zabbix_proxy` med samme navn.)
2. Legg til en host `kind-zabbix-test`, overvåket av proxyen, med template *Kubernetes Cluster by HTTP*. Sett makroene:
   - `{$KUBE.API.URL}` = `https://kubernetes.default.svc` (standard, ikke endre hvis proxyen kjører i clusteret)
   - `{$KUBE.API.TOKEN}` = tokenet fra steg 2
3. Se på Monitoring → Latest data. Ferdig når: node-liste og pod-metrikker dukker opp (kan ta flere minutter).
4. **Les av hvilke triggere templaten gir** (Data collection → Templates → Kubernetes Cluster by HTTP → Triggers, og tilsvarende prototypene). Skriv listen i loggen og fyll inn forventet signal i scenariotabellen over.
5. Hvis `{$HTTP.TLS.VERIFY}=full` feiler mot kind: sett `{$HTTP.TLS.VERIFY:"Kubernetes Cluster"}` = `none` for testen, og noter det som funn.

### Steg 4: Kjør som kode (valgfritt, 20 min)

Flytt steg 3 og varslingskjeden til Terraform med fork-providerens, mot serveren i clusteret:

```sh
export ZABBIX_URL=http://localhost:8888/api_jsonrpc.php ZABBIX_USER=Admin ZABBIX_PASS=...
```

Ressurser: `zabbix_proxy`, `data.zabbix_template` for *Kubernetes Cluster by HTTP*, `zabbix_host` med `proxyid` og `macro` for URL og token, og kjeden fra [alerting.tf](../providers/tpretz/alerting.tf) med SMTP-server `mailpit.monitoring.svc` og port 1025 i stedet for `mailpit`. Tokenet kommer fra `TF_VAR_kube_api_token`, aldri fra kode. Ferdig når: `terraform plan` viser ingen endringer etter `apply`. Siden kjeden bor i et eget Terraform-oppsett, lages det som `providers/kind/`, ikke ved å endre `providers/tpretz/`, så Compose-oppsettet fortsatt virker.

### Steg 5: Provoser feilene og mål varsling (60 min)

For hvert scenario S1–S4: noter klokkeslett for feilen, når problemet vises i Zabbix, og om og når e-posten kommer i Mailpit (`http://localhost:8025`).

```sh
kubectl create namespace demo
# S1: CrashLoopBackOff
kubectl -n demo create deployment crash --image=busybox -- sh -c "exit 1"
# S2: ImagePullBackOff / replica mismatch
kubectl -n demo create deployment missing --image=ikke-et-image:1.0
# S3: Pending
kubectl -n demo create deployment tung --image=nginx
kubectl -n demo set resources deployment tung --requests=cpu=100
# S4: Node NotReady
docker stop zabbix-test-worker
# rydd etterpå: docker start zabbix-test-worker
```

Rydd ett scenario før neste, slik at et varsel kan knyttes til én feil.

### Steg 6: Rydd

```sh
kind delete cluster --name zabbix-test
```

Det fjerner også serveren og databasen i clusteret (data er borte). Docker Compose-miljøet er urørt og starter med `docker compose up -d` i `envs/local/`.

## Ja/nei-test (hypotese 3)

**Ja** hvis alle tre er sanne:
1. Clusteret med 5 noder vises i Zabbix, med nodestatus og pod-metrikker, fra den offisielle templaten.
2. Minst 3 av de 4 scenariene (S1–S4) gir et problem i Zabbix og en e-post i Mailpit.
3. Det går an å se hvor lang tid det tar fra feil til varsel (tiden noteres, og vurderes mot det vi forventer av Grafana-alarmer).

**Nei** hvis 1 ikke lar seg få til innen tidsboksen, eller færre enn 2 scenarier gir varsel. Begrunn hva som manglet (template, proxy, nettverk, token, trigger).

Delvis resultat (for eksempel metrikker vises, men S4 mangler trigger) er et gyldig resultat og skrives som **Delvis** med forklaring.

## Ikke i denne planen

- Dashboards (venter, besluttet).
- Alarmer fra produksjon (byttes inn senere).
- Logger og traces (Loki- og Tempo-erstatning).
- Utrulling på delt cluster (egen kjøreplan, krever godkjenning).
- Skalering og ytelse: vi måler ikke hvor mange noder Zabbix klarer.

## Risiko

| Risiko | Tiltak |
|--------|--------|
| `host.docker.internal` fungerer ikke fra pod i kind | Ikke lenger relevant: serveren kjører i clusteret. |
| Chartet krever Kubernetes 1.34+ og Helm 4 | Steg 0 sjekker versjonene. Eldre kind-image eller Helm 3 gir installasjonsfeil. |
| Community-chartet er ikke offisielt og kan avvike fra Zabbix sine egne anbefalinger | Noter som funn i vurderingen av å kjøre dette i drift. |
| Standardpassord `Admin`/`zabbix` på serveren i clusteret | Kun lokalt. Bytt før noen utenfor teamet får tilgang. |
| API-sertifikat avvises (`TLS.VERIFY=full`) | Steg 3.5. Noter som funn. |
| Template mangler trigger for et scenario | Skriv egen trigger, og noter som funn. |
| 5 noder bruker for mye av Docker Desktop | Steg 0 måler ressurser. Fallback: 1 control-plane + 2 worker, og noter avviket. |
| Tokenet havner i git eller logg | Kun `TF_VAR_kube_api_token`. Ikke lim det inn i samtalen eller loggen. |
