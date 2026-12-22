# A local Kubernetes cluster (kind) plus the portfolio stack on top of it.
#
#   docker build ... (see scripts/k8s-smoke.sh or the CI workflow)
#   terraform -chdir=terraform/cluster init
#   terraform -chdir=terraform/cluster apply
#   ./scripts/k8s-smoke.sh
#   terraform -chdir=terraform/cluster destroy
#
# Terraform owns: the cluster, the namespace and the contact Secret.
# Kustomize (k8s/) owns the workloads; Terraform applies it and re-applies when a manifest changes.

resource "kind_cluster" "this" {
  name           = var.cluster_name
  node_image     = var.node_image
  wait_for_ready = true

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane"

      extra_port_mappings {
        container_port = 30080
        host_port      = var.http_port
      }

      extra_port_mappings {
        container_port = 30081
        host_port      = var.tickets_port
      }
    }
  }
}

provider "kubernetes" {
  host                   = kind_cluster.this.endpoint
  cluster_ca_certificate = kind_cluster.this.cluster_ca_certificate
  client_certificate     = kind_cluster.this.client_certificate
  client_key             = kind_cluster.this.client_key
}

resource "kubernetes_namespace_v1" "portfolio" {
  metadata {
    name = "portfolio"

    labels = {
      "app.kubernetes.io/part-of" = "portfolio"
    }
  }
}

resource "kubernetes_secret_v1" "contact" {
  metadata {
    name      = "contact-secrets"
    namespace = kubernetes_namespace_v1.portfolio.metadata[0].name
  }

  data = var.contact_env
}

locals {
  manifest_hash = sha1(join("", [
    for f in sort(fileset("${path.module}/../../k8s", "**/*.yaml")) :
    filesha1("${path.module}/../../k8s/${f}")
  ]))
}

# Images are built on the host (docker build) and loaded into the node, so no registry is needed.
resource "terraform_data" "load_images" {
  triggers_replace = [kind_cluster.this.id, join(",", var.images)]

  provisioner "local-exec" {
    command = "kind load docker-image ${join(" ", var.images)} --name ${var.cluster_name}"
  }
}

resource "terraform_data" "workloads" {
  triggers_replace = [local.manifest_hash, kind_cluster.this.id]

  depends_on = [
    terraform_data.load_images,
    kubernetes_secret_v1.contact,
  ]

  provisioner "local-exec" {
    command = <<-EOT
      kubectl --context kind-${var.cluster_name} apply -k ${path.module}/../../k8s/overlays/kind
      kubectl --context kind-${var.cluster_name} -n portfolio rollout status deployment --timeout=180s
    EOT
  }
}
