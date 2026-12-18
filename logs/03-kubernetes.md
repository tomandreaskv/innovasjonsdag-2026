# Logg: Kubernetes-monitorering i kind

- **Plan:** [../plans/03-kubernetes.md](../plans/03-kubernetes.md)
- **Hypotese:** se [../docs/hypotese.md](../docs/hypotese.md) (Kubernetes-raden)
- **Deltakere:** Tom

## Logg

| Tid | Hva ble gjort | Kommando/lenke | Funn |
|-----|---------------|----------------|------|
| 15:06 | kind-cluster opprettet, 3 control-plane + 2 worker | `kind create cluster --config envs/local/kind-config.yaml` | Alle 5 noder `Ready`. Kubernetes v1.37.0, kind v0.33.0, Helm v4.3.1, kubectl v1.37.2. Over kravet (1.34+, Helm 4) |
| 15:10 | Zabbix server, web, PostgreSQL og Mailpit installert i kind | `helm upgrade --install zabbix zabbix-community/zabbix --version 8.0.1 -n monitoring -f envs/local/zabbix-server-values.yaml`, `kubectl apply -f envs/local/mailpit-k8s.yaml` | Alle pods `Running` etter ca. 3 min. Tjenestene `zabbix-zabbix-server` (10051), `zabbix-zabbix-web` (80), `mailpit` (1025/8025) |
| 15:13 | Offisielt chart installert (første forsøk) | `helm install zabbix-k8s zabbix-chart-8.0/zabbix-helm-chart ...` | Feilet: `zabbixProxy.env` er en liste av `name`/`value`, ikke et kart. Se Avvik |
| 15:14 | Andre forsøk, med env som liste | samme kommando | OK. Secret for token: `zabbix-k8s-zabbix-helm-chart` |
| 15:15 | Proxy-logg | `kubectl logs deploy/zabbix-k8s-zabbix-helm-chart-proxy` | Proxyen når serveren via cluster-DNS, men serveren svarer `proxy "zabbix-proxy" not found` (forventet, ikke registrert ennå) |
| 15:16 | Port-forward til web | `kubectl port-forward service/zabbix-zabbix-web 8888:80` | Fantes allerede (PID 56425). `curl` ga 200 |
| 15:22 | `terraform plan` i workspace `kind` mot serveren i kind | `providers/tpretz/`, `-var smtp_server=mailpit.monitoring.svc` | 16 å opprette. Template `Kubernetes cluster state by HTTP` funnet (id 10510) |
| 15:23 | `terraform apply` | samme | Proxy registrert, konfig mottatt av proxyen (`datalen 39733`) kl. 14:23:16 UTC |
| 15:24 | `terraform plan` etter apply | samme | **No changes** (idempotent) |
| 15:26 | Kubernetes-ressurser synlige i UI (`localhost:8888`) | UI | Data fra kind → proxy → server virker |
| 15:45 | S1: deployment `crasher` i `demo` (exit 1) | `kubectl create deployment crasher -n demo --image=busybox -- sh -c "exit 1"` | Pod i CrashLoopBackOff, men **ingen problem i Zabbix etter 6+ min** med template *Kubernetes cluster state by HTTP* |
| 15:56 | Funn: templaten vi brukte er **Deprecated** (README 8.0). Byttet til *Kubernetes Cluster by HTTP* (id 10788, var 10510) | `variables.tf` (`kube_template`), `terraform apply` | Plan viste bare template-bytte på `zabbix_host.kind` |
| 16:04 | Første varsel-mail fra kind: «Failed to get kube-state-metrics data» | Mailpit | Kjeden fungerer for Kubernetes. Årsak: endepunktet heter `zabbix-k8s-kube-state-metrics`, ikke standardnavnet |
| 16:08 | Makro `{$KUBE.STATE.ENDPOINT.NAME}` = `zabbix-k8s-kube-state-metrics` | `kubernetes.tf` | Ikke verifisert at den nye templaten bruker samme makronavn |
| 16:08 | «Get state metrics»: `SSL certificate ... unable to get local issuer certificate (20)` | UI, item-feil | kind har selvsignert CA, `{$HTTP.TLS.VERIFY}`=`full` feiler. Satt til `none` på hosten (kun sandbox) |
| 16:14 | Mail: «Namespace [demo] Pod [nopull-...]: Pod pending phase» | Mailpit | **Varsel fra pod-scenario kom frem.** Deployment `nopull` med image `doesnotexist.invalid/app:1` |
| 16:14 | Recovery: «Failed to get kube-state-metrics data» ble resolved | Mailpit/UI | **Recovery verifisert** (åpent punkt fra plan 02). Bekrefter at TLS- og endepunkt-fiksene virket. Innholdet i recovery-mailen er ikke gjennomgått |
| ca. 16:15 | S4-forsøk: `docker stop` på `zabbix-test-worker2`, deretter `start` | `docker stop/start zabbix-test-worker2` | Web, PostgreSQL, proxy og webservice sto på worker2 og restartet. **Databasen var tom etterpå** (bare host «Zabbix server»). `kubectl get pvc -n monitoring`: ingen volumer, PostgreSQL hadde ingen persistens |
| 16:23 | Gjenoppbygging fra kode i nytt workspace `kind2` | `terraform workspace new kind2`, `terraform apply` | **16 ressurser opprettet på ca. 1 s** i tom Zabbix, samme IDer som første gang. IaC gjenskaper hele miljøet |
| 16:25 | Persistens for PostgreSQL lagt til | `envs/local/zabbix-server-values.yaml` (`postgresql.persistence`, verdier fra chartets kind-eksempel) | Ikke kjørt ennå: krever `helm uninstall zabbix` og ny `helm upgrade --install` |
| 08:51 (18.12) | Cluster bygget på nytt med NodePort i stedet for port-forward | `extraPortMappings` i `kind-config.yaml`, `zabbixWeb.service.nodePort: 30088`, Mailpit NodePort 30025 | **Virker**: `localhost:8888` og `localhost:8025` svarer 200 uten port-forward. MetalLB vurdert og forkastet: Docker Desktop på Mac gjør IP-ene i kind-nettverket utilgjengelige fra verten (ikke testet) |
| 09:43 (18.12) | `kind-up.sh` på Linux uten Docker-tilgang (annen deltaker, podman 4.9.3, rootless, cgroup v2) | `bash ./kind-up.sh` | `permission denied` mot `/var/run/docker.sock`. Aliaset `podman=docker` virker ikke, fordi kind starter `docker` som egen prosess |
| 09:45 | Skriptet velger runtime selv: `docker` hvis `docker info` virker, ellers `podman`. Setter `KIND_EXPERIMENTAL_PROVIDER` | `envs/local/kind-up.sh` | Kan overstyres med `KIND_EXPERIMENTAL_PROVIDER=docker\|podman` |
| 09:46 | Nytt forsøk med podman | `bash envs/local/kind-up.sh` | Feilet i «Preparing nodes»: `could not find a log line that matches "Reached target .*Multi-User System.*"`. Cgroup-delegering (`cpu memory pids`) var i orden |
| 09:55 | `fs.inotify.max_user_instances` var 128 | `cat /proc/sys/fs/inotify/max_user_instances` | Satt til 512 (`sysctl`, og `/etc/sysctl.d/99-kind.conf` for å beholde). Med 5 noder med systemd er 128 for lavt |
| 09:56 | `kind create cluster --retain` | `kind create cluster --config envs/local/kind-config.yaml --retain -v 1` | **OK** med 512. `udevd`-feil i node-loggen er støy i rootless podman og stopper ikke noden |
| 10:00 | Full kjøring av `kind-up.sh` med podman | `bash envs/local/kind-up.sh` | **OK**: kind, Zabbix (chart 8.0.1), Mailpit og `zabbix-k8s` (proxy `zabbix-proxy-sqlite3:alpine-8.0.0`) rullet ut, alle rollouts grønne |
| 10:06 | `terraform apply` i `providers/tpretz` mot clusteret | `terraform init && terraform workspace new <navn> && terraform apply` | **16 ressurser opprettet**, ingen feil. Provider: lokalt bygd fork (`tpretz/zabbix` i `~/tf-dev`, commit 87d7ecd på `v2`) |
| 10:07 | `terraform plan` etter apply | `terraform plan -detailed-exitcode` | **No changes**, exit 0 (idempotent) |

