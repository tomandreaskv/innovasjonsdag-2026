# Research 05: Zabbix mot Kubernetes i et lokalt kind-cluster

Dato: 2026-12-17. Grunnlag for fase 3 i [kjoreplan.md](../kjoreplan.md) (hypotese 3). Ingen kodeendringer her.

Merking: **[V]** = lest i dokumentasjon, med kilde. **[A]** = vår vurdering eller ikke sjekket mot kilde. **[?]** = ukjent, må avklares før eller under planen.

## 0. Kort oppsummering

- Zabbix 8.0 har en ferdig template, *Kubernetes Cluster by HTTP*, og en offisiell Helm chart som installerer kube-state-metrics, node-exporter og en Zabbix proxy i clusteret **[V]**. Proxyen kjører i *active*-modus som standard og kobler seg til serveren, så serveren trenger ikke nå inn i clusteret **[V]**.
- Serveren vår kjører i Docker Compose og publiserer port 10051 på verten **[V]** ([docker-compose.yml](../../envs/local/docker-compose.yml)). Proxyen i kind må derfor nå verten, og på Docker Desktop er `host.docker.internal` ment for dette **[V]**. Om vi bruker Docker Desktop, Colima, OrbStack eller noe annet er **[?]**.
- kind støtter flere `control-plane`-noder for å teste «high availability» **[V]**. Det gir et mer realistisk cluster, men gir ingen reell ekstra kapasitet.
- Template og chart dekker bare *Kubernetes-metrikker*. Spørsmålet om Zabbix kan erstatte Grafana er bredere (dashboards, logger, traces) og er ikke besvart av dette notatet. Se [04-exit-hindringer.md](./04-exit-hindringer.md) **[A]**.

## 1. Template og Helm chart

### 1.1 Template *Kubernetes Cluster by HTTP*
Kilde: https://www.zabbix.com/integrations/kubernetes (Zabbix 8.0).

- Bruker et script-item og HTTP-kall mot Kubernetes API, og leser metrikker fra kube-state-metrics **[V]**.
- Testet mot Kubernetes v1.32.6 **[V]**. Hvilken versjon kind gir oss, må velges via node-image **[?]**.
- Krever at `{$KUBE.API.URL}` (standard `https://kubernetes.default.svc`) og `{$KUBE.API.TOKEN}` (bearer token for service account) settes **[V]**. Template krever token-autentisering **[V]**.
- `{$HTTP.TLS.VERIFY}` er `full` som standard **[V]**. Om kind sitt sertifikat passerer dette, er **[?]**. Hvis ikke må makroen settes lavere for testen, og det må noteres som funn.
- Filtermakroer for noder, namespaces og PV-er, og terskler (CPU og minne 70/80 prosent, antall noder 2, pending pods 5 og 3, failed pods 5) **[V]**.
- Template har også «Kubernetes Node by HTTP». Items og triggere for noder er **ikke lest ferdig** **[?]**. Siden hadde mer innhold etter tegn 17000.
- De eldre templatene («Kubernetes nodes by HTTP» m.fl.) vises fortsatt på samme side. Prosjektets AGENTS.md sier at de er deprecated i 8.0 **[V]**.

### 1.2 Helm chart `zabbix-helm-chart`
Kilde: https://git.zabbix.com/projects/ZT/repos/kubernetes-helm/browse?at=refs/heads/release/8.0 (README lest).

- Repo: `helm repo add zabbix-chart-8.0 https://cdn.zabbix.com/zabbix/integrations/kubernetes-helm/8.0` **[V]**.
- Installerer kube-state-metrics, prometheus-node-exporter og Zabbix proxy **[V]**.
- **Viktig:** `zabbixProxy.enabled` er `false` som standard i tabellen, og må settes til `true` for at proxyen kommer med **[V]**.
- Proxyen er en Deployment med én replika, active-modus (`ZBX_PROXYMODE` 0), image `zabbix/zabbix-proxy-sqlite3:alpine-8.0.0` **[V]**. Verdien `ZBX_SERVER_HOST` må peke på serveren, og porten kan legges til etter kolon **[V]**.
- Navnet `ZBX_HOSTNAME` (standard `zabbix-proxy`) må stemme med proxy-navnet som registreres i Zabbix **[V]**.
- Token hentes fra secret `zabbix-zabbix-helm-chart` i namespace `monitoring` (hvis release heter `zabbix`) **[V]**:
  `kubectl get secret zabbix-zabbix-helm-chart -n monitoring -o jsonpath={.data.token} | base64 -d`
