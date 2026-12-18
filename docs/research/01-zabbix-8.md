# Research 01: Zabbix 8.0 og IaC-støtte

Kilder: [What's new 8.0](https://www.zabbix.com/documentation/8.0/en/manual/whatsnew), [API changes 7.4 → 8.0](https://www.zabbix.com/documentation/8.0/en/manual/api/changes), [Terraform Registry](https://registry.terraform.io/v2/providers?filter%5Bname%5D=zabbix).

## Verifisert (lest i dokumentasjonen)

### APM og tracing (hypotese APM)
- APM basert på OpenTelemetry. Zabbix-proxy tar imot OTLP/gRPC, og data skrives til ClickHouse.
- Egen APM-meny i frontend, og item-typen *Telemetry query* for bruk i triggere, grafer og LLD.
- Nye API-er: `apmtrace`, `apmspan`, `apmmetric`, `apmlog`.
- Nye templates: *Generic OpenTelemetry by OTLP*, *Envoy Proxy by OTLP*, *Proxmox VE by OTLP*.
- Proxy-pakker: Debian 12+, Ubuntu 24.04+ og Raspberry Pi OS har APM inkludert. På RHEL 10 kreves EPEL, CRB og eget APM-pakke. Fra kilde kreves `--with-apm`.
- Nye server- og proxy-parametere: `TelemetryProvider`, `StartTelemetryQueryPollers`, `StartAPMCollector`.

### Kubernetes (hypotese 3)
- De gamle Kubernetes-templatene er **deprecated** og erstattet av **Kubernetes Cluster by HTTP**. De gamle beholdes kun for bakoverkompatibilitet.
- HTTP-baserte templates verifiserer nå TLS som standard. Styres med makroen `{$HTTP.TLS.VERIFY}` (`none`, `peer`, `full`). Må ofte settes i et testcluster med selvsignert sertifikat.
- Templates oppgraderes ikke automatisk ved Zabbix-oppgradering. De må importeres manuelt.

### API og IaC (hypotese 1)
- **Fjernet i API-et (breaking):** `host.massupdate`, `hostgroup.massupdate`, `template.massupdate`, `templategroup.massupdate` og alle skrive-metoder i `hostinterface` (`create`, `update`, `delete`, `massadd`, `massremove`). Interfaces må nå håndteres via `host`-metodene.
- En provider som bruker `hostinterface.*` eller `*.massupdate` vil feile mot 8.0.
- **API-tilgang er av som standard** for alle roller i nye installasjoner, og en tom *Allow list* nekter nå alt. Servicebrukeren/tokenet for Terraform må få en rolle med API-tilgang til riktige metoder.
- Dashboards har innebygd export/import i 8.0 og er dermed enklere å versjonere.
- Nye API-er: `ceprule` (complex event processing), `apm*`.

### Terraform-providere
- Det finnes **ingen offisiell** provider. Registeret har kun community-providere, blant annet `claranet/zabbix`, `elastic-infra/zabbix`, `atypon/zabbix`, `DigitalSolutionsCZ/zabbix`.
- `claranet/zabbix` siste release er v0.4.0 (fra GitHub API). Siste commit er fra 2023-03-10, så den anses som utdatert.

### Kandidater valgt for videre evaluering: `tpretz/zabbix` og `elastic-infra/zabbix`

| | tpretz | elastic-infra |
|---|---|---|
| Nedlastinger (registry) | ~972 000 | ~484 000 |
| Siste release | v2.0.0 (2026-08-27) | ikke sjekket |
| Siste commit | 2026-09-02 | 2026-11-06 (fiks av perpetual diff i `zabbix_action`) |
| Ressurser (README) | host, hostgroup, template, application, graph, trigger, mange item-typer (agent, snmp, simple, http, trapper, aggregate, external, internal, dependent, calculated, snmptrap), LLD-typer og `proto_*` | host, host_group, template, template_link, item, trigger, action (fra eksempler og commit) |
| Selvbeskrevet status | «not feature complete», ingen tester | Terraform 0.12+, Go 1.16 i README (eldre tekst) |
| Merknad | README nevner `application`, som er fjernet i Zabbix 5.4+. Kan tyde på eldre API-antagelser. | Har `template_link`-ressurs som styrer hvilke items og triggere som hører til et template |

Dette er hentet fra README-ene og er ikke testet. Hvorvidt de fungerer mot 8.0 avgjøres i [plans/01-provider.md](../../plans/01-provider.md).

## Steg A: funn fra kodegjennomgang (plan 01, 2026-12-17)

Kilder: [tpretz README (v2)](https://github.com/tpretz/terraform-provider-zabbix/blob/v2/README.md), [tpretz API-COVERAGE.md](https://github.com/tpretz/terraform-provider-zabbix/blob/v2/API-COVERAGE.md), [tpretz go.mod](https://github.com/tpretz/terraform-provider-zabbix/blob/v2/go.mod), [elastic-infra go.mod](https://github.com/elastic-infra/terraform-provider-zabbix/blob/master/go.mod), [claranet/go-zabbix-api host.go](https://github.com/claranet/go-zabbix-api/blob/master/host.go).

### tpretz/zabbix v2.0.0 (verifisert i dokumentasjon, ikke kjørt av oss)
- **Zabbix 8.0 er «early warning»:** testes i nightly mot 8.0-trunk, rapporteres men blokkerer ikke release. Støttede (release-blokkerende): 6.0, 7.0, 7.4. API-COVERAGE hevder at alle tester passerer mot 8.0-trunk.
- Egen klient (ikke `go-zabbix-api`), Go 1.25, plugin-SDK v2. Oppdager serverversjon via `apiinfo.version`, og avviser attributter som ikke finnes på serveren.
- **Ressurser:** host (med inline interfaces), hostgroup, template, templategroup, proxy, item (10 av 17 typer), item-prototyper, LLD-regler, trigger, trigger-prototyper, graph.
- **Mangler (bekreftet av egen API-COVERAGE):** `action`, `mediatype`, `user`, `usergroup`, `role`, `dashboard`, `maintenance`, `valuemap`, `service`, `sla`, `hostprototype`, `httptest`, `regexp`, `connector`, `apm*`, `ceprule`. Alerting-pipelinen (action, mediatype, usergroup, user) er planlagt som v2.1 («one unit»).
- Breaking release fra v0.17.0 (se MIGRATING.md). Minimum Zabbix er 6.0.
- Åpen PR #54 (macro type/description) er testet mot 6.0, 7.0, 7.4 og 8.0.

### elastic-infra/zabbix (fork av claranet)
- `go.mod` heter fortsatt `github.com/claranet/terraform-provider-zabbix`, Go 1.21, `claranet/go-zabbix-api` v1.0.0 og plugin-SDK v1.17 + v2.33. Altså eldre kodebase med 3.2-dokumentasjon i API-klienten.
- `go-zabbix-api` bruker `host.create`/`host.update`/`host.delete` med nøstede interfaces. Det vi så i `host.go` bruker **ikke** `hostinterface.*` eller `*.massupdate`. Resten av klienten er ikke gjennomgått.
- Har `zabbix_action` (siste PR #18 fikser perpetual diff). Siste release: v1.2.1. Støttet Zabbix-versjon er ikke dokumentert, så 8.0-støtte kan bare avgjøres ved test.

### Foreløpig vurdering (må bekreftes i steg C)
| | tpretz | elastic-infra |
|---|---|---|
| 8.0-støtte | Testet i nightly (early warning) | Ukjent, må testes |
| Action (varsling) | **Mangler** | Finnes |
| Dashboard / APM | Mangler | Ikke sjekket (trolig mangler) |
| Kodekvalitet / vedlikehold | Svært aktiv, omfattende tester | Aktiv, men eldre kodebase |

Konsekvens: ingen av dem dekker alt i plan 01. Sannsynlig utfall er `tpretz` for host/hostgroup/template/trigger, og enten `elastic-infra` (action) eller et bidrag (action/mediatype/usergroup i tpretz, som allerede er planlagt som v2.1). Bidrag til `tpretz` virker mest verdifullt: aktivt vedlikeholdt, har et testrammeverk mot flere Zabbix-versjoner og dokumentert veikart.

### Docker-images (Docker Hub, sjekket 2026-12-17)
- `zabbix/zabbix-server-pgsql`, `zabbix/zabbix-web-nginx-pgsql` og `zabbix/zabbix-agent2` har taggen `alpine-8.0-latest` (amd64 og arm64), sist pushet 2026-12-08. `8.0-ubuntu-latest` finnes også.
- Eksakt patchversjon er ikke avklart. Pin den når sandboxen er oppe (`apiinfo.version`).
- Postgres-versjon støttet av 8.0 er ikke verifisert. Compose bruker `postgres:17-alpine`.

## Ikke verifisert (må sjekkes på dag 1)

- Hvilke av providerne som fungerer mot Zabbix 8.0, og hvilke API-metoder de bruker (`hostinterface.*`, `massupdate`).
- Hvilke ressurser hver provider dekker: hostgrupper, templates, hosts, triggere, actions, dashboards og APM/telemetri-ressurser.
- Om Ansible `community.zabbix` støtter 8.0.
- Hvor aktive repoene er (siste commit, åpne issues/PR-er).
- Om Docker-images for Zabbix 8.0 og proxy med APM finnes og er stabile (kan ligge bak releasetag).
- Om 8.0 er en stabil release eller i tidlig fase (det finnes en side om 8.0.x minor-releaser).

## Konsekvenser for planen

1. Legg inn providersjekk i starten av dag 1, med fokus på `hostinterface`/`massupdate` og 8.0-støtte.
2. Hypotese 3 må bruke **Kubernetes Cluster by HTTP** og ta hensyn til `{$HTTP.TLS.VERIFY}`.
3. APM krever ClickHouse og APM-aktivert proxy i Docker Compose.
4. Terraform-token trenger en rolle med API-tilgang.
5. Bidragsmuligheter: oppdatere en provider bort fra fjernede API-metoder og eventuelt legge til APM-/CEP-ressurser.
