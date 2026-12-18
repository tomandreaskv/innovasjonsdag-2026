# Logg: APM med OpenTelemetry i kind

- **Plan:** [../plans/04-apm.md](../plans/04-apm.md)
- **Hypotese:** se [../docs/hypotese.md](../docs/hypotese.md) (APM/tracing)
- **Deltakere:**

## Logg

| Tid | Hva ble gjort | Kommando/lenke | Funn |
|-----|---------------|----------------|------|
| 10:18 (18.12) | Sjekket at proxy-imaget har APM | `podman run --rm --entrypoint zabbix_proxy docker.io/zabbix/zabbix-proxy-sqlite3:alpine-8.0.0 -V` | `zabbix_proxy` 8.0.0, revisjon c81e276. `-V` nevner ikke APM |
| 10:19 | Søkte etter APM-parametere i binærfilen | `grep -c StartAPMCollector /usr/sbin/zabbix_proxy` m.fl. | Begge `StartAPMCollector` og `APMListenPort` finnes (1 treff hver). Filen `/etc/zabbix/zabbix_proxy_apm.conf` finnes. **Støtte i binærfilen er verifisert, funksjon er ikke testet** |
| 10:18 | Minne på maskinen (Linux, podman) | `free -h` | 30 GiB totalt, ca. 17 GiB tilgjengelig med kind kjørende |

## Avvik fra planen

-

## Resultat

- **Ja/Nei:**
- **Begrunnelse:**
- **Oppfølging:**
