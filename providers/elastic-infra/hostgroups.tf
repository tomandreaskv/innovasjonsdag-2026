resource "zabbix_host_group" "apps" {
  name = "innovasjonsdag/apps"
}

resource "zabbix_host_group" "infra" {
  name = "innovasjonsdag/infra"
}

# Merk: elastic-infra har ingen egen templategroup-ressurs, så templaten bruker en vanlig hostgruppe.
resource "zabbix_host_group" "templates" {
  name = "innovasjonsdag/templates"
}
