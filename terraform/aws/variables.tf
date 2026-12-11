variable "project" {
  description = "Short project name used in resource names."
  type        = string
  default     = "qbint"
}

variable "environment" {
  description = "dev or prod. Must match the Terraform workspace."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

variable "region" {
  description = "AWS region, e.g. us-east-2."
  type        = string
  default     = "us-east-2"
}

variable "instance_type" {
  description = "EC2 size for Elastic Beanstalk. t3.micro is free-tier eligible (dev); t3.small for prod."
  type        = string
  default     = "t3.micro"
}

variable "environment_type" {
  description = "SingleInstance (one EC2, no load balancer, cheapest) or LoadBalanced (ALB + auto scaling)."
  type        = string
  default     = "SingleInstance"

  validation {
    condition     = contains(["SingleInstance", "LoadBalanced"], var.environment_type)
    error_message = "environment_type must be SingleInstance or LoadBalanced."
  }
}

variable "max_instances" {
  description = "Upper bound for auto scaling (only used when LoadBalanced)."
  type        = number
  default     = 2
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention, matching the 30 days used on Azure."
  type        = number
  default     = 30
}
