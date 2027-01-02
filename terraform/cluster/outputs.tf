output "site_url" {
  value = "http://localhost:${var.http_port}/"
}

output "ticket_demo_url" {
  value = "http://localhost:${var.tickets_port}/"
}

output "kubectl_context" {
  value = "kind-${var.cluster_name}"
}
