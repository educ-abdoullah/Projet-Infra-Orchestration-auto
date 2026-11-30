output "reseaux" {
  description = "Réseaux externes consommés par Docker Compose."
  value = {
    data       = docker_network.data.name
    monitoring = docker_network.monitoring.name
  }
}

output "volume_prometheus" {
  description = "Volume de séries temporelles."
  value       = docker_volume.prometheus.name
}

output "url_prometheus" {
  description = "Interface Prometheus publiée sur localhost."
  value       = "http://localhost:${var.prometheus_host_port}"
}

output "conteneurs_supervision" {
  description = "Conteneurs détenus par Terraform."
  value = {
    prometheus        = docker_container.prometheus.name
    postgres_exporter = docker_container.postgres_exporter.name
  }
}
