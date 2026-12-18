resource "zabbix_host" "app" {
  host = "innovasjonsdag-app-01"
  name = "Innovasjonsdag app 01"

  interfaces {
    ip   = "127.0.0.1"
    main = true
  }

  groups    = [zabbix_host_group.apps.name]
  templates = [zabbix_template.app.host]
}

resource "zabbix_host" "infra" {
  host = "innovasjonsdag-infra-01"
  name = "Innovasjonsdag infra 01"

  interfaces {
    ip   = "127.0.0.1"
    main = true
  }

  groups = [zabbix_host_group.infra.name]
}
