# Logg: provider-evaluering

- **Plan:** ../plans/01-provider.md
- **Hypotese:** 1 (IaC)
- **Deltakere:**

## Logg

| Tid | Hva ble gjort | Kommando/lenke | Funn |
|-----|---------------|----------------|------|
| 2026-12-17 09:55 | Steg A: gjennomgang av `tpretz` og `elastic-infra` (README, go.mod, API-COVERAGE, releases) | GitHub (lesing) | `tpretz` v2 tester mot 8.0 i nightly, men mangler `action`. `elastic-infra` har `action`, men er eldre claranet-fork og 8.0-støtte er ukjent. Detaljer i [research](../docs/research/01-zabbix-8.md). |
| 2026-12-17 10:05 | Steg B: skrev `envs/local/docker-compose.yml`, `.env.example`, README og `.gitignore` | Docker Hub (tags) | Tag `alpine-8.0-latest` finnes for server, web og agent2. Ikke startet ennå. |
| 2026-12-17 10:30 | Steg C: skrev `providers/tpretz/` (hostgroup, template, item, host, trigger) | provider-docs | Ingen action-ressurs i `tpretz`. Ikke kjørt. |
| 2026-12-17 10:50 | Steg C: skrev `providers/elastic-infra/` (hostgroup, template, item, host, trigger, action), pinnet 1.2.1 | `website/docs/r/*.markdown`, `resource_zabbix_action.go` | Docs er utdaterte: trigger-eksempler bruker gammel syntaks (vi bruker ny), `template` dokumenterer `group` men eksempel bruker `groups`. Ingen templategroup-ressurs. Host-endringer i `interfaces` gir recreate. Ikke kjørt. |
| | Steg B: `docker compose up -d` feilet | `docker compose up -d` | `Bind for 0.0.0.0:10051 failed: port is already allocated`. Compose gjort porter konfigurerbare (`ZABBIX_SERVER_PORT`, `ZABBIX_WEB_PORT`). |
| | Steg B: `zabbix-agent2` restarter i løkke | `docker compose logs zabbix-agent2` | `ServerActive ... "zabbix-server:10051" specified more than once`. Imaget legger `ZBX_SERVER_HOST` til aktive servere selv. Fjernet `ZBX_ACTIVESERVERS` fra compose. Server, web og postgres kjører (healthy). |
| 2026-12-17 10:04 | Steg B: alle fire containere kjører | `docker compose up -d` | Sandbox oppe etter to rettelser (port, agent2). Gjenstår: `apiinfo.version`, rolle og bruker. |
| 2026-12-17 10:12 | Steg B: agent-host viste «Connection refused» mot `127.0.0.1:10050` | web-UI (Data collection → Hosts → Zabbix server) | Standardhosten «Zabbix server» peker på `127.0.0.1`, men agenten kjører i egen container. Løst ved å sette agent-interface til *Connect to: DNS*, `zabbix-agent2`, port 10050. ZBX-ikonet ble grønt. Manuell UI-endring, ikke i IaC. |
| 2026-12-17 10:13 | Steg C: Terraform installert | `terraform version` | Terraform v1.17.3. |
| 2026-12-17 10:23 | Steg C: `tpretz` `terraform apply` feilet | `terraform apply` | `invalid character '<' looking for beginning of value`. Årsak: `ZABBIX_URL` manglet `/api_jsonrpc.php`, så provideren fikk HTML fra web-UI-et. Feil i min instruksjon, ikke i provideren. Rettet: `ZABBIX_URL=http://localhost:8080/api_jsonrpc.php`. |
| 2026-12-17 10:32 | Steg C: `tpretz` `terraform apply` mot Zabbix 8.0 | `terraform apply` | OK. Alt ble opprettet (hostgrupper, template, item, hosts, trigger) etter at `terraform`-brukeren fikk Super admin-rolle. Feilen før var manglende rettigheter. Gjenstår: `plan` uten endringer, endring av `load_threshold`, kontroll i UI, `destroy`. |
| 2026-12-17 10:40 | Steg C: `tpretz` plan og apply med `-var load_threshold=8`, deretter plan uten variabel | `terraform plan`, `terraform apply -var load_threshold=8`, `terraform plan` | Staten var tom (plan: 8 to add), så apply opprettet alt med terskel 8 (8 added, 0 destroyed). Siste `plan` uten `-var` viser 1 endring (macro 8 → 5), som er forventet fordi default er 5, ikke et idempotensbrudd. Macro-endring vises som fjern/legg til av `macro`-blokk med ny id. Idempotens (No changes med samme input) er ikke bevist ennå. |
| 2026-12-17 10:41 | Steg C: `tpretz` idempotens og endring | `plan -var load_threshold=8`, `apply`, `plan` | **OK.** `plan` med samme input: No changes. `apply` (terskel 8 → 5): 0 added, 1 changed, 0 destroyed (kun macro på templaten). `plan` etterpå: No changes. Triggeren og andre ressurser var uberørt. `tpretz` er idempotent mot Zabbix 8.0 for host, hostgroup, templategroup, template (med macro), item og trigger. |
| 2026-12-17 10:45 | Steg C: `elastic-infra` `terraform apply` mot Zabbix 8.0 | `terraform init`, `terraform apply` | **Feiler.** `-32600 Invalid request: Invalid parameter "/": unexpected parameter "auth"` på alle `zabbix_host_group`. Klienten (`claranet/go-zabbix-api`) sender `auth` i JSON-body, noe 8.0 avviser (krever `Authorization: Bearer`-header). Ikke verifisert mot Zabbix changelog (antakelse). Første versjonsfeil i `versions.tf` (`required_version = "1.5"`) var en feilretting av `>= 1.5`. |
| | Steg B: start sandbox (teamet kjører) | `docker compose up -d` i `envs/local` | |
| | Steg B: verifiser `apiinfo.version` | se [envs/local/README.md](../envs/local/README.md) | |
| | Steg B: opprett Terraform-rolle og -bruker | web-UI | |

## Avvik fra planen

- Agent-hosten i sandboxen måtte rettes manuelt i web-UI-et (interface DNS `zabbix-agent2`). Det er ikke automatisert. Hvis vi vil ha dette reproduserbart, kan det legges inn som en `zabbix_host` i IaC-testen (plan 02).
- Steg A ble ikke gjort helt som planlagt: vi kunne ikke søke i kode (GitHub code search krever innlogging), så fjernede API-metoder (`hostinterface.*`, `massupdate`) er sjekket ved å lese API-klienten og dokumentasjon, ikke ved fullt søk. Endelig svar kom i steg C: `elastic-infra` feilet på `auth`-parameteren, ikke på de fjernede metodene.

## Resultat

- **Ja/Nei:** Delvis. `tpretz` klarer 4 av 5 ressurstyper (action mangler) og er idempotent mot Zabbix 8.0. `elastic-infra` fungerer ikke mot 8.0.
- **Begrunnelse:** `elastic-infra` bruker en gammel klient som sender `auth` i JSON-body (avvist av 8.0, ikke verifisert mot changelog). `tpretz` ga 8 added ved første apply, No changes ved plan med samme input, og kun macro-endring ved endret variabel.
- **Beslutning:** `tpretz` er valgt provider. Alternativ 1: bidra med `zabbix_action` (og evt. mediatype, usergroup, user) til `tpretz` i plan 02. Fallback: Ansible `community.zabbix` eller direkte API for action.
- **Oppfølging:** skriv `plans/02-iac.md`; undersøk bidragsprosess (CONTRIBUTING, PR #54 som mal, v2.1-plan for alerting); legg agent-host inn som IaC.
