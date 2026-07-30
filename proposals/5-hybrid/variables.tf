variable "db_password" {
  description = "Aurora PostgreSQL password"
  type        = string
  sensitive   = true
}

variable "datadog_api_key" {
  description = "Datadog API key"
  type        = string
  sensitive   = true
  default     = ""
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

variable "ecr_repository_admin" {
  description = "ECR repo admin frontend"
  type        = string
  default     = "frontend-admin"
}

variable "ecr_repository_public" {
  description = "ECR repo public frontend"
  type        = string
  default     = "frontend-public"
}

variable "ecr_repository_worker" {
  description = "ECR repo Python worker"
  type        = string
  default     = "python-worker"
}

variable "ecr_repository_scraper" {
  description = "ECR repo scraper"
  type        = string
  default     = "python-scraper"
}
