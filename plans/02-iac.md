# Plan 02: Dekke det `tpretz` ikke støtter (varsling og mer)

- **Tester hypotese:** 1 (IaC), delen som plan 01 ikke fikk ja på: hele varslingskjeden som kode.
- **Del av:** [kjoreplan.md](../docs/kjoreplan.md), fase 2
- **Research:** [02-gap.md](../docs/research/02-gap.md), [03-bidrag-tpretz.md](../docs/research/03-bidrag-tpretz.md) (hva et bidrag krever) og [01-zabbix-8.md](../docs/research/01-zabbix-8.md)
- **Logg:** `logs/02-iac.md` (laget fra [_mal.md](../logs/_mal.md))
- **Forutsetning:** [plan 01](./01-provider.md) er ferdig. `tpretz` er valgt og sandboxen kjører.

## Bakgrunn: hva mangler og hvorfor spiller det noen rolle

Plan 01 viste at `tpretz` v2.0.0 fungerer og er idempotent mot Zabbix 8.0 for hostgroup, templategroup, template (med macro), item, host og trigger. Men en trigger gjør ingenting alene. I Zabbix skjer varsling slik:

```
trigger  ->  event  ->  action  ->  operation (send message)  ->  media type  ->  user (med media)  ->  mottaker
                                                  ^                     ^
                                           user group / user      e-post, Slack, webhook ...
```

Det betyr at en action er ubrukelig uten en media type, en bruker eller brukergruppe å sende til, og at media type må være aktivert. `tpretz` sin egen dokumentasjon sier det samme: på en standardinstallasjon følger det med 5 actions som alle er avslått og 40 media types hvor ingen er aktivert (målt av dem på 7.4, ikke av oss på 8.0). Uten disse kan vi lage perfekt overvåking som kode og likevel aldri bli varslet. Derfor regnes `action`, `mediatype`, `usergroup` og `user` som én enhet.

For å erstatte Grafana alerting (LGTM) må denne kjeden kunne eies som kode. Det er derfor dette er kritisk for exit-strategien.

## Hva `tpretz` ikke dekker (kilde: API-COVERAGE.md i repoet, v2-grenen)

Verifisert ved lesing, ikke ved egen kjøring, med mindre annet er oppgitt.

| Gruppe | Objekter | Betydning for oss |
|--------|----------|-------------------|
| **Varslingskjede (Tier 1)** | `action`, `mediatype`, `usergroup`, `user`, `role` | Nødvendig for varsling. Plan 02 hovedmål. `role` trengs også for API-bruker (vi opprettet den manuelt i UI-et). |
| Andre Tier 1 | `maintenance`, `valuemap`, `hostprototype`, `httptest`, `token`, `proxygroup` | Nyttig. `valuemap` og `hostprototype` trengs for realistiske templates og LLD. |
| Tier 2 | `script`, `service`, `sla`, `dashboard`, `templatedashboard`, `connector`, `regexp`, `correlation`, discovery | `dashboard` er viktigst for oss, siden Grafana-dashboards er det brukerne ser. |
| Tier 3 | `settings`, `housekeeping`, `authentication`, `userdirectory`, `mfa` | Globale innstillinger, interessant for hele-miljøet-som-kode, ikke kritisk. |
| APM | `apmtrace`, `apmspan`, `apmmetric`, `apmlog`, `ceprule` | Ikke i `tpretz` i det hele tatt (nytt i 8.0). Behandles i plan 04. |
| Item-typer | database monitor, SSH, Telnet, JMX, IPMI m.fl. (7 av 17 typer mangler) | Kan bli relevant for databaser, men ikke nå. |

Fra `tpretz` sin PLAN.md er `action`, `mediatype`, `usergroup` og `user` det som kalles v2.1-målet. Vi har ikke lest tidslinjen, så vi vet ikke når de selv planlegger å levere. Det må sjekkes i steg 0 før vi bygger noe selv.

## Valg av vei (besluttet 2026-12-17)

