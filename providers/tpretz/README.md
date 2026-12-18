# Terraform mot Zabbix med fork-provideren

Denne mappen bruker en fork av `tpretz/terraform-provider-zabbix` (branch `v2`). Forken har ressursene `zabbix_usergroup`, `zabbix_mediatype`, `zabbix_user`, `zabbix_action` og `zabbix_proxy`, som ikke finnes i den publiserte 2.0.0. Uten forken feiler `terraform apply` på disse ressursene.

Forken er ikke publisert i et register. Den bygges lokalt og settes inn med `dev_overrides`. Kommandoene kjøres manuelt.

## Forutsetninger

- Go (versjon i `go.mod` i forken), Terraform >= 1.5
- Forken klonet ved siden av dette repoet, utsjekket på `v2`:

```sh
git clone <fork-url> terraform-provider-zabbix
git -C terraform-provider-zabbix checkout v2
```

## 1. Bygg provideren

```sh
cd terraform-provider-zabbix
mkdir -p ~/tf-dev
go build -o ~/tf-dev/terraform-provider-zabbix .
```

Gjenta etter hver endring i forken. Binæren må hete `terraform-provider-zabbix`.

## 2. Pek Terraform på binæren

Lag `~/tf-dev/dev.tfrc`. Bruk full sti, uten `~`:

```hcl
provider_installation {
  dev_overrides {
    "tpretz/zabbix" = "/Users/<deg>/tf-dev"
  }
  direct {}
}
```

Aktiver den i hvert terminalvindu:

```sh
export TF_CLI_CONFIG_FILE=~/tf-dev/dev.tfrc
```

Terraform viser en advarsel om `dev_overrides`. Det er forventet. `terraform init` kan melde at provideren ikke finnes i registeret, men det blir ignorert så lenge overstyringen er aktiv.

For kind genererer [kind-env.sh](../../envs/local/kind-env.sh) denne filen og setter variablene under for deg.

## 3. Miljøvariabler

Aldri i kode eller git.

| Variabel | Compose | kind |
|----------|---------|------|
| `ZABBIX_URL` | `http://localhost:8080/api_jsonrpc.php` | `http://localhost:8888/api_jsonrpc.php` |
| `ZABBIX_USER` / `ZABBIX_PASS` | `Admin` / passordet ditt | `Admin` / `zabbix` |
| `TF_VAR_varsling_password` | nytt passord, må ha store og små bokstaver, tall og tegn | genereres av `kind-env.sh` |
| `TF_VAR_smtp_server` | `mailpit` (tjenestenavnet i compose-filen) | `mailpit.monitoring.svc` |

Alternativt `ZABBIX_TOKEN` i stedet for bruker og passord.

## 4. Kjør

Alltid fra `providers/tpretz/`:

```sh
terraform init
terraform workspace new <navn>     # ferskt workspace per ny Zabbix-database
terraform plan
terraform apply
terraform plan                     # skal vise "No changes"
```

## Kjente fallgruver

- **Kjør fra riktig mappe.** Fra repo-roten opprettes tom state der, og Terraform spør om variabler.
- **Ny database krever nytt workspace.** Gammel state refererer til IDer som ikke finnes.
- **Variabler gjelder bare i ett vindu.** Spørres du om `var.varsling_password` eller `provider.zabbix.url`, er variablene ikke satt i dette vinduet.
- **`kubernetes.tf` krever kind.** Filen oppretter proxy og cluster-host for kind. Den passer ikke mot Compose-oppsettet uten kind (ikke løst ennå).
- **State og `.terraform/` er lokalt og ligger i `.gitignore`.** Del aldri `terraform.tfstate`.
- **Admin-API:** API-tilgang er av som standard i Zabbix 8.0. Brukeren i `ZABBIX_USER` trenger en rolle med API-tilgang.

## Arbeid på forken

- `v2` er stabil basis for demoen. Ta ut en gren fra `v2` for nye ting, og merge tilbake etter test.
- Bytter du gren i klonen du bygger fra, endres binæren du bygger. Bruk en egen klon eller `git worktree` hvis to personer jobber parallelt, og en egen `TF_DEV_DIR` for den ene.
- Ikke endre schema for `usergroup`, `mediatype`, `user`, `action` og `proxy` uten å oppdatere [alerting.tf](./alerting.tf) i samme endring.
