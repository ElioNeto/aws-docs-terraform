variable "db_password" {
  description = "PostgreSQL password"
  type        = string
  sensitive   = true
}

variable "datadog_api_key" {
  description = "Datadog API key"
  type        = string
  default     = ""
  sensitive   = true
}

variable "datadog_site" {
  description = "Datadog site"
  type        = string
  default     = "datadoghq.com"
}

variable "domain" {
  description = "Base domain"
  type        = string
  default     = "minhaempresa.com.br"
}

variable "certificate_arn" {
  description = "ACM certificate ARN"
  type        = string
}

variable "alert_email" {
  description = "Alerts email"
  type        = string
  default     = "alerts@minhaempresa.com"
}

variable "key_name" {
  description = "EC2 SSH key pair name"
  type        = string
}

variable "grafana_admin_password" {
  description = "Grafana admin password"
  type        = string
  sensitive   = true
  default     = "admin"
}
