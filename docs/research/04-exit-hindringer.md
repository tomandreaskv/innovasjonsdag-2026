# Research 04: Hva stopper exit-strategien fra Grafana/LGTM til Zabbix?

Dato: 2026-12-17. Gjelder hovedspørsmålet i [hypotese.md](../hypotese.md): kan Zabbix være en exit-strategi hvis vi vil bort fra Grafana-stacken? Ingen kodeendringer her.

Merking: **[V]** = lest i dokumentasjon eller kilde, eller observert i vår egen testing. **[A]** = vår vurdering eller kjent generell kunnskap som vi ikke har sjekket mot kilde i dette prosjektet. **[?]** = ukjent, må undersøkes.

## 0. Kort oppsummering

- Spørsmålet er større enn «kan vi sette opp Zabbix som kode». LGTM-stacken er fire systemer (Loki, Grafana, Tempo, Mimir) med ulike jobber. Zabbix er ett system som er bygget rundt en annen modell: det samler selv inn data, lagrer dem i sin egen database, og evaluerer triggere mot dem.
- Vi har så langt bare undersøkt IaC-delen (hypotese 1). Det som stopper oss der er **[V]** at det ikke finnes noen offisiell Terraform-provider, at community-leverandøren `tpretz` fungerer mot 8.0 men mangler hele varslingskjeden, og at `elastic-infra` ikke fungerer mot 8.0.
- De største hindringene for en fullstendig exit ligger sannsynligvis utenfor IaC: **datamodellen** (metrikker, logger og traces må inn i Zabbix) og **alert-reglene** (PromQL/LogQL kan ikke flyttes uten omskriving). Dette er **[A]** og er ikke testet av oss.
- Realistisk utfall [A]: Zabbix kan dekke deler (infrastruktur- og host-overvåking, Kubernetes via template, kanskje APM), men en komplett erstatning av LGTM er ikke dokumentert. Konklusjonen i plan 05 bør formuleres som «hva dekker Zabbix og hva dekker det ikke», ikke som ja/nei på hele exit.

## 1. Hva Grafana alerting består av, og hva som tilsvarer i Zabbix

Grafana alerting (unified alerting) består av disse delene **[A]**:

| Grafana alerting | Hva det gjør | Zabbix-tilsvarende | Status hos oss |
|---|---|---|---|
| **Alert rule** (med spørring mot en datasource, f.eks. PromQL mot Mimir eller LogQL mot Loki, og en terskel) | Evaluerer en spørring periodisk | **Trigger** (uttrykk over items som Zabbix selv har lagret) | Trigger som kode **[V]** fungerer via `tpretz` |
| **Contact point** (e-post, Slack, webhook, PagerDuty m.fl.) | Hvor varsler sendes | **Media type** + brukerens **media** | Mangler i `tpretz` **[V]** |
| **Notification policy** (rutingtre med labels og matchere, grupperings- og repeteringsintervaller) | Hvem får hva, og når | **Action** med betingelser (hostgruppe, tagger, alvorlighet) og operasjoner, med eskalering | Mangler i `tpretz` **[V]** |
| **Mute timing / silences** | Demper varsler i perioder | **Maintenance** og problem-suppress | `maintenance` mangler i `tpretz` **[V]** |
| **Notification templates** | Meldingstekst | Meldingsmaler på media type | Mangler i `tpretz` **[V]** |
| **Alert state history** | Når regler fyrte | Problems, events, Action log | Innebygd, ikke testet av oss |
| **Brukere, team og rettigheter** | Hvem eier hva | **User**, **user group**, **role**, rettigheter per hostgruppe | `user`, `usergroup`, `role` mangler i `tpretz` **[V]** |

### Konsekvens
Selve «varsle noen» som kode, den kjeden jeg kalte varslingskjeden i [research 02](./02-gap.md), er det **første** konkrete gapet **[V]**. Det er ikke det eneste, og det er ikke det vanskeligste.

### Det vanskeligste: modellforskjellen **[A]**
- En Grafana-regel kan spørre **hva som helst** i en datasource. Mimir har allerede alle metrikker fra clusteret, og en regel som `rate(http_requests_total{status=~"5.."}[5m]) / rate(http_requests_total[5m]) > 0.05` kjører rett mot den.
- En Zabbix-trigger kan bare uttrykke seg om **items som er samlet inn av Zabbix selv**. For å flytte en regel må dataene først inn i Zabbix. Reglene finnes ikke «gratis».
- PromQL og LogQL har ingen oversetter til Zabbix-triggeruttrykk. Hver regel må skrives om for hånd, og noen vil ikke la seg uttrykke. Hvis dere har mange alarmer fra `kube-prometheus-stack`-lignende regelsett, er det mange regler **[?]**.
- Zabbix har Prometheus-mønsterbehandling i forbehandling av items (kan lese Prometheus-format fra et endepunkt) **[A, ikke sjekket]**. Det kan gi et vei inn, men det er ikke det samme som å ha alle label-kombinasjoner tilgjengelig for spørring.

