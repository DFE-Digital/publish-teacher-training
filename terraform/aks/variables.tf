variable "app_environment" {
  type = string
}

variable "app_name" {
  type    = string
  default = null
}

variable "azure_resource_prefix" {
  type = string
}

variable "cluster" {
  type = string
}

variable "config_short" {
  type = string
}

variable "deploy_azure_backing_services" {
  type    = string
  default = true
}

variable "docker_image" {
  type = string
}

variable "enable_find" {
  type    = bool
  default = true
}

variable "enable_monitoring" {
  type    = bool
  default = true
}

variable "enable_logit" { default = false }

variable "statuscake_contact_groups" {
  type        = list(number)
  default     = []
  description = "Contact group IDs for receiving StatusCake alerts"
}

variable "alert_window_size" {
  type     = string
  nullable = false
  default  = "PT5M"
  validation {
    condition     = contains(["PT1M", "PT5M", "PT15M", "PT30M", "PT1H", "PT6H", "PT12H"], var.alert_window_size)
    error_message = "The alert_window_size must be one of: PT1M, PT5M, PT15M, PT30M, PT1H, PT6H, PT12H"
  }
  description = "The period of time that is used to monitor alert activity e.g. PT1M, PT5M, PT15M, PT30M, PT1H, PT6H, PT12H. The interval between checks is adjusted accordingly."
}

variable "send_traffic_to_maintenance_page" {
  default     = false
  description = "During a maintenance operation, keep sending traffic to the maintenance page instead of resetting the ingress"
}

variable "namespace" {
  type = string
}

variable "service_short" {
  type = string
}

variable "service_name" {
  type = string
}

variable "key_vault_name" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "postgres_version" { default = 17 }

variable "postgres_enable_high_availability" { default = false }

variable "postgres_flexible_server_sku" { default = "B_Standard_B1ms" }

variable "app_config_file" {
  type    = string
  default = "./workspace_variables/app_config.yml"
}

variable "additional_hostnames" {
  default = []
  type    = list(any)
}

variable "solid_queue_worker_replicas" {
  type    = number
  default = 1
}

variable "solid_queue_worker_memory_max" {
  type    = string
  default = "2Gi"
}

variable "main_app" {
  type = map(
    object({
      startup_command = optional(list(string), [])
      probe_path      = optional(string, null)
      replicas        = optional(number, 1)
      max_memory      = optional(string, "1Gi")
      hostnames       = optional(list(string), [])
    })
  )
  default = {}
}

variable "use_db_setup_command" {
  type        = bool
  default     = false
  description = "Where to set the startup command of the web app to use db:setup. Set to true for first deployment to an environment"
}

variable "postgres_azure_maintenance_window" { default = null }

variable "apex_urls" {
  description = "List of URLs with DNS zones apex domain for SSL certificate monitoring"
  type        = list(string)
  default     = []
}

variable "enable_sanitised_storage" {
  description = "Enable sanitised storage account"
  type        = bool
  default     = false
}

variable "enable_fd_log_collection" {
  description = "Enable FD log collection storage account"
  type        = bool
  default     = false
}

variable "uploads_storage_account_name" {
  type    = string
  default = null
}

variable "run_as_non_root" {
  type        = bool
  default     = true
  description = "Whether to enforce that containers must run as non-root user"
}

variable "server_docker_image" {
  type        = string
  default     = null
  description = "Docker Hub image for the kubernetes deployment, eg. postgis/postgis:16-3.5. Default is postgres:<server_version>-alpine"
}

# pg_airbyte_enabled used in the postgres module
variable "pg_airbyte_enabled" { default = false }
