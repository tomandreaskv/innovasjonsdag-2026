variable "load_threshold" {
  description = "Terskel for CPU load. Endres i plan 01 steg C for å teste at endringer propageres."
  type        = string
  default     = "5"
}

variable "varsling_password" {
  description = "Passord for varslingsbrukeren. Sett med TF_VAR_varsling_password, aldri i kode."
  type        = string
  sensitive   = true
}

variable "smtp_server" {
  description = "SMTP-server for mediatypen. \"mailpit\" i Docker Compose, \"mailpit.monitoring.svc\" i kind."
  type        = string
  default     = "mailpit"
}

variable "kube_api_token" {
  description = "Token for Kubernetes-templaten. Sett med TF_VAR_kube_api_token, aldri i kode."
  type        = string
  sensitive   = true
  default     = ""
}

variable "kube_template" {
  description = "Teknisk navn på Kubernetes-templaten (Kubernetes Cluster by HTTP i 8.0). Se logs/03-kubernetes.md."
  type        = string
  default     = "Kubernetes Cluster by HTTP"
}

variable "apm_latency_max_ms" {
  description = "Terskel for p95 span-latens (ms) før trigger slår ut"
  type        = number
  default     = 500
}
