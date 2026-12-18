# Research 02: Det `tpretz` ikke støtter, og veier rundt det

Dato: 2026-12-17. Hører til [plans/02-iac.md](../../plans/02-iac.md). Ingen kodeendringer her.

## Verifisert (lest i kilden, ikke kjørt av oss)

### tpretz/zabbix v2-grenen
Kilde: https://github.com/tpretz/terraform-provider-zabbix (`API-COVERAGE.md`, `CONTRIBUTING.md`, `DEVELOPMENT.md`, grenen `v2`).

- Dekker: host, hostgroup, template, templategroup, proxy, trigger, trigger prototype, graph, graph prototype og 10 av 17 item-typer (item, prototype, LLD). Global macro finnes ikke som ressurs. Macros ligger inline på host og template.
- Dekker ikke (ingen ressurs): `action`, `mediatype`, `usergroup`, `user`, `role`, `maintenance`, `valuemap`, `hostprototype`, `httptest`, `token`, `proxygroup`, `script`, `service`, `sla`, `dashboard`, `templatedashboard`, `connector`, `regexp`, `correlation`, discovery og globale innstillinger.
- Prosjektet kaller action + mediatype + usergroup + user for «varslingskjeden» og sier at den ene kjeden hindrer providern i å gjøre jobben sin. De målte på en standard 7.4: 5 actions, alle avslått, og 40 media types, ingen aktivert. Målt av dem, ikke av oss på 8.0.
- Målet v2.1 er `action`, `mediatype`, `usergroup`, `user`.
- All utvikling skjer på `v2`. `master` og `testenv` er frosset.
- Regler: én endring per commit. Si hva som ble målt mot hvilken Zabbix-versjon. Feil funnet underveis er separate endringer.
- Før push: `gofmt -l .` (ingen output), `make build vet test`, `make docs-check` ved skjemaendring, `make testacc` ved endring i provider- eller klientkode (krever Docker).
- `make testacc` kjører 6.0, 7.0 og 7.4 (release-gate). `make testall` legger til 8.0, som rapporteres, men ikke blokkerer.
- Mønster for nye ressurser: en fil `provider/resource_<type>_common.go` med en mod-funksjon (Terraform state → Zabbix struct) og en read-funksjon (omvendt), registrert i `provider/provider.go`. De to må være eksakte inverser, ellers får man permanent diff. API-klienten ligger i `internal/zabbix/` og skal redigeres direkte.
- Versjonsgating bruker konstanter (`zabbix.V62`, `V64`, `V70`, `V72`, `V74`) i `internal/zabbix/base.go`, kodet som `major*10000 + minor*100 + patch` (8.0 = `80000`). Ikke bruk bokstavelige tall.
- Dokumentasjon under `docs/` er generert (`make docs`). Ikke rediger for hånd.
- Verktøy som trengs: Go 1.25.13, Terraform 1.8.5, Docker Compose v2.

### Zabbix `action`-objektet (via elastic-infra sin Go-kilde)
Kilde: https://github.com/elastic-infra/terraform-provider-zabbix/blob/master/zabbix/resource_zabbix_action.go

- Hendelseskilder: `trigger`, `discovery`, `auto-registration`, `internal`.
- Betingelser: `host_group`, `host`, `trigger`, `trigger_name`, `trigger_severity`, `time_period`, `host_template`, `problem_is_suppressed`, `event_tag`, `event_tag_value`, m.fl.
- Operasjoner: `send_message`, `remote_command`, `add_host`, `link_to_template`, `add_to_host_group` m.fl. Gjenoppretting og oppdatering: `send_message`, `remote_command`, `notify_all_involved`.
- Meldingstekster på action-nivå virker ikke fra 5.0. Mal ligger på media type.
- Merk: dette er et eldre, ikke 8.0-testet skjema. Det er bare brukt som oversikt over objektets form.

### Ansible community.zabbix
Kilde: https://github.com/ansible-collections/community.zabbix (README, `main`).

- Moduler (fra listen): `zabbix_action`, `zabbix_authentication`, `zabbix_autoregister`, `zabbix_discovery_rule`, `zabbix_globalmacro`, `zabbix_group`, `zabbix_host`, `zabbix_hostmacro`, `zabbix_housekeeping`, `zabbix_maintenance`, `zabbix_map`, `zabbix_mediatype`, `zabbix_proxy`, `zabbix_script`, `zabbix_service`, `zabbix_template`, `zabbix_user`, `zabbix_usergroup`, `zabbix_valuemap`.
- Krever Ansible Core >= 2.16 og Python >= 3.9. Tilkobling via `httpapi`, med brukernavn/passord eller auth-nøkkel (token).
- Støtte: «Zabbix-versjoner med full offisiell støtte» (LTS), uten at 8.0 nevnes. Hvilke versjoner CI tester er ikke sjekket.

### Zabbix 8.0 (fra research 01)
- Dashboard-eksport og -import er innebygd.
- API-tilgang er avslått som standard i nye installasjoner og krever en rolle med API-tilgang.
- `auth`-felt i request-body avvises (vi så det med elastic-infra). Bearer-header må brukes.

## Ikke verifisert (sjekkes i steg 0)

- Tidslinje for `tpretz` v2.1, og om noen allerede jobber med `action`/`mediatype`/`usergroup`/`user` (issues og PR-er).
- Om `community.zabbix` fungerer mot 8.0 (modul-for-modul), og hvilke Zabbix-versjoner deres CI tester.
- Om `action.create`, `mediatype.create`, `usergroup.create` og `user.create` har endringer i 8.0 sammenlignet med 7.4.
- Hvor mye arbeid en ny ressurs krever i praksis i `tpretz` (vår anslått tid er en antakelse).
- Hvordan Zabbix 8.0 eksporterer og importerer globale dashboards via API (`configuration.export/import` dekker ikke globale dashboards, antatt).
- Hvordan vi fanger varsler lokalt (Mailpit eller webhook) uten å konfigurere ekte e-post.

## Konsekvenser for plan 02

- Besluttet 2026-12-17: Ansible (vei A) er ikke aktuell. JSON-RPC (vei B) brukes bare som sikkerhetsnett. Bidrag til `tpretz` (vei C) er hovedvei, med en pilot (`zabbix_usergroup`) som måler størrelsen før vi forplikter oss.
- Veien rundt `action` må testes mot 8.0, siden ingen er bekreftet.
- Fasiten for hvilke felt en fungerende kjede trenger lager vi selv i UI-et (steg 1), siden skjemaet fra elastic-infra er gammelt.
