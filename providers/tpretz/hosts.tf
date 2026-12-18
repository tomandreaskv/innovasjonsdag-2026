resource "zabbix_host" "app_1" {
  host      = "innovasjonsdag-app-1"
  name      = "Innovasjonsdag app 1"
  groups    = [zabbix_hostgroup.app.id]
  templates = [zabbix_template.app.id]

  # 127.0.0.1 er zabbix-server-containeren selv. Agenten nås via DNS i compose-nettverket.
  interface {
    type = "agent"
    dns  = "zabbix-agent2"
    port = 10050
  }
}

resource "zabbix_host" "infra_1" {
  host   = "innovasjonsdag-infra-1"
  name   = "Innovasjonsdag infra 1"
  groups = [zabbix_hostgroup.infra.id]

  interface {
    type = "agent"
    dns  = "zabbix-agent2"
    port = 10050
  }
}
