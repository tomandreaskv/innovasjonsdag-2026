# Kubernetes-monitorering (plan 03): proxy, cluster-host og varsling for kind.
# Bruk egen workspace mot serveren i kind, så state ikke blandes med Compose-oppsettet:
#   terraform workspace new kind
#   export ZABBIX_URL=http://localhost:8888/api_jsonrpc.php
#   terraform apply -var smtp_server=mailpit.monitoring.svc -var load_threshold=5
# Kjøres med fork-providern (dev.tfrc).

resource "zabbix_hostgroup" "kubernetes" {
  name = "Innovasjonsdag/Kubernetes"
}

resource "zabbix_proxy" "kind" {
  name = "zabbix-proxy"
}

data "zabbix_template" "kubernetes" {
  host = var.kube_template
}

resource "zabbix_host" "kind" {
  host      = "kind-zabbix-test"
  name      = "kind zabbix-test"
  groups    = [zabbix_hostgroup.kubernetes.id]
  templates = [data.zabbix_template.kubernetes.id]
  proxyid   = zabbix_proxy.kind.id

  macro {
    name  = "{$KUBE.API.URL}"
    value = "https://kubernetes.default.svc"
  }

  macro {
    name  = "{$KUBE.API.TOKEN}"
    value = var.kube_api_token
  }

  # Helm-releasen heter zabbix-k8s, så endepunktet er ikke standardnavnet (zabbix-kube-state-metrics).
  macro {
    name  = "{$KUBE.STATE.ENDPOINT.NAME}"
    value = "zabbix-k8s-kube-state-metrics"
  }

  # kind bruker selvsignert CA, så full verifisering feiler (OpenSSL 20). Kun for lokal sandbox.
  macro {
    name  = "{$HTTP.TLS.VERIFY}"
    value = "none"
  }
}

resource "zabbix_action" "varsle_kubernetes" {
  name          = "Varsle ved problemer i Innovasjonsdag/Kubernetes"
  hostgroup_ids = [zabbix_hostgroup.kubernetes.id]
  usergroup_ids = [zabbix_usergroup.varsling.id]
  mediatype_id  = zabbix_mediatype.mailpit.id

  subject = "Problem: {EVENT.NAME}"
  message = "{TRIGGER.NAME} på {HOST.NAME}, alvorlighet {EVENT.SEVERITY}"
}
