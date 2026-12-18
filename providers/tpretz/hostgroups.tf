resource "zabbix_hostgroup" "app" {
  name = "Innovasjonsdag/App"
}

resource "zabbix_hostgroup" "infra" {
  name = "Innovasjonsdag/Infra"
}

resource "zabbix_templategroup" "app" {
  name = "Templates/Innovasjonsdag"
}
