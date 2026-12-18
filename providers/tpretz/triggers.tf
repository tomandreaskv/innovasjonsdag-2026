resource "zabbix_trigger" "cpu_high" {
  name       = "High CPU load on {HOST.NAME}"
  expression = "last(/${zabbix_template.app.host}/${zabbix_item_agent.cpu_load.key})>{$APP.LOAD.MAX}"
  priority   = "high"
  comments   = "Opprettet av Terraform (plan 01)"

  tag {
    key   = "scope"
    value = "performance"
  }
}
