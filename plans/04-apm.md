# Plan 04: APM med OpenTelemetry (traces, logger, metrikker) i Zabbix 8.0 mot kind

- **Tester hypotese:** APM og tracing (tertiær) i [hypotese.md](../docs/hypotese.md). Delspørsmål: kan Zabbix 8.0 ta imot traces, logger og metrikker fra en OpenTelemetry-app i kind, vise dem i APM-menyen og varsle på en feil?
- **Del av:** [kjoreplan.md](../docs/kjoreplan.md), fase 4
- **Research:** [06-apm.md](../docs/research/06-apm.md) og [04-exit-hindringer.md](../docs/research/04-exit-hindringer.md)
- **Logg:** `logs/04-apm.md` (lages fra [_mal.md](../logs/_mal.md) når planen startes)
- **Forutsetning:** Plan 03 er kjørt. Clusteret `zabbix-test` med Zabbix 8.0, proxy og Mailpit kjører i kind ([envs/local/](../envs/local/)), og varselkjeden mot Mailpit virker.

## Avgrensning

- Alt kjører i kind, i namespace `monitoring` (infrastruktur) og `otel-demo` (demo-appen).
- Vi tester funksjon, ikke ytelse. Ytelse og skalering mot Tempo og Loki er utenfor planen.
- Terraform dekker ikke `apm*`-ressursene (research 06 §5). Datakilde og proxy-innstillinger settes i UI eller API og noteres som avvik fra «alt som kode». Triggere kan lages som kode hvis forken støtter *Telemetry query*-items, og det avklares i steg 5.
- Egen APM-proxy, adskilt fra Kubernetes-proxyen fra plan 03.
- Manifester og Helm-verdier skrives som filer i `envs/local/` (`apm-*.yaml`). Teamet kjører alle kommandoer ([AGENTS.md](../AGENTS.md)). Maks 1 time per blokkering.

## Åpne punkter fra research som avklares underveis

| Nr | Spørsmål | Avklares i |
|----|----------|------------|
| 1 | Hvilke miljøvariabler setter APM-parametrene i proxy-imaget (`/etc/zabbix/zabbix_proxy_apm.conf`)? | Steg 0 |
| 2 | Hvilken ClickHouse-versjon er støttet i 8.0? | Steg 0 |
| 3 | Hvor hentes `otel_all.sh` og SQL-skriptene fra i en container? | Steg 0 |
| 4 | Fungerer APM-proxyen faktisk i imaget? | Steg 2 |

## Steg

### Steg 0: Forhåndssjekk (15 min)

1. Les APM-konfigurasjonen i imaget:
   `podman run --rm --entrypoint sh docker.io/zabbix/zabbix-proxy-sqlite3:alpine-8.0.0 -c 'cat /etc/zabbix/zabbix_proxy_apm.conf'`
   Skriv hvilke parametere og miljøvariabler som finnes i loggen.
2. Slå opp støttede ClickHouse-versjoner i Zabbix 8.0 *Requirements* (tabellen «Third-party external surrounding software»). Velg image-tag deretter.
3. Finn `otel_all.sh` og tilhørende SQL i https://git.zabbix.com/projects/ZBX/repos/zabbix/browse/database/clickhouse (grenen `release/8.0`). Avgjør hvordan det kjøres i clusteret (ConfigMap + Job, eller engangskjøring fra verten).
4. `free -h` og `podman stats` (eller `docker stats`). Notér hvor mye minne kind-nodene bruker før vi legger til ClickHouse, Collector og demo-app. Mål: minst 8 GiB ledig.

Ferdig når: punkt 1–3 er besvart i loggen, og vi vet ClickHouse-versjon og hvordan tabellene opprettes.

### Steg 1: ClickHouse i kind (30 min)

1. Skriv `envs/local/apm-clickhouse.yaml`: StatefulSet (1 replika) med PVC, Service på 8123 (HTTP), og passord fra Secret. Passord skal ikke ligge i filen (bruk `kubectl create secret` manuelt).
2. Opprett databasen `otel`, kjør `otel_all.sh` (retention 7 dager, `-t 604800`), og opprett brukeren `zabbix` med `SELECT, INSERT` på `otel.*`.
3. Verifiser: `SHOW TABLES FROM otel` viser `otel_traces`, `otel_logs` og fire `otel_metrics_*`-tabeller, og `SELECT count() FROM otel.otel_traces` som brukeren `zabbix` gir `0`.

Ferdig når: tabellene finnes og brukeren `zabbix` kan lese dem.

### Steg 2: Datakilde og APM-proxy (30 min)

1. I Zabbix web: *Administration → General → APM* (før 8.0.1: *Data Source → APM*). Aktiver global datakilde: ClickHouse, URL `http://<clickhouse-service>.monitoring.svc:8123`, bruker `zabbix`, database `otel`. Trykk *Test*, deretter *Update*.
2. Opprett proxyen `apm-proxy` (aktiv) i *Administration → Proxies*. Fanen *APM*: aktiver «Data collection», «Max messages per second» `100`, og resource attribute `deployment.environment.name=test` for traces, metrics og logs.
3. Skriv `envs/local/apm-proxy.yaml`: Deployment og Service på 4317. Bruk `zabbix/zabbix-proxy-sqlite3:alpine-8.0.0`, `ZBX_HOSTNAME=apm-proxy`, `ZBX_SERVER_HOST=zabbix-zabbix-server`, og APM-parametrene fra steg 0 (`StartAPMCollector=1`, `APMListenIP=0.0.0.0`, `APMListenPort=4317`).
4. Verifiser: proxyen vises med nylig *Last seen*. `kubectl logs` viser at APM-collectoren starter uten feil.

