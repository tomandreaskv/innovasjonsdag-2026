terraform {
  required_version = ">= 1.5"

  required_providers {
    zabbix = {
      source  = "elastic-infra/zabbix"
      version = "1.2.1"
    }
  }
}

# Bruker env: ZABBIX_USER, ZABBIX_PASSWORD, ZABBIX_SERVER_URL
# ZABBIX_SERVER_URL må peke på api_jsonrpc.php, f.eks. http://localhost:8080/api_jsonrpc.php
provider "zabbix" {}