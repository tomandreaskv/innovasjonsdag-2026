# Innovasjonsdag 2026: Zabbix som alternativ til LGTM

Plattformområdet har innovasjonsdag. Teamet som har ansvar for LGTM-stacken (Loki, Grafana, Tempo, Mimir) undersøker om **Zabbix 8.0** kan være en mulig exit-strategi hvis vi på sikt vil bort fra Grafana.

Vi har i dag en Zabbix-instans som er satt opp tradisjonelt og viser serverinformasjon. Her ser vi på:

- å sette opp og konfigurere Zabbix som **Infrastructure as Code** (Terraform)
- Kubernetes-monitorering
- APM og tracing (nytt i Zabbix 8.0, basert på OpenTelemetry)

## Hypoteser

| Hypotese | Prioritet | Resultat |
|----------|-----------|----------|
| 1. Zabbix-konfigurasjon kan rulles ut deklarativt (IaC) og er idempotent | Primær | Delvis etter plan 01: `tpretz` fungerer og er idempotent, `action` mangler |
| 3. Zabbix overvåker Kubernetes like godt som dagens oppsett for våre vanligste alarmer | Sekundær | _ikke testet_ |
| APM: Zabbix 8.0 viser traces fra en OpenTelemetry-app | Tertiær | _ikke testet_ |

Detaljer (mal «vi tror at / vi vet at vi har rett hvis / vi tester det ved å») og oppdaterte resultater: [docs/hypotese.md](./docs/hypotese.md).

## Status

| Fase | Hva | Status |
|------|-----|--------|
| Research | Zabbix 8.0 og Terraform-providere | Påbegynt, se [docs/research/01-zabbix-8.md](./docs/research/01-zabbix-8.md) |
| 1 | Evaluere providerne `tpretz/zabbix` og `elastic-infra/zabbix` | Ferdig: `tpretz` valgt, bidra med `action` i plan 02. Se [plans/01-provider.md](./plans/01-provider.md) |
| 2 | IaC-test (hostgrupper, template, hosts, trigger, action) | Kjede som kode ferdig og idempotent (fork-provider), se [plans/02-iac.md](./plans/02-iac.md) |
| 3 | Kubernetes-monitorering (kind) | Pågår: server, proxy og varsling kjører i kind, se [logs/03-kubernetes.md](./logs/03-kubernetes.md) |
| 4 | APM/tracing | Ikke startet |
| 5 | Oppsummering og anbefaling | Ikke startet |

Hele kjøreplanen (lokalt: Docker Compose og kind): [docs/kjoreplan.md](./docs/kjoreplan.md). Delt cluster kommer i en egen plan senere.

## Viktige funn så langt

- Det finnes ingen offisiell Terraform-provider for Zabbix, bare community-providere. Vi evaluerer `tpretz/zabbix` og `elastic-infra/zabbix`.
- Zabbix 8.0 har fjernet API-metoder som `hostinterface.*` (skrive-metoder) og `*.massupdate`. Providere skrevet for 7.x kan feile.
- API-tilgang er av som standard i 8.0. Terraform-brukeren trenger en rolle med API-tilgang.
- Zabbix 8.0 har APM med OTLP, ClickHouse og egen APM-meny.
- De gamle Kubernetes-templatene er deprecated og erstattet av *Kubernetes Cluster by HTTP*.

## Struktur

```
├── README.md
├── AGENTS.md          arbeidsmåte (RPI, logg) og IaC-konvensjoner
├── docs/              hypotese, kjøreplan og research
├── plans/             detaljplaner per fase
├── logs/              arbeidslogg per plan (mal i _mal.md)
├── envs/
│   ├── local/         Docker Compose (og senere kind, APM)
│   └── cluster/       delt cluster (senere plan)
└── providers/         Terraform-kode per provider
```

## Arbeidsmåte

Vi følger RPI (Research → Plan → Implement) og fører arbeidslogg for hver plan. Se [AGENTS.md](./AGENTS.md).

## Komme i gang

Krever Docker (Docker Desktop), Terraform (eller OpenTofu), kind, kubectl, Helm 4 og Go (for å bygge fork-providern).

Hele sandboxen kjører i kind. Steg for steg, inkludert Terraform og pause/gjenopptak: [envs/local/README.md](./envs/local/README.md). Docker Compose-varianten (Zabbix uten Kubernetes) står i samme fil.