Ferdig når: `apm-proxy` er online og lytter på 4317. Hvis APM-collectoren ikke starter i imaget, dokumenteres det som funn (åpent punkt 4).

### Steg 3: OpenTelemetry Collector og demo-app (40 min)

1. Installer OpenTelemetry Collector (Helm chart `open-telemetry/opentelemetry-collector`) i `monitoring` med verdier i `envs/local/apm-collector-values.yaml`:
   - exporter `otlp_grpc/zabbix` med `endpoint: apm-proxy.monitoring.svc:4317`, `tls.insecure: true` og `sending_queue.batch`
   - pipelines for `traces`, `metrics` og `logs` mot den exporteren
   - `k8sattributes`-prosessor, `kubeletstats`-receiver (metrikker) og `filelog`-receiver (pod-logger)
2. Installer OpenTelemetry-demoen (Helm chart `open-telemetry/opentelemetry-demo`) i `otel-demo`, med Collector-endepunktet satt til vår Collector. Skru av demoens egne Jaeger, Grafana og Prometheus for å spare minne.
3. Verifiser: *APM → Metrics* viser data fra clusteret, *APM → Traces* viser traces fra demo-appen, og *APM → Logs* viser loggposter. Ingen eksport-feil i Collector-loggen.

Ferdig når: alle tre signaler er synlige i APM-menyen. Hvis ressursene ikke rekker for hele demoen, bruk en enkel egen app (én tjeneste med OTel SDK mot OTLP/gRPC).

### Steg 4: Feilsøking med traces og logger (30 min)

Samme oppgave som vi ville gjort i Grafana/Tempo, for å sammenligne:

1. **Treg forespørsel:** sett feature-flagget `intlShippingSlowdown` til `10sec` i demoen. Finn tracen i *APM → Traces* (operasjon `user_checkout`, min. varighet `10s`) og finn span-en som tar tiden.
2. **Feil:** sett `paymentFailure` til `50%`. Finn loggposter i *APM → Logs* (tjeneste `payment`) og følg trace-ID til tracen.
3. Noter hvor mange klikk det tar, og hva som mangler sammenlignet med Tempo og Loki (søk, filter, korrelasjon).
4. Sett flaggene tilbake til `off`.

Ferdig når: begge feilene kan spores til årsak i Zabbix uten å bruke andre verktøy.

### Steg 5: Alarm fra telemetri (30 min)

1. Lag en host `otel-demo` (hostgruppe `app`) med *Telemetry query*-items: `checkout.response_time.p95` (traces, p95 av `Duration`, betingelser `ServiceName=checkout` og `SpanKind=Server`, JSONPath `$..p95.max()`, multiplikator `1.0E-9`) og `payment.failed` (logger eller traces med feilstatus).
   Server eller proxy må ha `StartTelemetryQueryPollers` større enn 0. Sjekk om Helm-verdiene for serveren setter den.
2. Lag triggere: `max(/otel-demo/checkout.response_time.p95,5m)>2 and nodata(/otel-demo/checkout.response_time.p95,5m)=0`, og en for feilede betalinger.
3. Sjekk om de samme itemene og triggerne kan lages med Terraform-forken. Noter resultatet, og hvis ikke: hvilken ressurs som mangler (bidragsspor, se [03-bidrag-tpretz.md](../docs/research/03-bidrag-tpretz.md)).
4. Provoser feilene fra steg 4 og verifiser at varselet kommer til Mailpit (`localhost:8025`) og at recovery kommer når flagget settes tilbake.

Ferdig når: en trigger basert på *Telemetry query* varsler til Mailpit og recovery kommer.

### Steg 6: Rydd og avslutt

- Skriv resultat og funn i loggen og fyll ut APM-raden i resultattabellen i [hypotese.md](../docs/hypotese.md).
- Oppdater [06-apm.md](../docs/research/06-apm.md) med det som ble verifisert eller motbevist.
- Hvis noe skal bort: `helm uninstall` for Collector og demo, og `kubectl delete -f envs/local/apm-*.yaml`. Hele sandboxen fjernes med `kind delete cluster --name zabbix-test`.

## Ja/nei-test (hypotese APM)

**Ja** hvis alle disse stemmer:

1. Traces fra OpenTelemetry-demoen vises i *APM → Traces* (steg 3).
2. Loggposter og metrikker fra clusteret vises i *APM → Logs* og *APM → Metrics* (steg 3).
3. En feil kan spores til årsak, fra loggpost via trace-ID til den trege tjenesten (steg 4).
4. En trigger basert på *Telemetry query* varsler til Mailpit ved høy latens eller feilrate, og recovery kommer (steg 5).

**Nei** hvis punkt 1 ikke lar seg få til innenfor tidsboksen. Da dokumenteres hindringen som resultat (maks 1 time per blokkering).

**Delvis** hvis punkt 1 og 2 virker, men 3 eller 4 ikke. Notér hva som mangler, spesielt for logger (søk og retention mot Loki).

## Risiko

| Risiko | Tiltak |
|--------|--------|
| Proxy-imaget starter ikke APM-collectoren (miljøvariabler ukjent) | Les `zabbix_proxy_apm.conf` i steg 0. Fallback: mount egen konfigfil. Ellers dokumentér som funn |
| For lite minne for ClickHouse, Collector og demo-app | Mål i steg 0. Skru av demoens egne observability-komponenter, eller bruk en enkel egen app |
| OTLP/HTTP fra apper (Zabbix tar bare gRPC) | Alle apper går via vår Collector |
| ClickHouse-versjon eller skript passer ikke | Bruk skriptene fra `release/8.0` og versjonen fra requirements |
| Hemmeligheter havner i git | ClickHouse-passord kun i Kubernetes-Secret og i UI. Se [AGENTS.md](../AGENTS.md) |
