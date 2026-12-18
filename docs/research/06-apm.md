# Research 06: APM (traces, logger og metrikker) i Zabbix 8.0 mot kind

Dato: 2026-12-18. Grunnlag for fase 4 i [kjoreplan.md](../kjoreplan.md) (tertiær hypotese, APM/tracing). Ingen kodeendringer her.

Merking: **[V]** = lest i dokumentasjon, med kilde. **[A]** = vår vurdering eller ikke sjekket mot kilde. **[?]** = ukjent, må avklares før eller under planen.

## 0. Kort oppsummering

- Zabbix APM tar imot alle tre OpenTelemetry-signalene: traces, metrikker og logger **[V]**. De lagres i **ClickHouse**, som er eneste støttede datakilde **[V]**.
- **Bare Zabbix proxy kan ta imot telemetri**, serveren kan ikke. Proxyen tar imot **OTLP/gRPC** (standard port 4317), ikke OTLP/HTTP **[V]**. Apper som sender HTTP trenger en OpenTelemetry Collector foran proxyen **[V]**.
- Server og frontend leser fra ClickHouse. Triggere og grafer lages med item-typen *Telemetry query* **[V]**.
- Zabbix har ikke dokumentert noen ferdig Kubernetes-oppskrift for APM. Guiden bruker én maskin med Docker Compose og 16 GB RAM **[V]**. Oppsettet i kind (ClickHouse, APM-proxy, Collector) må vi bygge selv **[A]**.
- Terraform-providerne dekker ikke `apm*`-ressursene (se [03-bidrag-tpretz.md](./03-bidrag-tpretz.md)) **[V]**.

## 1. Arkitektur

Kilde: https://www.zabbix.com/documentation/8.0/en/manual/installation/guides/more/monitor_opentelemetry (Zabbix 8.0).

```
Apper (OTel SDK) ──OTLP/gRPC──────────────┐
Apper (OTLP/HTTP) ─► OTel Collector ──OTLP/gRPC──► Zabbix proxy (APM) ──► ClickHouse
                                                                              ▲
                                                       Zabbix server + web ───┘ (leser)
```

- Apper med OTLP/gRPC (Java, .NET, Python m.fl.) kan sende direkte til proxyen **[V]**.
- Guiden bruker Collector fordi de fleste tjenestene i OpenTelemetry-demoen sender OTLP/HTTP, og fordi Collector også henter vert- og container-metrikker **[V]**.

## 2. Komponenter og oppsett

