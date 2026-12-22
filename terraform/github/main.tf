# The repository settings as code.
#
#   export GITHUB_TOKEN=...        # a fine-grained token with Administration: read/write on this repo (never commit it)
#   terraform -chdir=terraform/github init
#   terraform -chdir=terraform/github plan     # the repository already exists: the import blocks adopt it
#   terraform -chdir=terraform/github apply

provider "github" {
  owner = var.owner
}

import {
  to = github_repository.this
  id = var.repository
}

resource "github_repository" "this" {
  name         = var.repository
  description  = "Portfolio of Oleksandr Zhebchuk: FastAPI, Docker, Kubernetes, Terraform, GitHub Actions, self-hosted homelab"
  homepage_url = "https://shyshkovsky.github.io/devops/"
  visibility   = "public"
  topics       = ["devops", "docker", "kubernetes", "terraform", "github-actions", "fastapi", "homelab", "tailscale"]

  has_issues   = true
  has_projects = false
  has_wiki     = false

  allow_squash_merge     = true
  allow_merge_commit     = false
  allow_rebase_merge     = false
  delete_branch_on_merge = true

  squash_merge_commit_title   = "PR_TITLE"
  squash_merge_commit_message = "PR_BODY"

  vulnerability_alerts = true
}

resource "github_branch_protection" "main" {
  repository_id  = github_repository.this.node_id
  pattern        = "main"
  enforce_admins = false

  required_status_checks {
    strict   = false
    contexts = var.required_checks
  }

  allows_force_pushes = false
  allows_deletions    = false
}
