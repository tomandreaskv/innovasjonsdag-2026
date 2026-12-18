resource "zabbix_template" "app" {
  host        = "innovasjonsdag-app"
  name        = "Innovasjonsdag app"
  description = "Administrert av Terraform (plan 01)"
  groups      = [zabbix_templategroup.app.id]

  macro {
    name  = "{$APP.LOAD.MAX}"
    value = var.load_threshold
  }
}

resource "zabbix_item_agent" "cpu_load" {
  hostid    = zabbix_template.app.id
  name      = "CPU load (1m average)"
  key       = "system.cpu.load[all,avg1]"
  valuetype = "float"
}
