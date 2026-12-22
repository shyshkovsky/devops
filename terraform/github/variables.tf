variable "owner" {
  description = "GitHub user that owns the repository."
  type        = string
  default     = "shyshkovsky"
}

variable "repository" {
  description = "Repository name."
  type        = string
  default     = "devops"
}

variable "required_checks" {
  description = "Status checks that must pass before merging into main."
  type        = list(string)
  default     = ["test"]
}
