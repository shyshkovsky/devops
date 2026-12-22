variable "cluster_name" {
  description = "Name of the local kind cluster."
  type        = string
  default     = "portfolio"
}

variable "node_image" {
  description = "kindest/node image (Kubernetes version)."
  type        = string
  default     = "kindest/node:v1.31.0"
}

variable "http_port" {
  description = "Host port for the site (NodePort 30080 inside the cluster)."
  type        = number
  default     = 8080
}

variable "tickets_port" {
  description = "Host port for the ticket demo (NodePort 30081 inside the cluster)."
  type        = number
  default     = 8081
}

variable "images" {
  description = "Local Docker images to load into the cluster before deploying."
  type        = list(string)
  default = [
    "devops-demo-backend:ci",
    "devops-demo-contact:ci",
    "devops-demo-tickets:ci",
    "devops-demo-web:ci",
  ]
}

variable "contact_env" {
  description = "Environment for the contact service (TELEGRAM_BOT_TOKEN, SMTP_PASSWORD, ...). Pass it with a *.tfvars file that is not committed; empty is fine for tests."
  type        = map(string)
  default     = {}
  sensitive   = true
}