### 2.1 ClickHouse
- Opprett databasen `otel` og tabellene med scriptet `otel_all.sh` (følger med Zabbix-pakkene, `/usr/share/zabbix/sql-scripts/clickhouse/`). **Proxyen oppretter ikke tabellene selv** **[V]**.
- Tabeller: `otel_traces`, `otel_logs`, `otel_metrics_gauge`, `otel_metrics_sum`, `otel_metrics_histogram`, `otel_metrics_exponential_histogram` **[V]**.
- Retention styres av `-t` (sekunder) i scriptet. Standard er 31 dager, guiden bruker 7 dager. Kan endres senere med `ALTER TABLE ... MODIFY TTL` **[V]**.
- Opprett en bruker (`zabbix`) med `SELECT, INSERT` på `otel.*` **[V]**.
- Standard HTTP-port 8123. ClickHouse tar bare imot lokale tilkoblinger som standard (`listen_host`), så i kind må den lytte på cluster-nettverket **[V]**.
- Støttede ClickHouse-versjoner står i *Requirements* (tabellen «Third-party external surrounding software»). **Ikke lest** **[?]**. Guiden viser ClickHouse 26.9.
- ClickHouse kan også brukes som historikk-database i Zabbix. Det er et eget valg som ikke trengs for APM **[V]** (what's new 8.0).

### 2.2 Global datakilde i Zabbix
- *Administration → General → APM* (før 8.0.1: *Administration → Data Source → APM*). Aktiver «Enable global data source». Felter: type ClickHouse, URL, autentisering (bruker/passord), database `otel` **[V]**.
- Samme innstilling brukes av proxy, server og frontend, så den settes én gang **[V]**.
- Alternativt konfigureres `TelemetryProvider` i server- og proxy-konfigen, og `$TELEMETRY_PROVIDERS[]` i frontend **[V]** (what's new 8.0). Hvordan de to henger sammen i detalj er **[?]**.

### 2.3 Zabbix proxy med APM
- Opprett proxyen i *Administration → Proxies*. Fanen *APM* har «Data collection enabled», «Max messages per second» og «Add resource attributes» (nøkkel/verdi per kategori traces, metrics, logs) **[V]**.
- Proxy-konfig: `StartAPMCollector=1`, `APMListenIP`, `APMListenPort` (standard 4317), valgfritt `APMTLSCAFile`, `APMTLSCertFile`, `APMTLSKeyFile` **[V]**.
- Guiden bruker aktiv proxy, SQLite3 og en egen `ListenPort` (10052) fordi serveren ligger på samme maskin **[V]**.
- `APMListenIP` kan ikke være `127.0.0.1` hvis avsenderen er en container på samme maskin **[V]**. I Kubernetes må den lytte på `0.0.0.0` eller pod-IP **[A]**.
- **APM krever en proxy bygget med APM.** Pakker for Debian 12+, Ubuntu 24.04+ og Raspberry Pi OS har APM. På RHEL 10 kreves EPEL, CRB og eget pakke. Fra kilde: `--with-apm` **[V]** (what's new 8.0, upgrade notes).
- Om containerimaget `zabbix/zabbix-proxy-sqlite3:alpine-8.0.0` (brukt av Helm-chartet vårt) har APM-støtte: **verifisert delvis 2026-12-18** **[V]**. Binærfilen `/usr/sbin/zabbix_proxy` (8.0.0, revisjon c81e276) inneholder `StartAPMCollector` og `APMListenPort`, og imaget har `/etc/zabbix/zabbix_proxy_apm.conf`. At collectoren faktisk tar imot og skriver til ClickHouse, er **ikke testet** **[?]**. Hvilke miljøvariabler imaget bruker for APM-parameterne, er heller ikke sjekket **[?]**.
- Proxyen som allerede kjører i kind (`zabbix-k8s`) er for Kubernetes-monitorering. APM bør trolig ha en egen proxy for å ikke blande lasten **[A]**.

### 2.4 Sending av telemetri
- Collector-konfig mot Zabbix: eksporter `otlp_grpc/zabbix` med `endpoint: <proxy>:4317` og `tls.insecure: true` (uten APM-TLS). Bruk `sending_queue.batch`, slik at proxyen får færre meldinger (se «Max messages per second») **[V]**.
- Pipelines for `traces`, `metrics` og `logs` må alle peke på exporteren **[V]**.
- I OpenTelemetry-demoen må `span_metrics` beholdes i traces-pipelinen, ellers starter ikke Collector **[V]**.
- For Kubernetes brukes `k8sattributes`-prosessoren, `filelog`-receiveren (pod-logger) og `kubeletstats`/`k8s_cluster`-receiverne i Collector. Dette er standard OpenTelemetry-funksjonalitet, men **ikke testet mot Zabbix** av oss **[A]**.

## 3. Bruk i Zabbix

- Meny *APM*: *Traces*, *Logs*, *Metrics* **[V]**. Trace-ID i en loggpost lenker til tracen **[V]** (guiden, steg 6).
- Item-type *Telemetry query* (ogsa for LLD) med kategori Traces/Metrics/Logs, aggregerte kolonner (f.eks. persentil), betingelser (f.eks. `ServiceName`, `SpanKind`), oppdateringsintervall, `Time shift`, `Lookback limit` og `Granularity` **[V]**. Krever `StartTelemetryQueryPollers` på serveren (eller proxyen som overvåker verten) **[V]**.
- Guiden lager et item for p95 responstid (JSONPath `$..p95.max()`, multiplikator `1.0E-9`) og et for antall feilede betalinger, med triggere som `max(...,5m)>2 and nodata(...,5m)=0` **[V]**.
- Templates: *Generic OpenTelemetry by OTLP*, *Envoy Proxy by OTLP*, *Proxmox VE by OTLP* **[V]**.
- Tilgang: brukerroller styrer APM-seksjonen, og *APM filter* på brukergruppe begrenser data på resource attributes **[V]**.
- Intern overvåking av innsamlingen: item `zabbix[apm,export]` **[V]**.

## 4. Mot Kubernetes-clusteret vårt (forslag, **[A]**)

| Del | Forslag | Åpent |
|-----|---------|-------|
| ClickHouse | Egen Deployment/StatefulSet i `monitoring` med PVC | Offisielt Helm chart eller manifest, og krav til versjon **[?]** |
| Tabeller | Engangsjobb (Job) som kjører `otel_all.sh` mot ClickHouse | Hvor scriptet hentes fra utenom Zabbix-pakkene **[?]** |
| APM-proxy | Egen proxy-Deployment med `StartAPMCollector=1` og Service på 4317 | Imaget har APM-parametrene i binærfilen. Env-variabler og faktisk funksjon er ikke testet **[?]** |
| Collector | OpenTelemetry Collector (Helm chart `open-telemetry/opentelemetry-collector`) som DaemonSet for logger og noder, med `otlp_grpc`-exporter | Chartversjon og receiver-oppsett **[?]** |
| Demo-app | OpenTelemetry-demoen (Helm chart) med Collector-endepunkt mot vår Collector | Ressursbruk i kind (guiden anbefaler 16 GB RAM) **[?]** |
| Konfig i Zabbix | Datakilde og proxy-APM-innstillinger via UI eller API | Ingen Terraform-støtte, se under |

## 5. Terraform og IaC

- `apm*` og `ceprule` mangler i begge providere. De ville måtte gates med `V80` og testes bare på 8.0 **[V]** ([03-bidrag-tpretz.md](./03-bidrag-tpretz.md)).
- Telemetry query-items er vanlige items med en egen type. Om forken kan lage dem, er ikke sjekket **[?]**.
- Globalt APM-datakilde-oppsett er en innstilling, ikke en ressurs. API-støtte for den er ikke undersøkt **[?]**.

## 6. Åpne spørsmål (må avklares før planen)

1. ~~Har proxy-imaget APM-støtte?~~ Binærfilen har APM-parametrene (se 2.3). Gjenstår å teste at det fungerer, og hvilke env-variabler som setter dem. **[?]**
2. Hvilke ClickHouse-versjoner støttes i 8.0 (requirements-tabellen)? **[?]**
3. Hvordan hentes `otel_all.sh` og SQL-skriptene i en container (kilde: https://git.zabbix.com/projects/ZBX/repos/zabbix/browse/database/clickhouse)? **[?]**
4. Hva tåler kind på maskinen vår (RAM) med ClickHouse, proxy, Collector og en demo-app i tillegg til Zabbix? **[?]**
5. Dekker Zabbix «logger» som i Loki (søk, filter, retention), eller bare visning og items? Må vurderes i planen mot [04-exit-hindringer.md](./04-exit-hindringer.md) **[?]**

## 7. Kilder

- What's new in Zabbix 8.0: https://www.zabbix.com/documentation/8.0/en/manual/whatsnew
- Monitor application performance using OpenTelemetry: https://www.zabbix.com/documentation/8.0/en/manual/installation/guides/more/monitor_opentelemetry
- Telemetry query: https://www.zabbix.com/documentation/8.0/en/manual/config/items/itemtypes/telemetry_query
- Proxy-parametere: https://www.zabbix.com/documentation/8.0/en/manual/concepts/proxy/proxy_params
- Requirements: https://www.zabbix.com/documentation/8.0/en/manual/installation/requirements (bare delvis lest)