## 2. De fire stackdelene og hvor Zabbix står

| LGTM-del | Jobb | Zabbix-tilsvarende | Hva vi vet | Hindring for exit |
|---|---|---|---|---|
| **Mimir** (metrikker) | Langtidslagring og PromQL-spørring av Prometheus-metrikker, ofte med mange labels | Items i Zabbix-databasen, med trender og historikk | **[V]** Kubernetes dekkes av templaten *Kubernetes Cluster by HTTP* (research 01). **[A]** Zabbix har ingen PromQL, ingen remote-write-mottaker, og er ikke laget for høy kardinalitet | Datamodell og spørrespråk. Må samle inn på nytt eller proxye. Hypotese 3 tester dette for våre vanligste alarmer |
| **Loki** (logger) | Logg-aggregering og LogQL-søk | Logg-items (agent leser filer) og trigger på mønster | **[V]** `apmlog` finnes som API-objekt i 8.0, men modenhet er ukjent. **[A]** Zabbix er ikke en loggsøkemotor | Mest sannsynlig det største gapet for en fullstendig exit. **[?]** Ikke undersøkt av oss |
| **Tempo** (traces) | Lagring og søk av distribuerte traces, ofte med TraceQL og kobling til logger og metrikker | **APM** i 8.0, basert på OpenTelemetry. Proxy tar imot OTLP/gRPC, data havner i ClickHouse | **[V]** Dette er helt nytt i 8.0, med APM-meny, *Telemetry query*-item og objektene `apmtrace`, `apmspan`, `apmmetric`, `apmlog`, `ceprule` (what's new 8.0). **[?]** Modenhet, ytelse og funksjonsbredde mot Tempo er ukjent | Ny og uprøvd. Plan 04 tester om traces vises. Ikke testet av oss ennå |
| **Grafana** (dashboards, alerting, utforsking) | Visualisering på tvers av datakilder, utforsking, alerting | Innebygde dashboards, kart, grafer, problemvisning | **[V]** Dashboard-eksport og -import er innebygd i 8.0. **[V]** `dashboard` finnes ikke i `tpretz` | Se avsnitt 3 og 4 |

### Kobling på tvers (korrelasjon) **[A]**
En stor del av verdien i LGTM er at man hopper fra metrikk til logg til trace med felles labels og exemplars. I Zabbix lever de som separate funksjoner uten samme kobling. Det er ikke testet av oss, og er en reell hindring hvis teamene bruker slik korrelasjon mye.

## 3. Dashboards

- **[V]** I Grafana er dashboards-som-kode modent (JSON, provisjonering, Terraform). I Zabbix finnes dashboard-eksport/import innebygd i 8.0, men **ikke** som ressurs i `tpretz`.
- **[A]** Grafana-dashboards kan ikke konverteres til Zabbix. Alle paneler som bruker PromQL/LogQL må bygges på nytt mot Zabbix-items, og panelkatalogen er ulik.
- **[A]** Det finnes en Zabbix-datakilde-plugin for Grafana. Å bruke den er en **hybrid**, ikke en exit: Grafana beholdes. Det er verdt å nevne som alternativ, men det oppfyller ikke «bort fra Grafana».
- Plan 02, steg 5, tester om dashboard kan eksporteres og importeres via API som kode.

## 4. IaC og verktøy (det vi faktisk har testet)

| Funn | Kilde |
|---|---|
| Det finnes **ingen offisiell** Terraform-provider for Zabbix. 18 community-leverandører i registeret, og de fleste er forlatt. Grafana har en offisiell provider **[A]** | **[V]** research 01 |
| `tpretz/zabbix` v2.0.0 fungerer mot vår Zabbix 8.0: hostgroup, templategroup, template (med macro), item, host og trigger. `plan` etter `apply` er tom, og endring gir bare forventet diff | **[V]** egen testing, plan 01 |
| `tpretz` mangler `action`, `mediatype`, `usergroup`, `user`, `role`, `maintenance`, `valuemap`, `hostprototype`, `dashboard`, `service`, `sla` m.fl. | **[V]** API-COVERAGE.md |
| `elastic-infra/zabbix` fungerer ikke mot 8.0 (`auth`-parameter avvist) | **[V]** egen testing, plan 01 |
| 8.0 er «early warning» hos `tpretz`, ikke release-blokkerende | **[V]** TESTING.md |
| Zabbix 8.0 skrudde av API-tilgang som standard, og fjernet flere massupdate- og hostinterface-metoder | **[V]** research 01 |
| Bus factor: `tpretz` ser ut til å ha én hovedvedlikeholder og få bidragsytere (34 stjerner, 46 forks) | **[V]** GitHub-siden (tall), **[A]** tolkningen |

Konsekvens for exit: å eie Zabbix-konfigurasjon som kode er mulig for hosts, templates og triggere i dag, men ikke for varsling, rettigheter og dashboards uten bidrag, fallback via direkte API, eller nytt arbeid. Dette er IaC-modenhet, ikke et prinsipielt hinder **[A]**.

## 5. Organisatoriske og operative hindringer **[A]**

- **Eierskap og kompetanse:** teamet eier LGTM. Zabbix i bedriften er satt opp tradisjonelt og drives trolig av andre. Hvem eier og drifter en Zabbix som bærer produksjonsvarsling? **[?]**
- **Flerbrukerisolasjon:** Mimir og Grafana har tenants og organisasjoner. Zabbix løser det med hostgrupper og rettigheter. Om det passer vår bruk er **[?]**.
- **Skalering:** hvor mange tidsserier og hvilken skrivelast LGTM tar i dag, og hva Zabbix (Postgres/TimescaleDB, ClickHouse for APM) tåler **[?]**.
- **Utvikleropplevelse:** utviklere som skriver PromQL og lager egne dashboards må lære Zabbix sin modell. Kostnaden ved omskolering er ikke lett å måle.
- **Overgangsløp:** i praksis må det gå en periode med begge systemene i parallell. Planen for overgangen er ikke skrevet **[?]**.
- **Kjøremiljø:** hvordan Zabbix (server, proxy, web, ClickHouse for APM) deployes i Kubernetes og oppgraderes i drift er ikke utredet **[?]**.

## 6. Hva våre hypoteser kan og ikke kan si

| Hypotese | Tester | Dekker ikke |
|---|---|---|
| 1. IaC | At Zabbix-konfigurasjon kan rulles ut deklarativt og er idempotent | Selve innholdet (alle alarmer, dashboards), og varsling (delvis åpent, plan 02) |
| 3. Kubernetes | At Zabbix overvåker Kubernetes like godt som i dag for våre vanligste alarmer | Metrikk-dybde, kardinalitet, historikk over tid |
| APM (tertiær) | At traces fra en OpenTelemetry-app vises i Zabbix 8.0 | Ytelse, søk, TraceQL-ekvivalent, korrelasjon |
| (ingen) | | **Logger (Loki)**. **Migrering av eksisterende alarmer.** **Dashboards-paritet.** **Skala og drift.** |

### Anbefalte tillegg for å svare på exit-spørsmålet **[A]**
1. **Alarmmigrering:** velg 5 reelle produksjonsalarmer (finnes allerede som åpent spørsmål i `hypotese.md`), og gjenskap dem i Zabbix inkludert varsling. Mål hva som lot seg uttrykke og hva som måtte endres. Dette er den mest direkte testen av om Grafana alerting kan erstattes.
2. **Logger:** en liten test av om Zabbix kan dekke 1–2 av våre vanligste logg-baserte varsler, eller en bevisst avgrensning om at logger ikke inngår.
3. **Dashboards:** gjenskap ett typisk dashboard (f.eks. cluster-oversikt) og vurder forskjellen.
4. **Oppsummering (plan 05):** tabell «dekker / dekker delvis / dekker ikke» per LGTM-del.

## 7. Prioritert liste: hva stopper exit, mest alvorlig først **[A]**

| # | Hindring | Alvorlighet | Kan vi gjøre noe i innovasjonsdagen? |
|---|----------|-------------|--------------------------------------|
| 1 | Datamodell: alarmer og dashboards må bygges om, og data må inn i Zabbix. Ingen PromQL/LogQL | Høy | Delvis: alarmmigrering på 5 alarmer og Kubernetes-test |
| 2 | Logger (Loki) har ikke noe tydelig Zabbix-tilsvarende | Høy | Kun avgrense og dokumentere |
| 3 | Traces (Tempo): APM er helt nytt i 8.0 og uprøvd | Middels til høy | Plan 04, hvis tid |
| 4 | Varsling som kode mangler i `tpretz` | Middels (kan løses) | Ja: plan 02 (pilot, evt. bidrag, fallback via API) |
| 5 | Dashboards som kode mangler i `tpretz` | Middels | Delvis: eksport/import via API |
| 6 | IaC-økosystemet er skjørt: ingen offisiell provider, én vedlikeholder | Middels | Dokumentere som risiko |
| 7 | Organisatorisk: eierskap, kompetanse, overgangsløp, skala | Ukjent | Nei, men bør nevnes i konklusjonen |

## 8. Ikke verifisert (må sjekkes før noen konklusjon)

- Hvor mange og hva slags alarmregler dere har i Grafana i dag, og hvor mye som er PromQL mot Mimir, LogQL mot Loki, eller Grafana-managed.
- Om Zabbix 8.0 kan lese Prometheus-endepunkter og eksponere label-baserte data på en måte som er brukbar.
- Hva Zabbix 8.0 APM faktisk kan (søk, korrelasjon med logger og metrikker, ytelse).
- Hva Zabbix kan gjøre med logger i Kubernetes-sammenheng.
- Skala og drift av Zabbix i vårt miljø.
- Zabbix-lisens og leverandørstøtte for vårt bruk.