## Avvik fra planen

- Plan 03 var først skrevet for server i Docker Compose og proxy i kind. Etter beslutning 2026-12-17 («alt i kind») kjører også server, web, PostgreSQL og Mailpit i clusteret. `host.docker.internal` er ikke lenger i bruk.
- `zabbixProxy.env` i det offisielle chartet er en liste. Helm erstatter lister i sin helhet, så alle standardverdiene måtte tas med i [envs/local/zabbix-k8s-values.yaml](../envs/local/zabbix-k8s-values.yaml).
- Terraform for kind ble lagt i `providers/tpretz/` (`kubernetes.tf`) med egen workspace `kind`, ikke i en egen `providers/kind/`-mappe.
- Ved første forsøk ble `terraform init`/`workspace new` kjørt i repo-roten. Rotmappen ble ryddet.
- `kind-up.sh` støtter nå podman i tillegg til Docker. På Linux med rootless podman må `fs.inotify.max_user_instances` være minst 512 (default 128 gir feil i «Preparing nodes»).

## Resultat

- **Ja/Nei:** ikke avgjort (data fra clusteret og scenariene S1–S4 gjenstår)
- **Begrunnelse:** så langt: serveren, proxyen og cluster-host kjører i kind og er satt opp som kode, idempotent.
- **Oppfølging:** bekrefte at data kommer inn fra *Kubernetes cluster state by HTTP*, lese av triggerne, kjøre S1–S4 og verifisere varsling til Mailpit i clusteret. Token-makroen lagres som vanlig tekst i Zabbix og state (funn å vurdere før drift).
