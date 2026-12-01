variable "host_port" {
  description = "Host port for the HTTP API. Choose a free, unprivileged local port."
  type        = number
  default     = 8080

  validation {
    condition     = var.host_port >= 1024 && var.host_port <= 65535
    error_message = "Use an unprivileged TCP port between 1024 and 65535."
  }
}

variable "environment" {
  description = "A short label to distinguish your local stack (example: dev). Used in all resource names."
  type        = string
  default     = "dev"
}