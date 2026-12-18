# Pilot for plan 02, steg 2: tester zabbix_usergroup fra forken
# (../terraform-provider-zabbix) mot sandboxen. Bruker dev_overrides, se dev.tfrc.
# Ingen versjon pinnes her fordi dev_overrides erstatter registry-pakken.
terraform {
  required_providers {
    zabbix = {
      source = "tpretz/zabbix"
    }
  }
}

# URL og innlogging fra miljøvariabler (ZABBIX_URL, ZABBIX_USER/ZABBIX_PASS eller ZABBIX_TOKEN)
provider "zabbix" {}

variable "permission" {
  type    = string
  default = "read"
}

resource "zabbix_hostgroup" "pilot" {
  name = "Pilot/Usergroup"
}

resource "zabbix_usergroup" "pilot" {
  name       = "pilot-usergroup"
}
