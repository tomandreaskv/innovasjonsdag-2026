# Logg: APM med OpenTelemetry i kind

- **Plan:** [../plans/04-apm.md](../plans/04-apm.md)
- **Hypotese:** se [../docs/hypotese.md](../docs/hypotese.md) (APM/tracing)
- **Deltakere:**

## Logg

| Tid | Hva ble gjort | Kommando/lenke | Funn |
|-----|---------------|----------------|------|
| 10:18 (18.12) | Sjekket at proxy-imaget har APM | `podman run --rm --entrypoint zabbix_proxy docker.io/zabbix/zabbix-proxy-sqlite3:alpine-8.0.0 -V` | `zabbix_proxy` 8.0.0, revisjon c81e276. `-V` nevner ikke APM |
| 10:19 | Søkte etter APM-parametere i binærfilen | `grep -c StartAPMCollector /usr/sbin/zabbix_proxy` m.fl. | Begge `StartAPMCollector` og `APMListenPort` finnes (1 treff hver). Filen `/etc/zabbix/zabbix_proxy_apm.conf` finnes. **Støtte i binærfilen er verifisert, funksjon er ikke testet** |
| 10:18 | Minne på maskinen (Linux, podman) | `free -h` | 30 GiB totalt, ca. 17 GiB tilgjengelig med kind kjørende |
| 10:24 | Leste `/etc/zabbix/zabbix_proxy_apm.conf` i imaget | `cat /etc/zabbix/zabbix_proxy_apm.conf` | Miljøvariabler bekreftet: `ZBX_APMLISTENIP`, `ZBX_APMLISTENPORT`, `ZBX_APMTLSCAFILE`, `ZBX_APMTLSCERTFILE`, `ZBX_APMTLSKEYFILE`. `StartAPMCollector` står ikke i denne filen, trolig i `zabbix_proxy_forks.conf` |
| 10:25 | Leste `zabbix_proxy_forks.conf` | `grep -i -B2 -A2 apm /etc/zabbix/zabbix_proxy_forks.conf` | `StartAPMCollector=${ZBX_STARTAPMCOLLECTOR}` bekreftet. Proxyen lagrer telemetri i datakilden fra `TelemetryProvider`, eller den globale konfigurasjonen hvis den ikke er satt. Åpent punkt 1 i plan 04 er lukket |
| 10:27 | Installerte ClickHouse og schema | `kubectl apply -f envs/local/apm-clickhouse.yaml`, `apm-clickhouse-schema.yaml` | Seks tabeller opprettet i DB `otel` (`otel_logs`, `otel_traces`, fire `otel_metrics_*`). Passordet ble satt til `VELG-PASSORD` (kopiert plassholder fra kommentaren i manifestet) |
| 10:28 | Deployet APM-proxy | `kubectl apply -f envs/local/apm-proxy.yaml` | Pod `Running`. Proxyen logget `proxy "apm-proxy" not found` fordi den ikke var opprettet i Zabbix |
| 10:30 | Opprettet proxyen som kode | `providers/tpretz/apm.tf`, `terraform apply`, `terraform plan` | `zabbix_proxy.apm` (id=2). Plan ga «No changes». **Funn:** provideren har ingen felter for APM-fanen (data collection, rate limit, resource attributes) eller global datakilde. Det må settes i Zabbix-web |
| 10:33 | Satte datakilde og APM-fane i Zabbix-web | *Administration → General → APM* og proxyens APM-fane | Manuelt. Test mot ClickHouse OK |
| 10:39 | Sjekket lytter på 4317 | `grep -i ":10DD" /proc/net/tcp /proc/net/tcp6` | Lytter (`0A`). `ss`/`netstat` finnes ikke i imaget |
| 10:41 | Installerte Collector | `helm upgrade --install otel-collector open-telemetry/opentelemetry-collector` (chart 0.185.0, Collector 0.167.0) | DaemonSet heter `otel-collector-agent` (chartet legger på `-agent`). Eksporter `otlp_grpc/zabbix` godtatt |
| 10:42 | Rettet kubelet-feil | `insecure_skip_verify: true` for `kubelet_stats` | kind-kubelet har sertifikat uten IP-SAN. Nøkkelen heter `kubelet_stats`, ikke `kubeletstats` |
| 10:43 | Feilsøkte tom ClickHouse | `kubectl logs deploy/apm-proxy` | Proxy: `[apm worker #1] ... AUTHENTICATION_FAILED`. Passordet i datakilden hadde ikke nådd proxyen. Etter at passordet ble lagret på nytt og proxyen startet på nytt (`kubectl rollout restart`), virket det. Proxy-loggen: `Open Telemetry collector listening on 0.0.0.0:4317` |
| 10:49 | Verifiserte dataflyt | `SELECT count() FROM otel.<tabell>` | `otel_logs` 888, `otel_metrics_gauge` 6300, `otel_traces` 0 (ingen app sender traces ennå) |
| 10:50 | Installerte OpenTelemetry-demoen | `helm upgrade --install otel-demo open-telemetry/opentelemetry-demo -n otel-demo --create-namespace -f envs/local/apm-demo-values.yaml` (chart 0.43.1, demo 3.2.0) | 25 pods. Collector-servicen `otel-collector` (4318) ble funnet av demoen. Tok ca. 5 minutter å starte (image-nedlasting) |
| 10:55 | Telte traces | `SELECT count() FROM otel.otel_traces` | **12 049 spans.** Kjeden demo → Collector → APM-proxy → ClickHouse fungerer |
| 10:56 | Sjekket *APM → Traces/Metrics/Logs* i Zabbix-web | Manuelt, skjermbilder | Alle tre sidene viser data. Traces har filter (service, operasjon, varighet, status), Metrics viser gauge/sum/histogram, Logs viser `trace_id` i teksten. Mange traces vises som «No root span found» (Envoy/frontend-proxy-spans uten rot) |
| 11:04 | Opprettet host for telemetry query-items | `zabbix_host.otel_demo` i `providers/tpretz/apm.tf` (`proxyid` = apm-proxy), `terraform apply` og `plan` | Host id=10828, plan ga «No changes». Miljøvariabler settes med `source envs/local/kind-env.sh`. **Funn:** provideren har ingen ressurs for *Telemetry query*-items eller dashboards, de lages i web |
| 11:10 | Utvidet forken med `zabbix_item_telemetry` | Go i `terraform-provider-zabbix` (`internal/zabbix/telemetry.go`, `provider/resource_telemetry_common.go`), `go build`, `go test`, bygget til `~/tf-dev` | Item type 24 med `query`-objekt. Enhetstester grønne. Registrert i dekningstestene som «pending» (ingen akseptansetest) |
| 11:14 | Opprettet 3 items via Terraform | `span_errors`, `span_latency_p95`, `error_logs` i `apm.tf`. `StatusCode` = `Error`, `SeverityText` = `ERROR`/`error` (verifisert i ClickHouse) | Apply OK (id 73672-73674). **Funn:** `item.get` gir `query: []` for andre item-typer (dekoding feilet), `metric_point_type=sum` også for traces/logs, og serveren setter `formulaid` A/B selv. Rettet i forken |
| 11:17 | Idempotenssjekk | `terraform plan -detailed-exitcode` | «No changes», exit 0 (ja) |
| 11:22 | Dependent items og triggere | `zabbix_item_dependent` (JavaScript-preprosessering) og `zabbix_trigger` i `apm.tf`, `apm_latency_max_ms` i `variables.tf` | Apply OK (items 73675-73677, triggere 33886-33887), plan «No changes». **Funn:** telemetry-items returnerer JSON-liste med 15s-bøtter (`[{"clock":…,"p95":…}]`, p95 i ns), `[]` uten treff. Feilitemet var tomt fordi siste feilspan var 15 min gammel. Prioritet heter `warn` i provideren |
| 11:27 | Ende-til-ende: feil i demo → varsel | `productCatalogFailure` på i demoen (feature flag) | Feilspans (4→6→10→18 per 15s-bøtte) ga problem «Feilende spans på OpenTelemetry demo» (Warning) 12:27:53 i web og e-post i Mailpit. Recovery ikke verifisert ennå |
| 13:08 | Recovery | `productCatalogFailure` av | Problemet lukkes og recovery kommer (bekreftet av teamet) |

## Avvik fra planen

- Terraform-provideren dekker ikke APM-innstillinger, så datakilde og proxyens APM-fane settes manuelt i web. Dette er et funn for IaC-vurderingen.
- Proxyen trengte omstart etter at datakilde-passordet ble rettet.
- Provideren manglet item-typen *telemetry query*. Vi la til `zabbix_item_telemetry` i forken (`terraform-provider-zabbix`, ikke committet) i stedet for å bruke API-skript. Dashboards lages i web.

## Resultat

- **Ja/Nei:** Ja
- **Begrunnelse:** Traces, metrikker og logger flyter fra demo-appen til Zabbix APM. En trigger på telemetry query-items varsler til Mailpit når spans feiler.
- **Oppfølging:** Lag dashboard i web og eksporter som JSON. Commit og push forken, og vurder bidrag til providerne. Akseptansetester for `zabbix_item_telemetry` mangler.
