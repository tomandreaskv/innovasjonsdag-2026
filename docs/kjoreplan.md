# Kjøreplan: Zabbix 8.0 som IaC, lokalt (Docker Compose og kind)

Følger RPI (se [AGENTS.md](../AGENTS.md)). Hver fase har egen plan og logg. Detaljplan for en fase skrives rett før den startes, basert på funnene fra forrige fase.

## Mål

Avgjøre om Zabbix 8.0, satt opp som IaC, kan være en realistisk exit-strategi fra LGTM. Hypoteser og resultattabell: [hypotese.md](./hypotese.md).

## Avgrensning

Denne kjøreplanen omfatter kun lokale miljøer: Docker Compose og, som det største, et lokalt kind-cluster. Utrulling på delt cluster er utenfor denne planen og får en egen kjøreplan når de lokale fasene er ferdige.

## Faser

| Fase | Hva | Hvor | Hypotese | Plan | Avhenger av |
|------|-----|------|----------|------|-------------|
| 1 | Evaluere Terraform-providere (`tpretz/zabbix`, `elastic-infra/zabbix`) | Lokal Docker Compose | 1 | [01-provider.md](../plans/01-provider.md) | - |
| 2 | IaC-test: hostgrupper, template, hosts, trigger, action. Idempotenstest | Lokal Docker Compose | 1 | `plans/02-iac.md` (skrives etter fase 1) | 1 |
| 3 | Kubernetes-monitorering med *Kubernetes Cluster by HTTP* | Lokalt kind-cluster | 3 | `plans/03-kubernetes.md` | 2 |
| 4 | APM/tracing med OTLP, proxy og ClickHouse | Lokalt kind-cluster | APM | [04-apm.md](../plans/04-apm.md) | 3 |
| 5 | Oppsummering og anbefaling mot Mimir, Loki, Tempo og Grafana | - | alle | `plans/05-oppsummering.md` | 2 og minst én av 3 og 4 |

Fase 3 og 4 kan gå parallelt hvis vi er flere. Ikke start fase 3 og 4 før IaC-delen fra fase 2 er idempotent.

## Miljøer

1. **Lokalt (Docker Compose):** Zabbix 8.0 server, web, Postgres, agent2. Senere ClickHouse og proxy med APM. Raskt å bygge og rive.
2. **Lokalt kind-cluster:** for Kubernetes-monitorering og en OTel-demo-app. Dette er det største miljøet i denne planen.

## Senere (egen kjøreplan)

Delt cluster, med demo av funnene. Må avklares først: hvilket cluster og namespace, hvem godkjenner installasjon av Zabbix proxy og ClickHouse, hvordan Zabbix kjøres (Helm eller manifester) og hvordan det eksponeres. Mappen `envs/cluster/` brukes da.

## Avklaringer før oppstart

- [ ] Hvem tar hvilken fase og rolle?
- [ ] Er Docker, Terraform (eller OpenTofu), kind, kubectl og Helm installert hos alle?
- [ ] Hvilke 5 produksjonsalarmer sammenligner vi mot i fase 3?

## Risiko

| Risiko | Tiltak |
|--------|--------|
| Ingen provider støtter Zabbix 8.0 (fjernede API-metoder) | Fase 1 avgjør. Fallback: Ansible `community.zabbix` eller direkte API-kall. Vurder bidrag til provider. |
| Zabbix 8.0-images eller APM-proxy er vanskelig å få opp | Tidsboks på 1 time. Dokumenter som funn. |
| APM-oppsett (ClickHouse, proxy) tar for lang tid | Fase 4 er valgfri. Prioriter fase 1, 2 og 3. |
| Hemmeligheter havner i git | Tokens kun via miljøvariabler. Se [AGENTS.md](../AGENTS.md). |

## Logging

Hver plan får `logs/NN-tema.md` fra [_mal.md](../logs/_mal.md), oppdatert underveis. Resultattabellen i [hypotese.md](./hypotese.md) oppdateres når en fase er ferdig.
