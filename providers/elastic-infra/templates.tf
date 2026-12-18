resource "zabbix_template" "app" {
  host        = "innovasjonsdag-app"
  name        = "Innovasjonsdag App"
  description = "Template opprettet med elastic-infra/zabbix"
  groups      = [zabbix_host_group.templates.name]

  macro = {
    "APP.LOAD.MAX" = var.load_threshold
  }
}

resource "zabbix_item" "cpu_load" {
  host_id    = zabbix_template.app.id
  name       = "CPU load"
  key        = "system.cpu.load[all,avg1]"
  type       = 0
  value_type = 0
  delay      = "30s"
}