- **Vei A (Ansible) er ikke aktuell.** Gir et ekstra verktøy og ingen Terraform-state, og 8.0-støtten er uverifisert. Fjernet fra planen.
- **Vei B (direkte JSON-RPC) beholdes bare som sikkerhetsnett og fasit.** Den gir vedlikehold og eget oppsett, så den bygges kun i minimal form hvis C stopper opp.
- **Vei C (bidra til `tpretz`) er hovedveien.** Den passer målet vårt best (én Terraform-flyt, state og drift-visning), men er ukjent terreng. Størrelsen er derfor ikke estimert på forhånd. Steg 4 måler den med et lite pilotsteg før vi forplikter oss.

| | Vei B: direkte API | Vei C: bidra til `tpretz` |
|---|---|---|
| Hva | `curl` mot `api_jsonrpc.php`, evt. `terraform_data` + `local-exec` | Legge til ressurser i Go-koden på `v2`-grenen |
| Idempotens | Må bygges selv, skjør | Ja, hvis mønsteret følges |
| State | Ingen | Terraform-state og drift-visning |
| Innsats | Lav å starte, høy vedlikeholdskost | Høy og uviss, men varig verdi |
| Rolle | Sikkerhetsnett og fasit | Hovedvei |

## Hva `action` krever i Zabbix (faktagrunnlag for begge veier)

Fra `elastic-infra` sin Go-kilde (verifisert lesing), som viser hvordan API-objektet er bygget opp. Samme API ligger bak alle veier:

- **Hendelseskilde** (`event_source`): `trigger`, `discovery`, `auto-registration`, `internal`.
- **Betingelser** (`condition`): bl.a. `host_group`, `host`, `trigger_name`, `trigger_severity`, `event_tag`, `event_tag_value`, `problem_is_suppressed`.
- **Operasjoner** (`operation`): `send_message` (til bruker eller brukergruppe, via media type), `remote_command`, samt host-operasjoner (legg til gruppe, link template osv.).
- **Gjenoppretting og oppdatering** (`recovery_operation`, `update_operation`): `send_message`, `notify_all_involved`.
- Fra Zabbix 5.0 og senere bruker meldingstekst standardmal fra media type, ikke egne felt på action.

## Steg

### 0. Research (ca. 30 min, ingen kode)
1. Les `tpretz` sin `PLAN.md` (v2.1-avsnittet), `CONTRIBUTING.md`, `DEVELOPMENT.md`, `TESTING.md`, og se om noen allerede har en åpen PR eller issue for `action`/`mediatype`/`usergroup`/`user`. Hvis ja, kontakt dem før vi bygger.
2. Finn den minste eksisterende ressursen i `provider/` (f.eks. `hostgroup` eller `proxy`) og les den og tilhørende fil i `internal/zabbix/` fra ende til annen. Den er malen.
3. Les Zabbix 8.0 API-referansen for `usergroup.create`, `mediatype.create`, `action.create`, `user.create` og se om noe er endret fra 7.4.
4. Skriv funnene i `docs/research/02-gap.md`, adskilt som verifisert / ikke verifisert.

### 1. Manuell referanse (teamet, ca. 30 min)
Lag varslingskjeden for hånd i web-UI-et én gang, så vi vet nøyaktig hva som trengs og kan sammenligne:
1. Opprett en brukergruppe `innovasjonsdag-varsling` og en bruker med en media (f.eks. e-post).
2. Aktiver (eller opprett) en media type. For lokal test holder en webhook eller en enkel e-post mot en lokal test-SMTP (valgfritt tillegg til compose, f.eks. Mailpit).
3. Opprett en action: Alerts → Actions → Trigger actions. Betingelse: hostgruppe `Innovasjonsdag/App`. Operasjon: send melding til brukergruppen.
4. Fremprovoser trigger (senk terskel via `-var load_threshold=0`) og bekreft at meldingen kommer frem.
5. Eksporter via API (`usergroup.get`, `mediatype.get`, `action.get`) og lagre JSON-ene i loggen (uten hemmeligheter). De er fasit for feltene og brukes til å teste ressursene vi bygger.

