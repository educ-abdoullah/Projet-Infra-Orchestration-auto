variable "docker_host" {
  description = "Point d'accès du moteur Docker Desktop Linux."
  type        = string
  default     = "npipe:////./pipe/dockerDesktopLinuxEngine"
}

variable "project_prefix" {
  description = "Préfixe des ressources du projet."
  type        = string
  default     = "ventes"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9_-]*$", var.project_prefix))
    error_message = "Le préfixe doit être compatible avec Docker Compose."
  }
}

variable "prometheus_host_port" {
  description = "Port localhost de Prometheus."
  type        = number
  default     = 9090
}

variable "ventes_db_host" {
  description = "Nom DNS Docker de PostgreSQL métier."
  type        = string
  default     = "db-ventes"
}

variable "ventes_db_port" {
  description = "Port interne PostgreSQL."
  type        = number
  default     = 5432
}

variable "ventes_db_name" {
  description = "Nom de la base métier."
  type        = string
  default     = "ventes"
}

variable "ventes_exporter_user" {
  description = "Rôle PostgreSQL de supervision."
  type        = string
  default     = "ventes_exporter"
}
