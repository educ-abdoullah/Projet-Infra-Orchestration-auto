terraform {
  required_version = "~> 1.16.6"
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "= 4.6.0"
    }
  }
}

provider "docker" {
  host = var.docker_host
}

locals {
  prometheus_config = fileexists("../monitoring/prometheus/prometheus.yml") ? "../monitoring/prometheus" : "../.runtime/prometheus"
  prometheus_path   = abspath(local.prometheus_config)
  # Docker Desktop renvoie le chemin Linux pour les montages de répertoires.
  prometheus_mount = can(regex("^[A-Za-z]:/", local.prometheus_path)) ? "/run/desktop/mnt/host/${lower(substr(local.prometheus_path, 0, 1))}${substr(local.prometheus_path, 2, -1)}" : local.prometheus_path
}

resource "docker_network" "data" {
  name     = "${var.project_prefix}-data"
  driver   = "bridge"
  internal = true
}

resource "docker_network" "monitoring" {
  name   = "${var.project_prefix}-monitoring"
  driver = "bridge"
}

resource "docker_volume" "prometheus" {
  name = "${var.project_prefix}-prometheus"
}

resource "docker_image" "prometheus" {
  name         = "prom/prometheus:v3.15.0"
  keep_locally = true
}

resource "docker_image" "postgres_exporter" {
  name         = "prometheuscommunity/postgres-exporter:v0.20.1"
  keep_locally = true
}

resource "docker_container" "prometheus" {
  name    = "${var.project_prefix}-prometheus"
  image   = docker_image.prometheus.image_id
  restart = "unless-stopped"
  command = [
    "--config.file=/etc/prometheus/prometheus.yml",
    "--storage.tsdb.path=/prometheus",
  ]

  networks_advanced {
    name    = docker_network.monitoring.name
    aliases = ["prometheus"]
  }

  mounts {
    type      = "bind"
    source    = local.prometheus_mount
    target    = "/etc/prometheus"
    read_only = true
  }

  mounts {
    type   = "volume"
    source = docker_volume.prometheus.name
    target = "/prometheus"
  }

  ports {
    internal = 9090
    external = var.prometheus_host_port
    ip       = "127.0.0.1"
  }
}

resource "docker_container" "postgres_exporter" {
  name    = "${var.project_prefix}-postgres-exporter"
  image   = docker_image.postgres_exporter.image_id
  restart = "unless-stopped"

  env = [
    "DATA_SOURCE_URI=${var.ventes_db_host}:${var.ventes_db_port}/${var.ventes_db_name}?sslmode=disable",
    "DATA_SOURCE_USER=${var.ventes_exporter_user}",
    "DATA_SOURCE_PASS_FILE=/run/secrets/postgres_exporter.pass",
  ]

  networks_advanced {
    name = docker_network.data.name
  }

  networks_advanced {
    name    = docker_network.monitoring.name
    aliases = ["postgres-exporter"]
  }

  mounts {
    type      = "bind"
    source    = abspath("../.secrets/postgres_exporter.pass")
    target    = "/run/secrets/postgres_exporter.pass"
    read_only = true
  }
}
