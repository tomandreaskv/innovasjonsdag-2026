# Plan 01: Evaluere Terraform-providere mot Zabbix 8.0

- **Tester hypotese:** 1 (IaC). Dette er en forutsetning for å kunne teste den.
- **Del av:** [kjoreplan.md](../docs/kjoreplan.md), fase 1
- **Research:** [01-zabbix-8.md](../docs/research/01-zabbix-8.md)
- **Logg:** `logs/01-provider.md` (lages fra [_mal.md](../logs/_mal.md))
- **Kandidater:** `tpretz/zabbix` og `elastic-infra/zabbix`

## Spørsmål vi skal besvare

1. Fungerer provideren mot Zabbix 8.0 (autentisering, opprettelse og lesing av ressurser)?
2. Dekker den ressursene vi trenger: hostgrupper, template, host, trigger, action (varsling)?
3. Er den idempotent (ny `plan` etter `apply` viser ingen endringer)?
4. Hva mangler for nyere features (dashboards, APM, CEP), og hva må til for å bidra?

## Forutsetninger

- Docker, Terraform (eller OpenTofu) og Git installert.
- Rolle for Terraform-bruker med API-tilgang (API er av som standard i 8.0).

## Steg

### A. Research på kode (ca. 1 time, ingen oppsett)

For begge providere, i GitHub-repoet:
1. Les `go.mod` og hvilken Zabbix-API-klient som brukes, og søk etter bruk av `hostinterface.create/update/delete`, `*.massupdate`. Disse er fjernet i 8.0.
2. Les listen over ressurser (README/docs) og lag en tabell.
3. Se på åpne issues og PR-er som nevner `7.`, `8.` eller `version`.
4. Noter siste release og dato.

Ferdig når: tabell for begge providere er skrevet inn i `docs/research/01-zabbix-8.md`.

### B. Sandbox (ca. 1 time)

1. Lag `envs/local/docker-compose.yml` med Zabbix 8.0 (server, web, Postgres, agent2).
2. Verifiser at web svarer og at API svarer (`apiinfo.version` skal returnere 8.0.x).
3. Lag en rolle og API-bruker (eller token) med API-tilgang. Lagres aldri i git.

Ferdig når: `apiinfo.version` returnerer 8.0.x og innlogging fungerer.

### C. Fungerer provideren? (ca. 1 time per provider)

For hver provider, i egen mappe (`providers/tpretz`, `providers/elastic-infra`):
1. `terraform init` med pinnet versjon.
2. Konfigurer to hostgrupper, ett template, to hosts, én trigger og én action.
3. `terraform apply`, noter feil og hvilke API-kall som feiler.
4. Kjør `terraform plan` på nytt. Forvent ingen endringer.
5. Endre én verdi, `apply`, og verifiser i UI.

Ferdig når: for hver provider er resultatet notert som *fungerer*, *fungerer delvis* (hva feiler) eller *fungerer ikke*.

### D. Beslutning (ca. 30 minutter)

1. Fyll ut sammenligningstabell (se under).
2. Velg provider til fase 2, eller bestem fallback (Ansible / API-kall).
3. Hvis begge feiler på noe lite (f.eks. fjernede API-metoder): vurder en PR som bidrag. Tidsboks 1 time, ellers dokumenter og gå videre.

## Sammenligning (fylles ut)

| Kriterium | tpretz | elastic-infra |
|-----------|--------|---------------|
| Siste release / commit | v2.0.0 (2026-08-27) / 2026-09-02 | v1.2.1 (2026-11-06) / 2026-11-06 |
| Bruker fjernede 8.0-API-metoder | Nei (ikke observert) | Ja: sender `auth` i JSON-body, avvist av 8.0 |
| Hostgruppe | OK (+ templategroup) | Feiler (auth) |
| Template | OK (med macro) | Ikke testet |
| Host | OK | Ikke testet |
| Trigger | OK (ny syntaks) | Ikke testet |
| Action | Finnes ikke | Finnes, men ikke testbar mot 8.0 |
| Dashboard | Finnes ikke | Finnes ikke |
| Idempotent | Ja (`plan` etter `apply` og etter endring: No changes) | Ikke testet |
| Fungerer mot 8.0 | Ja (4 av 5 ressurstyper) | Nei |

## Ja/nei-test

- **Ja:** minst én provider oppretter alle fem ressurstyper mot Zabbix 8.0, og `plan` etter `apply` viser ingen endringer.
- **Nei:** ingen provider klarer dette uten endringer. Da dokumenteres årsak, og vi velger fallback eller bidrag.

**Resultat:** Delvis. `tpretz` klarer fire av fem (hostgruppe, template, host, trigger) og er idempotent, men mangler `action`. `elastic-infra` fungerer ikke mot 8.0. **Beslutning:** bruk `tpretz`, og bidra med `zabbix_action` (og evt. mediatype/usergroup/user) i plan 02. Fallback hvis bidraget ikke rekkes innen tidsboksen på 1 time: Ansible `community.zabbix` eller direkte API for action.

## Leveranser

- Utfylt sammenligningstabell i `docs/research/01-zabbix-8.md`.
- Fungerende `envs/local/docker-compose.yml` og én Terraform-mappe per provider under `providers/`.
- Ferdig logg i `logs/01-provider.md`.
- Valgt provider eller fallback, notert i [hypotese.md](../docs/hypotese.md).
