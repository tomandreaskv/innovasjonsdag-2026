resource "zabbix_trigger" "cpu_load_high" {
  description = "CPU load er høy"
  # Ny uttrykkssyntaks (6.0+). Dokumentasjonen til providern viser fortsatt gammel syntaks.
  expression = "last(/${zabbix_template.app.host}/${zabbix_item.cpu_load.key})>{$APP.LOAD.MAX}"
  priority   = 4
  status     = 0
}
