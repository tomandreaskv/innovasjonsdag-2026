# Innovasjonsdag 2026: Zabbix som alternativ til LGTM-stacken

## Bakgrunn

SKOOP har ansvar for LGTM-stacken (Loki, Grafana, Tempo, Mimir). Vi ønsker å undersøke om Zabbix kan være en mulig exit-strategi hvis vi på sikt vil bort fra Grafana.

Vi har i dag en Zabbix-instans som er satt opp tradisjonelt og viser informasjon om servere. Vi vil se på om Zabbix kan settes opp som Infrastructure as Code (IaC), og se på nyere features. Hvis vi får tid, ser vi også på APM og tracing.

## Valgt hypotese (primær): Zabbix som IaC

- **Vi tror at** hele Zabbix-konfigurasjonen (hostgrupper, templates, hosts, triggers og varslingsaksjoner) kan beskrives og rulles ut deklarativt med Terraform eller Ansible, uten manuell klikking i UI.
- **Vi vet at vi har rett hvis** en tom Zabbix-instans blir fullt konfigurert med én kommando (`terraform apply`), og en ny `apply` etterpå viser null endringer (idempotent).
- **Vi tester det ved å** starte Zabbix i Docker Compose og skrive Terraform-kode for 2 hostgrupper, 1 template, 2 hosts og 1 trigger med varsling. Deretter kjører vi `apply` og `plan` to ganger, og endrer til slutt én verdi i koden for å se at endringen propageres.

**Behov det treffer:** reproduserbar og versjonert konfigurasjon, i motsetning til dagens manuelt satte opp instans.

## Sekundær hypotese (hvis tid): Kubernetes-monitorering

- **Vi tror at** Zabbix kan overvåke et Kubernetes-cluster (noder, pods, deployments) like godt som dagens Prometheus/Mimir-oppsett for våre vanligste alarmer.
- **Vi vet at vi har rett hvis** minst 5 av våre faktiske produksjonsalarmer (f.eks. CrashLoopBackOff, høy minnebruk, pod not ready) trigger i Zabbix innen samme tidsrom som i dag.
- **Vi tester det ved å** installere Zabbix' Kubernetes-templates og proxy via Helm mot et lokalt kind-cluster, provosere feilsituasjonene og sammenligne varslene.

## Tertiær hypotese (hvis tid): APM og tracing

Zabbix 8.0 har APM basert på OpenTelemetry (proxy tar imot OTLP/gRPC, data lagres i ClickHouse, egen APM-meny og item-type for *telemetry query*).

- **Vi tror at** Zabbix 8.0 kan vise traces fra en OpenTelemetry-instrumentert app, og at en alarm kan lede til en trace som peker ut den trege tjenesten.
- **Vi vet at vi har rett hvis** en demo-app sender traces til Zabbix-proxy, vi ser dem i APM-menyen, og en trigger basert på *telemetry query* varsler på høy latens eller feilrate.
- **Vi tester det ved å** følge Zabbix-guiden «Monitor application performance using OpenTelemetry» med ClickHouse som datakilde, og deretter gjøre samme feilsøkingsoppgave som i Grafana/Tempo.
- **Mulig bidragssporet:** sjekk om Terraform-providerne støtter 8.0-ressurser som APM-konfigurasjon, og bidra hvis noe mangler (tidsbegrenset).

## Andre hypoteser (ikke valgt, mulig oppfølging)

| # | Tema | Kort |
|---|------|------|
| 2 | Dashboards som kode | Dashboards med minst 4 widgets kan versjoneres i git og importeres i en fersk instans. 8.0 har innebygd dashboard export/import. |
| 4 | Prometheus-metrikker inn i Zabbix | Eksisterende `/metrics` kan leses via Prometheus-preprocessing uten endringer i applikasjonen. |
| 6 | Loggoppslag (Loki-erstatning) | Log-items med regex dekker våre vanligste loggbehov. |

## Funn om Zabbix 8.0 (fra what's new, ikke verifisert i praksis)

Kilde: https://www.zabbix.com/documentation/8.0/en/manual/whatsnew

- **APM/tracing er nytt i 8.0** (se over). Krever ClickHouse og proxy med APM-støtte.
- **Kubernetes-templatene er deprecated i 8.0** og erstattet av *Kubernetes Cluster by HTTP*. Hypotese 3 bruker den nye. HTTP-templates verifiserer TLS som standard (`{$HTTP.TLS.VERIFY}`).
- **Breaking changes som påvirker IaC:** `host.massupdate`, `hostgroup.massupdate`, `template.massupdate`, `templategroup.massupdate` og alle skrive-metoder i `hostinterface` er fjernet. API-tilgang er av som standard, og en tom allow-list nekter alt. Terraform-providere skrevet for 7.x kan feile mot 8.0.
- Detaljer og kilder: [01-zabbix-8.md](./research/01-zabbix-8.md).
- **Ingen offisiell Terraform-provider.** Registeret har kun community-providere (f.eks. `claranet/zabbix`, `elastic-infra/zabbix`, `atypon/zabbix`, `DigitalSolutionsCZ/zabbix`). Støtte for 8.0 må sjekkes per provider.
- Andre nyheter: dashboard export/import, MCP-server, ClickHouse-støtte, JSON-datatype.