- Etter installasjon settes template på en host i Zabbix manuelt ifølge README. Hvordan dette gjøres som kode, er **[?]**: `zabbix_host` i fork-providerens har ikke proxy-støtte som vi har sjekket her, og `zabbix_proxy` finnes som ressurs i providerens dokumentasjon **[A]**.
- Chart-README er bare lest til tegn 12000 av en lengre tabell. Resten av verdiene (blant annet kube-state-metrics og node-exporter) er **ikke lest** **[?]**.
- Tested versions i README: Kubernetes v1.35.4, Helm 3.0+, Zabbix server 8.0 **[V]**.

## 2. kind med flere control plane-noder

Kilde: https://kind.sigs.k8s.io/docs/user/configuration/

- Konfig følger `kind: Cluster` / `apiVersion: kind.x-k8s.io/v1alpha4`, og noder angis i `nodes:` med `role: control-plane` eller `worker` **[V]**.
- «Multiple control-plane nodes may be specified in order to test a high availability control plane» **[V]**. Eksempel med tre workere finnes i dokumentasjonen.
- Kubernetes-versjon velges med `image: kindest/node:vX.Y.Z@sha256:...` per node, og digest bør tas fra release notes **[V]**.
- Hvordan kind håndterer flere control-plane-noder internt (kind starter en lastbalanserer-container foran API-serverne) er **[A]**, ikke sjekket her.
- Antall noder avgjør ressursbruk i Docker. Hver node er en container med full kubelet **[A]**. Minnet som er tilgjengelig for Docker på maskinene våre er **[?]**.

Forslag til testtopologi (**[A]**, må vurderes): 3 control-plane + 2 worker. Det gir nok noder til at triggere som «antall noder» og node-LLD gir mening.

## 3. Nettverk mellom kind og Zabbix i Docker Compose

- Serveren publiserer 10051 på verten `${ZABBIX_SERVER_PORT:-10051}` **[V]**.
- Docker Desktop: `host.docker.internal` er et spesialnavn som peker mot verten, og kan brukes fra containere **[V]**. Kilde: https://docs.docker.com/desktop/features/networking/networking-how-tos/
- kind-nodene er Docker-containere, og pods kjører inne i dem. Om `host.docker.internal` også løses fra pods (via nodens DNS), er **[?]** og må testes.
- Alternativ hvis det ikke fungerer: legge kind-nodene og Compose-nettverket på samme Docker-nettverk, eller bruke vertens IP **[A]**.
- Proxyen kobler seg *ut* til serveren, så ingenting må åpnes inn i clusteret **[V]** (active-modus). Serveren trenger derimot å nå proxyen for konfigurasjon bare i passiv modus, som vi ikke bruker.
- Webgrensesnittet og API-et brukes fra verten (`localhost:8080`) og påvirkes ikke **[V]**.

## 4. Ukjente som må avklares i planen

| Nr | Spørsmål | Hvordan avklares |
|----|----------|------------------|
| 1 | Hvilken container-runtime bruker teamet (Docker Desktop, Colima, OrbStack)? | Spør teamet, `docker info` |
| 2 | Hvor mye minne og CPU har Docker, og er 3 + 2 noder realistisk? | `docker info`, test |
| 3 | Fungerer `host.docker.internal` fra en pod i kind? | Egen liten test i planen |
| 4 | Passerer kind sitt API-sertifikat `{$HTTP.TLS.VERIFY}=full`? | Test, noter funn |
| 5 | Hva gir «Kubernetes Node by HTTP», og hvilke triggere følger med? | Les resten av template-siden og repo for template |
| 6 | Hvordan gjøres proxy, host og template-kobling som kode i fork-providerens? | Les `zabbix_proxy` og `zabbix_host`; skriv i planen |
| 7 | Hvilke 5 produksjonsalarmer fra Grafana sammenligner vi mot (kjøreplan, åpen avklaring)? | Spør teamet |
| 8 | Hva er målet om «erstatte Grafana» i praksis for denne fasen: bare alarmer, eller også dashboards? | Avklar med teamet før plan 03 |

## 5. Anbefaling til planen

- Tidsboks på 1 time for å få kind opp og proxyen koblet til, i tråd med AGENTS.md.
- Plan 03 bør ende i en ja/nei-test for hypotese 3, for eksempel «Zabbix viser nodestatus, pod-status og minst én trigger som utløses når en deployment skaleres til 0, og varselet kommer i Mailpit via kjeden fra plan 02».
- Gjenbruk e-postkjeden fra plan 02 (`providers/tpretz/alerting.tf`) slik at varsler fra clusteret går samme vei.
