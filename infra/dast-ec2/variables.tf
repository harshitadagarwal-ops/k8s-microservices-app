variable "region" {
  type        = string
  default     = "us-east-1"
  description = "AWS region for the instance."
}

variable "name" {
  type        = string
  default     = "dast-auth-lab"
  description = "Name prefix for all resources (instance, SG, key pair)."
}

variable "instance_type" {
  type        = string
  default     = "t3.small"
  description = "EC2 instance type. Small/cheap by design — this runs one Flask container."
}

variable "app_port" {
  type        = number
  default     = 8080
  description = "Port the Flask app listens on, exposed publicly for scanner access."
}

variable "ssh_allowed_cidr" {
  type        = string
  description = "CIDR allowed to SSH into the instance (your IP, not 0.0.0.0/0). Required — no default on purpose."
}

variable "scanner_allowed_cidr" {
  type        = string
  default     = "0.0.0.0/0"
  description = "CIDR allowed to reach the app port. Public by default since Harness-hosted scanners run outside this VPC; narrow this if Harness publishes static egress IPs."
}
