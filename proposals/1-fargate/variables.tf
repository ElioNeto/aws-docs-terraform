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
  description = "Base domain for applications"
  type        = string
  default     = "minhaempresa.com.br"
}

variable "certificate_arn" {
  description = "ACM certificate ARN for HTTPS"
  type        = string
}

variable "alert_email" {
  description = "Email for CloudWatch alerts"
  type        = string
  default     = "alerts@minhaempresa.com"
}

variable "ecr_repository_admin" {
  description = "ECR repo for admin frontend"
  type        = string
  default     = "frontend-admin"
}

variable "ecr_repository_public" {
  description = "ECR repo for public frontend"
  type        = string
  default     = "frontend-public"
}

variable "ecr_repository_worker" {
  description = "ECR repo for Python workers"
  type        = string
  default     = "python-worker"
}

variable "ecr_repository_scraper" {
  description = "ECR repo for scrapers"
  type        = string
  default     = "python-scraper"
}
