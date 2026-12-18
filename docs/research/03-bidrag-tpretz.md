# Research 03: Hva kreves for å forke og bidra til `tpretz/zabbix` (inkludert 8.0)

Dato: 2026-12-17. Hører til [plans/02-iac.md](../../plans/02-iac.md), vei C. Ingen kodeendringer her.

Merking: **[V]** = lest i kilden. **[A]** = vår antakelse eller vurdering, ikke målt. Alle tidsanslag er [A] til pilot i plan 02 har målt noe.

Kilder (alle grenen `v2` i https://github.com/tpretz/terraform-provider-zabbix): `PLAN.md`, `CONTRIBUTING.md`, `DEVELOPMENT.md`, `TESTING.md`, `MAINTAINING.md`, `API-COVERAGE.md`, `internal/zabbix/host_group.go`, `provider/resource_hostgroup.go`, åpne issues/PR-er via GitHub API.

## 1. «Støtte for 8.0» og «nye ressurser» er to ulike jobber

Spørsmålet kan bety to ting, og de har helt ulik størrelse.

### 1a. Gjøre 8.0 til offisielt støttet versjon
- **[V]** 8.0 er «early warning», ikke release-blokkerende. Stacken bruker `ubuntu-trunk` (nightly), ikke en pinnet 8.0-tag. TESTING.md skrev at ingen `*8.0*`-tag fantes.
- **[V]** TESTING.md melder at alle 193 tester (158 akseptanse) er grønne mot 8.0-trunk, og sier selv at det er et øyeblikksbilde, ikke en garanti.
- **[V]** Oppskrift deres «on 8.0 GA»: pin begge 8.0-images til `ubuntu-8.0-<patch>` i `docker-compose.test.yml`, flytt `80` fra `VERSIONS` til `GATED` i `Makefile`, og fjern forbeholdene i dokumentasjonen.
- **[V]** PLAN.md sier at 8.0 skal bli release-blokkerende ved GA (planlagt Q3 2026).
- **[V]** Versjonskonstantene i `internal/zabbix/base.go` er `V62`, `V64`, `V70`, `V72`, `V74`. Det finnes ingen `V80`. Kodes som `major*10000 + minor*100 + patch` (8.0 = `80000`).
- **Vår egen observasjon [V]:** 8.0-tag finnes nå på Docker Hub (`alpine-8.0-latest`, `8.0-ubuntu-latest`). Nøyaktig `ubuntu-8.0-<patch>`-tag er ikke sjekket.
- **Dermed [A]:** selve «8.0-støtten» er trolig liten: pinne tag, flytte 80 til GATED, legge til `V80`-konstant hvis noe må gates, og kjøre `make test80` mot en GA-image for å bekrefte at grønt holder. Ukjent: om GA skiller seg fra trunk.

### 1b. Nye ressurser (varslingskjeden, og evt. 8.0-nyheter)
- **[V]** Kjeden er `usergroup`, `mediatype`, `user`, `action` (v2.1-målet i API-COVERAGE.md). `role` finnes også som Tier 1.
- **[V]** 8.0-nye objekter (`apmtrace`, `apmspan`, `apmmetric`, `apmlog`, `ceprule`) dekkes ikke og står ikke i deres baseline (baseline er 7.4 API-referansen med 59 objekter). De ville måtte gates med en ny `V80` og testes bare på 8.0.
- Det er denne jobben som er stor.

## 2. Hva en ny ressurs må inneholde (deres «ferdig-definisjon»)

**[V]** PLAN.md definerer ni steg per ressurs, `S1`–`S9`:

| | Steg |
|---|---|
| S1 | Klientstruct og CRUD i `internal/zabbix/<obj>.go` (JSON-tagger, `Get/Create/Update/Delete` rundt `CallWithErrorParse`) |
| S2 | Versjonsgating med navngitte konstanter |
| S3 | Ressursskjema i `provider/resource_<obj>.go`, med `Description` på hvert felt og `ValidateFunc` |
| S4 | CRUD-funksjoner, `ImportStatePassthrough`, registrering i `provider.go` |
| S5 | Data source, der oppslag på navn gir mening |
| S6 | Akseptansetest: create, update, re-read, `ImportStateVerify`, `SkipFunc` for versjonsbundet oppførsel |
| S7 | Sweeper (`resource.AddTestSweepers`) |
| S8 | Dokumentasjon og eksempel (`templates/`, `examples/`, generert med `make docs`) |
| S9 | Kjører med bare påkrevde felt, og alle valgfrie felt kan settes og fjernes igjen |

I tillegg gjelder (alle **[V]**):
- **U1–U4:** hvert felt kan endres på en eksisterende ressurs som oppdatering, ikke erstatning. Create-only-felt er `ForceNew`, og ingen andre er det.
- **R1–R2:** fjernes en linje fra konfigurasjonen, går feltet tilbake til default (R1), eller det er en dokumentert beslutning at det ikke kan fjernes (R2, for `Optional + Computed`).
- **C1–C7:** for hver samling (sett, blokker): ingen, én, mange, omordnet, endre én av mange, fjern én og så alle, import i full størrelse. Tester med bare ett element regnes som utilstrekkelig.
- **E1–E6:** feilsituasjoner (nevnt, ikke lest i detalj).
- Anslag i PLAN.md: ca. 7 deloppgaver per ressurs (35 ressurser, ca. 250 deloppgaver). Versjonsbundne ressurser koster ca. 1,5 ganger mer.

## 3. Kodemønsteret

- **[V]** Enkleste malen er hostgroup: klienten (`internal/zabbix/host_group.go`) er ca. 120 linjer rundt `hostgroup.get/create/update/delete`, og ressursen (`provider/resource_hostgroup.go`) er ca. 140 linjer med skjema, CRUD og data source. Skjemaet har ett felt (`name`).
- **[V]** Item-ressurser bruker en annen mekanisme (`mod`- og `read`-funksjoner i `resource_<type>_common.go`), men det gjelder ikke for en frittstående ressurs som action.
- **[V] Fellene i CONTRIBUTING.md** som treffer oss direkte:
  1. **Mod og read må være eksakte inverser.** Alt mod sender som read ikke gjenskaper gir permanent diff.
  2. **`omitempty`-fellen:** en `omitempty`-tagg på et felt brukeren skal kunne tømme gjør at tømmingen aldri sendes til serveren. Seks feil kom fra dette.
  3. **`TypeSet` må hashe alle brukerstyrte felt**, ellers forkastes endringer stille og planen blir tom (`hashElementExcept` i `provider/utils.go`).
  4. **`d.GetOk` regner `""` som «ikke satt»** og kan droppe feltet.
  5. **Én `zabbix.Item`-struct deles av flere typer** (gjelder item, ikke action).
- **[A]** `action` har nøstede blokker (betingelser, operasjoner, gjenoppretting og oppdatering, hver med undertyper), så fellene 2–4 treffer den hardt. `user` bærer passord som må være `Sensitive` og vil havne i Terraform-state. `mediatype` har ulike felt per type (e-post, skript, webhook med parametere).

## 4. Prosess og krav til et bidrag

Alle **[V]**:
- Alt skjer på grenen `v2`. `master` og `testenv` er frosne.
- **Én gjennomgått endring per commit.** To ting i ett commit er to commits. En feil funnet underveis er en separat endring.
- **Si hva som ble målt.** Commit-meldinger skal oppgi hva som ble kjørt mot hvilken Zabbix-versjon og hva som kom tilbake.
- Før push: `gofmt -l .` (ingen output), `make build vet test`, `make docs-check` ved skjemaendring, `make testacc` ved endring i provider- eller klientkode (krever Docker).
- `docs/` er generert. Ikke rediger for hånd.
- CI var deaktivert til v2.0.0 ble utgitt (MAINTAINING.md). Det er **[A]** at den er aktiv nå. Dependabot-PR-en (#58, 2026-12-14) tyder på at `v2` er standardgren.

## 5. Hva fork og lokal bygging krever

- **[V]** Verktøy: Go 1.25.13 (pinnet i `.tool-versions`), Terraform 1.8.5 til akseptansetester (vår lokale er 1.17.3, `TF_ACC_TERRAFORM_PATH` kan peke på en annen), Docker Compose v2. Python trengs ikke.
- **[V]** Testmiljø: `make testenv-up-80` og `make test-one TEST=... VER=80` kjører mot én 8.0-stack. Hver versjon har egen Postgres, server og web. Fire stacker samtidig er mye RAM.
- **[V]** **Portkonflikt:** 8.0-stacken deres bruker port **8080**, som er den samme som vår sandbox. Vi må stoppe sandboxen eller endre `ports:` og `ZBX_PORT_80` i `Makefile`.
- **[V]** Standard innlogging i deres stacker: `Admin` / `zabbix`.
- **[A]** For å bruke vår egen bygg i vår Terraform-kode: bygg binæren og bruk `dev_overrides` i `~/.terraformrc` for `tpretz/zabbix`. Med `dev_overrides` hoppes `terraform init` for den leverandøren over. Dette er vanlig Terraform-praksis, men ikke sjekket i deres dokumentasjon.
- **[A]** Hvis bidraget ikke blir slått sammen: vi kan holde en egen fork og bygge lokalt. Å publisere i Terraform Registry krever signering og goreleaser (RELEASING.md er ikke lest).

## 6. Status hos `tpretz` (åpne saker)

- **[V]** GitHub API 2026-12-17: åpen PR #58 (Dependabot, actions-oppdatering, 2026-12-14). PR #54 (macro type/description) er åpen, og tidligere funnet å være testet mot 8.0.
- **[V]** `tpretz` har ikke levert `action`/`mediatype`/`usergroup`/`user`. Ingen konkrete issues om dem er funnet i de 30 første.
- **[A]** Vi vet ikke hvor raskt maintainer svarer, og om en stor PR med mange nye ressurser blir godtatt. Det eneste vi kan gjøre er å åpne et issue først og avtale omfang.

## 7. Hypotetisk oppgaveliste for en fork

| # | Oppgave | Størrelse [A] | Avhengig av |
|---|---------|---------------|-------------|
| 1 | Fork, klon, sett opp Go og Terraform. `make build vet test` grønt på uendret fork | S | |
| 2 | `make testenv-up-80` (løs portkonflikt) og `make test80` for å få en baseline | S–M | 1 |
| 3 | Pinne 8.0 til en GA-tag, legge `80` i `GATED`, legge til `V80`-konstant ved behov | S | 2 |
| 4 | Pilot: `zabbix_usergroup` (S1–S9) | M | 2 |
| 5 | `zabbix_mediatype` (felt per type, meldingsmaler) | M–L | 4 |
| 6 | `zabbix_user` (passord som `Sensitive`, media-blokker) | M–L | 4, 5 |
| 7 | `zabbix_action` (betingelser, operasjoner, gjenoppretting, oppdatering) | L | 4, 5, 6 |
| 8 | Eksempler, dokumentasjon (`make docs`), CHANGELOG | S–M per ressurs | hver |
| 9 | PR (eller serie PR-er) med målt verifisering i commit-melding | S | hver |
| 10 | 8.0-nye objekter (`apm*`, `ceprule`) med `V80`-gating | L, ikke aktuelt nå | 3 |

S = timer, M = en halv til en hel dag, L = flere dager. Disse er grove skjønn, ikke målt. Pilotens målte tid (oppgave 4) er det som skal kalibrere resten.

## 8. Hva dette sier om gjennomførbarhet

- **8.0-støtten i seg selv er trolig lite arbeid** [A], fordi nightly allerede er grønn mot trunk [V].
- **Nye ressurser er den store jobben**, og `action` er den største enkeltoppgaven [A]. Deres kvalitetskrav (S1–S9, U, R, C, E) er høyt og er grunnen til at et «raskt bidrag» ikke finnes [V].
- **Fornuftig minimum innen innovasjonsdagen** [A]: oppgave 1, 2 og 4 (pilot), pluss et issue hos `tpretz` som avklarer omfang og viser fasit-JSON. Resten avhenger av pilotens tall.
- **Sikkerhetsnett:** direkte API (vei B) hvis piloten viser at C ikke rekkes.

## 9. Ikke verifisert

- Om GA-imaget for 8.0 oppfører seg likt som `ubuntu-trunk` (nøyaktig GA-tag, og om testene er grønne).
- Om noen jobber med `action` etc. utenfor repoet (grener, forks).
- Om maintainer godtar en stor serie PR-er, og forventet responstid.
- E1–E6-kravene i detalj, og hva RELEASING.md krever.
- Tidsbruk. Alle størrelser i punkt 7 er gjetninger inntil piloten er målt.
