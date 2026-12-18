# Varslingskjeden (plan 02): hostgruppe -> brukergruppe -> mediatype -> bruker -> action.
# Krever fork-providern (se providers/usergroup-pilot/dev.tfrc), ikke tpretz 2.0.0.

resource "zabbix_usergroup" "varsling" {
  name = "innovasjonsdag-varsling-iac"

  # Zabbix varsler bare brukere som kan lese verten, og sier ikke fra ellers.
  hostgroup_rights {
    hostgroup_id = zabbix_hostgroup.app.id
    permission   = "read"
  }

  hostgroup_rights {
    hostgroup_id = zabbix_hostgroup.kubernetes.id
    permission   = "read"
  }
}

resource "zabbix_mediatype" "mailpit" {
  name        = "Email (Mailpit)"
  smtp_server = var.smtp_server
  smtp_port   = 1025
  smtp_email  = "zabbix@innovasjonsdag.local"
}

resource "zabbix_user" "varsling" {
  username      = "varsling-test"
  password      = var.varsling_password
  roleid        = "1"
  usergroup_ids = [zabbix_usergroup.varsling.id]

  medias {
    mediatype_id = zabbix_mediatype.mailpit.id
    sendto       = ["team@innovasjonsdag.local"]
  }
}

resource "zabbix_action" "varsle_app" {
  name          = "Varsle ved problemer i Innovasjonsdag/App"
  hostgroup_ids = [zabbix_hostgroup.app.id]
  usergroup_ids = [zabbix_usergroup.varsling.id]
  mediatype_id  = zabbix_mediatype.mailpit.id

  # Mediatyper opprettet via API-et har ingen meldingsmaler, så teksten settes her.
  subject = "Problem: {EVENT.NAME}"
  message = "{TRIGGER.NAME} på {HOST.NAME}, alvorlighet {EVENT.SEVERITY}"
}