## Plan

Innovasjonsdagene er to arbeidsdager. Tidene er et utgangspunkt og kan justeres.

### Dag 1: Hypotese 1 (IaC)

| Tid | Aktivitet | Leveranse |
|-----|-----------|-----------|
| Morgen | Avklaringer: Terraform eller Ansible? Sjekk at Docker, Terraform og provider fungerer. Fordel roller. | Valgt verktøy, klart miljø |
| Før lunsj | Sett opp Zabbix lokalt med Docker Compose (server, web, Postgres, agent2). Lag API-token. | Kjørende Zabbix-instans |
| Etter lunsj | Skriv IaC for 2 hostgrupper, 1 template, 2 hosts og 1 trigger med varslingsaksjon. | Kode i repo |
| Ettermiddag | Test idempotens: `apply`, ny `plan` (forvent null endringer), endre én verdi og `apply` på nytt. | Ja/nei på hypotese 1 |
| Slutten av dagen | Dokumenter funn og hindringer i resultattabellen. Vurder om tid til hypotese 3 er realistisk. | Oppdatert [hypotese.md](./hypotese.md) |

### Dag 2: Hypotese 3 (Kubernetes) og oppsummering

| Tid | Aktivitet | Leveranse |
|-----|-----------|-----------|
| Morgen | Sett opp lokalt kind-cluster. Installer Zabbix Kubernetes-templates og proxy/agent via Helm. | Cluster synlig i Zabbix |
| Før lunsj | Velg minst 5 reelle produksjonsalarmer fra dagens oppsett. Lag tilsvarende triggere, helst som kode fra dag 1. | Liste over alarmer og triggere |
| Etter lunsj | Provoser feilsituasjoner (CrashLoopBackOff, høy minnebruk, pod not ready) og mål om og når Zabbix varsler. | Ja/nei på hypotese 3 |
| Ettermiddag | Oppsummer: hva dekker Zabbix og ikke dekker mot Mimir, Loki, Tempo og Grafana? Anbefaling om exit-strategi. | Konklusjon og demo |

### Reserve hvis vi er foran skjema

- Hypotese 2: dashboards som kode.
- Hypotese 4: Prometheus-metrikker inn i Zabbix.
- Tertiær hypotese: APM og tracing (Zabbix 8.0).

### Hvis vi sitter fast

- Hvis Terraform-provideren er umoden eller mangler ressurser: bytt til Ansible (`community.zabbix`) eller scripte mot Zabbix-API-et, og noter det som funn.
- Sett en tidsgrense på 1 time per blokkering, og dokumenter hindringen som resultat i stedet for å bruke mer tid.
- Hvis hypotese 1 ikke er ferdig ved slutten av dag 1, bruk morgenen dag 2 på å lande den før hypotese 3.

### Avklaringer før dag 1

- [ ] Hvem tar hvilken rolle (Zabbix-oppsett, IaC, Kubernetes)?
- [ ] Har vi tilgang til å lage API-token i den eksisterende Zabbix-instansen, eller kjører vi kun lokalt?
- [ ] Er kind, kubectl og Helm installert for dag 2?
- [ ] Hvilke 5 produksjonsalarmer skal vi sammenligne mot?
- [ ] Hvor skal vi vise resultatet (demo, kort presentasjon)?

## Resultat

_Fylles ut etter testing._

| Hypotese | Ja/Nei | Observasjoner |
|----------|--------|---------------|
| 1. IaC | Delvis (plan 01) | `tpretz` fungerer mot 8.0 og er idempotent for hostgroup, templategroup, template, item, host og trigger. `action` mangler (bidrag i plan 02). `elastic-infra` fungerer ikke mot 8.0 (`auth`-parameter avvist). |
| 3. Kubernetes | Delvis (plan 03) | kind (Docker og podman), Zabbix 8.0 og proxy bygges med `kind-up.sh`. `terraform apply` gir 16 ressurser og er idempotent. Varsel og recovery til Mailpit verifisert. S1–S4 og dataflyt fra *Kubernetes Cluster by HTTP* er ikke ferdig verifisert, se [logs/03-kubernetes.md](../logs/03-kubernetes.md). |
| APM/tracing | Ja (plan 04) | OTLP fra demo-appen via Collector og apm-proxy til ClickHouse. Traces, metrikker og logger vises i APM-menyen. Trigger på *telemetry query* varslet til Mailpit ved feilende spans. IaC: `tpretz` mangler item-typen, så vi la til `zabbix_item_telemetry` i forken. Items, dependent items, triggere og proxy er idempotente. Datakilde (ClickHouse), proxyens APM-fane og dashboards settes manuelt. Se [logs/04-apm.md](../logs/04-apm.md). |