### 2. Pilot for vei C: `zabbix_usergroup` (tidsboks 2 timer)
Hensikten er å **måle** størrelsen, ikke å levere alt. `usergroup` er valgt fordi den er enklest av kjeden (få felt, ingen avhengigheter til media type).
1. Fork `tpretz/terraform-provider-zabbix` og arbeid på grenen `v2`. Sett opp verktøy som i `DEVELOPMENT.md` (Go, Terraform, Docker).
2. Verifiser at `make build vet test` går grønt på en uendret fork før vi endrer noe.
3. Implementer `zabbix_usergroup` etter malen fra steg 0: klientfil i `internal/zabbix/`, ressursfil i `provider/`, registrering i `provider/provider.go`, eksempel og dokumentasjon (`make docs`).
4. Bruk lokal build via `dev_overrides` i `~/.terraformrc` slik at `providers/tpretz/` bruker vår binær, og kjør `apply`, `plan` (No changes), endring og `destroy` mot vår 8.0-sandbox.
5. Noter i loggen: faktisk tid brukt, antall filer og linjer, hva som overrasket, og hva som blokkerte.

### 3. Estimat og go/no-go (10 min)
Bruk pilotens faktiske tall til å anslå `mediatype` og `action`. Forvent at `action` er størst (betingelser, operasjoner og gjenoppretting er nøstede blokker).
- **Go:** pilot ferdig innen tidsboksen og estimatet for resten ryddet inn i tiden vi har igjen. Fortsett til steg 4a.
- **No-go:** pilot sprengte tidsboksen eller estimatet er for stort. Gå til steg 4b.

### 4a. Fullfør vei C (valgt 2026-12-17, tynn kjede først)
Innovasjonsdagen varer i dag og i morgen, og en demo av varslingskjeden er sluttpunktet i morgen formiddag. Ja-testen er at kjeden virker ende til ende og er idempotent, ikke at hver ressurs er komplett. Derfor bygges en **tynn gjennomgående kjede** først, og ressursene utvides etterpå. Hver ressurs er én commit i forken og følger mønsteret fra `zabbix_usergroup`: klient i `internal/zabbix/`, ressursfil, akseptansetest mot 8.0, registrering i dekningstestene, eksempel og `make docs`.

| Fase | Når | Innhold | Ferdig når |
|------|-----|---------|------------|
| A: tynn kjede | I dag og i morgen tidlig | `zabbix_mediatype` (kun e-post mot Mailpit), `zabbix_user` (brukernavn, rolle, brukergruppe, én e-post-media, passord fra variabel), `zabbix_action` (trigger, betingelse host/hostgruppe, `send_message` til brukergruppe, recovery `notify_all_involved`) | Hver ressurs: akseptansetest grønn på 8.0 og `plan` = No changes |
| B: test og demo | I morgen formiddag | Hele kjeden som kode i `providers/`, trigger fyrer, mail i Mailpit, ny `plan` = No changes. Kommenter i issue #27 hos `tpretz` | Ja-testen i dette dokumentet |
| C: utvid | Etter innovasjonsdagene | Webhook og andre mediatyper, flere betingelser og operasjoner, `remote_command`, `users` på usergroup, import, gating mot 6.0/7.0/7.4, PR hos `tpretz` | Egen plan |

**Oppgaver i fase A** (kjeden speiler den manuelle: Email-mediatype mot Mailpit, brukergruppe, bruker med media, action på host):

| # | Oppgave | Ferdig når | Status |
|---|---------|------------|--------|
| A1 | `zabbix_usergroup` | Akseptansetest grønn, `apply`/`plan`/`destroy` manuelt OK | Ferdig |
| A2 | `zabbix_mediatype` (e-post): `name`, `enabled`, `smtp_server`, `smtp_port`, `smtp_helo`, `smtp_email`, `smtp_security`. Ny media type, ikke endring av innebygde Email | Enhetstester grønne, `TestAccResourceMediatype` grønn, docs og eksempel | Akseptansetest grønn (14:10), gjenstår `make docs` |
| A3 | `zabbix_user`: `username`, `roleid`, `usrgrps`, `medias` (mediatypeid, sendto, severity, period), passord fra variabel (skrive-bare) | Samme. Må kunne referere `zabbix_usergroup.id` og `zabbix_mediatype.id` | Akseptansetest grønn (14:18), gjenstår `make docs` | 
| A4 | `zabbix_action`: trigger-hendelser, betingelse host (id fra `zabbix_host`) og hostgruppe, `send_message` til brukergruppe via media type, recovery `notify_all_involved` | Samme. Fasit: action «varsle test» (`actionid` 8) | Akseptansetest grønn (14:31, 4,5 s), gjenstår `make docs` på nytt |

