variable "load_threshold" {
  type        = string
  default     = "5"
  description = "Terskel for trigger på cpu_load"
}

variable "notify_usergroup_id" {
  type        = string
  default     = "7"
  description = "ID til brukergruppe som får varsel (7 = Zabbix administrators i standardinstallasjon, verifiser)"
}
