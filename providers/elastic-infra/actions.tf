resource "zabbix_action" "notify_apps" {
  name         = "Varsle ved problem i innovasjonsdag/apps"
  event_source = "trigger"
  enabled      = true

  condition {
    type     = "host_group"
    operator = "equals"
    value    = zabbix_host_group.apps.id
  }

  operation {
    type = "send_message"

    message {
      default_message = true
      media_type_id   = "0"

      target {
        type  = "user_group"
        value = var.notify_usergroup_id
      }
    }
  }
}
