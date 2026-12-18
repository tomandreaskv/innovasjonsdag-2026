# Innovasjonsdag 2026: Zabbix som alternativ til LGTM

Les [README.md](./README.md) for oversikt og [docs/hypotese.md](./docs/hypotese.md) for hypoteser, plan og resultater.

## Prosjektstruktur

| Sti | Innhold |
|-----|---------|
| `docs/` | [hypotese.md](./docs/hypotese.md), [kjoreplan.md](./docs/kjoreplan.md) og `docs/research/NN-tema.md` |
| `plans/` | Detaljplaner, `NN-tema.md` |
| `logs/` | Arbeidslogger, `NN-tema.md`. Mal: [_mal.md](./logs/_mal.md) |
| `envs/local/` | Lokalt miljø: Docker Compose for Zabbix 8.0, senere kind og APM |
| `envs/cluster/` | Delt cluster (egen plan senere, ikke en del av nåværende kjøreplan) |
| `providers/<navn>/` | Terraform-kode per provider (`tpretz`, `elastic-infra`) |

Nye filer legges i riktig mappe. Ikke legg dokumenter flatt i rotmappen.

## Arbeidsmåte: RPI (Research → Plan → Implement)

Ikke start en fase før forrige er ferdig og dokumentert.

1. **Research** (`docs/research/NN-tema.md`): finn fakta, ikke antagelser. Oppgi kilde (URL, versjon) for hvert funn. Skill mellom verifisert og ikke verifisert. Ingen kodeendringer.
2. **Plan** (`plans/NN-tema.md`): konkrete steg, ferdig-kriterier og hvilken hypotese i `docs/hypotese.md` planen tester. Planen ender i en eksplisitt ja/nei-test og er del av [kjoreplan.md](./docs/kjoreplan.md).
3. **Implement**: følg planen. Avvik fra planen skrives i loggen, ikke bare gjøres.

### Arbeidslogg

- Hver plan har en logg `logs/NN-tema.md` med samme `NN-tema` som planen, laget fra [_mal.md](./logs/_mal.md).
- Oppdater loggen underveis, ikke i etterkant.
- Logg: tidspunkt, hva som ble gjort, kommandoer, funn, avvik og resultat (ja/nei).
- Når planen er ferdig, oppdater resultattabellen i `docs/hypotese.md`.
- Maks 1 time på en blokkering. Deretter dokumenteres hindringen som resultat, og vi går videre.

## Kommandoer kjøres manuelt av teamet

Agenten skal **ikke** kjøre kommandoer som endrer eller starter miljøer. Dette gjelder blant annet:

- `docker`, `docker compose`, `podman`
- `kubectl`, `kind`, `helm`
- `terraform` / `tofu` (`init`, `plan`, `apply`, `destroy`)
- `ansible`, `ansible-playbook`
- API-kall mot Zabbix som oppretter, endrer eller sletter noe

Agenten skriver i stedet filer (compose, Terraform, manifester) og gir teamet kommandoene som skal kjøres. Teamet kjører dem selv og limer inn resultatet (output, feilmeldinger) i samtalen eller loggen. Agenten tolker resultatet og foreslår neste steg.

Skrivebeskyttede oppslag i dokumentasjon og kildekode på nett er tillatt.

## Konvensjoner for Zabbix som IaC

- Målversjon er Zabbix 8.0. Noter alltid hvilken Zabbix-versjon og providerversjon som er testet.
- Det finnes ingen offisiell Terraform-provider. Bruk provideren research har valgt, og pin versjonen i `required_providers`.
- API-token og passord skal aldri ligge i kode. Bruk miljøvariabler eller `TF_VAR_*`, og legg filer med hemmeligheter i `.gitignore`. Terraform-brukeren trenger en rolle med API-tilgang (API er av som standard i 8.0).
- Struktur i hver providermappe: én ressurstype per fil (hostgrupper, templates, hosts, triggers, actions), variabler i `variables.tf`.
- Etter `terraform apply` skal `terraform plan` vise ingen endringer (idempotent). Avvik logges som funn.
- Lokal sandbox kjøres med Docker Compose i `envs/local/` og fjernes med `docker compose down -v`.
- Mangler provideren en ressurs vi trenger, noter det i loggen og vurder fallback (Ansible `community.zabbix` eller direkte API-kall) eller et bidrag til provideren.
- Kubernetes bruker templaten *Kubernetes Cluster by HTTP*. De gamle Kubernetes-templatene er deprecated i 8.0.