Rekkefølgen følger avhengighetene: usergroup og mediatype først, så user, så action. Etter A4: `providers/tpretz/` får `usergroup`, `mediatype`, `user` og `action` som kode, og fase B kjører kjeden.

**Bevisst utelatt i fase A og B:** webhook og OAuth, andre mediatyper, `remote_command` og host-operasjoner, medlemskap på usergroup, `templategroup_rights`, gating mot eldre Zabbix-versjoner og selve PR-en. Alt dette føres som gap i loggen slik at fase C ikke glemmes. En tynn `action` dekker ikke alt en ekte migrering fra Grafana trenger.

**Beholdes i alle faser:** akseptansetest per ressurs (dekningstestene krever det), `plan` = No changes, og docs/eksempel via `make docs`.

Etter hver ressurs: kjør `TF_ACC= go test ./provider/` og akseptansetesten for ressursen, før logg og go/no-go. Konflikter mot upstream er sjekket 2026-12-17: ingen åpne PR-er eller issues for våre ressurser utover issue #27 om action (2022).

### 4b. Fallback: vei B (minimal)
1. Jeg skriver `providers/api-fallback/` med JSON-kropper og et skript som kaller `usergroup.create`, `mediatype.create`, `user.create` og `action.create` med Bearer-token.
2. Teamet kjører skriptet to ganger og noterer hva som skjer andre gang (feiler det på duplikat?). Det er idempotensfunnet.
3. Dokumenter vedlikeholdskostnaden (hva må endres når Zabbix eller skjemaet endres).
4. Åpne uansett et issue hos `tpretz` med fasit-JSON fra steg 1 og det vi lærte i pilot.

### 5. Dashboard (hvis tid)
`dashboard` finnes ikke i `tpretz`. Test:
1. Eksporter et dashboard fra UI-et (Zabbix 8.0 har innebygd dashboard-eksport/import) og importer det via API-et. Gir dashboards som kode uten egen ressurs.
2. Noter forskjellen mot Grafana (der dashboards som kode er modent).

### 6. Beslutning
Fyll ut tabellen under og velg vei per mangel.

| Mangel | Vei B (API) | Vei C (bidrag) | Valgt |
|--------|-------------|----------------|-------|
| usergroup | ? | ? | |
| mediatype | ? | ? | |
| user | ? | ? | |
| action | ? | ? | |
| dashboard | ? | ? | |

## Ferdig-kriterier og ja/nei-test

- **Ja:** hele kjeden (brukergruppe, media type, bruker, action) opprettes av kode mot Zabbix 8.0, en trigger fyrer og gir et varsel som ender hos mottaker, **og** en ny kjøring gir ingen endringer (idempotent). Minst én vei må klare dette.
- **Nei:** ingen vei klarer kjeden uten manuelle UI-steg. Da dokumenteres hvilke steg som ikke lot seg automatisere, og det blir en svakhet i exit-strategien.
- Delresultat for vei C: pilot ferdig med målt tid, og PR eller issue opprettet hos `tpretz` med lenke i loggen.

## Leveranser

- `docs/research/02-gap.md` med verifisert og ikke verifisert.
- Ferdig logg `logs/02-iac.md`, inkludert pilotens målte tid og estimatet for resten.
- Fasit-JSON fra steg 1 i loggen (uten hemmeligheter).
- Lenke til fork og evt. PR, og kode under `providers/api-fallback/` hvis vi falt tilbake.
- Utfylt beslutningstabell, og oppdatert resultattabell i [hypotese.md](../docs/hypotese.md).

## Risiko

- Vei C er ukjent terreng. Pilotens eneste jobb er å redusere usikkerheten tidlig, før vi lover noe.
- `tpretz` kan allerede ha noen som jobber med samme ressurs, eller kan avvise PR-en. Sjekkes i steg 0.
- Go, verktøy og Docker-stakker må på plass lokalt før piloten. Det er en del av tidsboksen.
- Vei B gir vedlikehold og er ikke idempotent uten egen logikk. Brukes bare som sikkerhetsnett.
- Varsling krever en mottaker lokalt (SMTP/webhook). Uten den kan vi bare verifisere at actionen opprettes og at en `alert` registreres i Zabbix (Reports → Action log), ikke at meldingen leveres.
- Passord og tokens skal ikke ligge i kode eller logger (se AGENTS.md).
