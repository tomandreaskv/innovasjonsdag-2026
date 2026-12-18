terraform {
  required_version = ">= 1.5"

  required_providers {
    zabbix = {
      source  = "tpretz/zabbix"
      version = "2.0.0"
    }
  }
}

# Innlogging og URL leses fra miljøvariabler, aldri fra kode:
#   export ZABBIX_URL=http://localhost:8080/api_jsonrpc.php
#   export ZABBIX_USER=terraform ZABBIX_PASS=...   (eller ZABBIX_TOKEN=...)
provider "zabbix" {}
