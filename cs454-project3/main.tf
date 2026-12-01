locals {
  name_prefix = "cs454-${var.environment}"

  api_image   = "cs454-project3-api:1.0" # built locally from ./app before terraform apply
  redis_image = "redis:7-alpine"
}

resource "docker_network" "private" {
  name = "${local.name_prefix}-net"
}

resource "docker_volume" "redis_data" {
  name = "${local.name_prefix}-redis-data"
}

resource "docker_image" "redis" {
  name         = local.redis_image
  keep_locally = true
}

data "docker_image" "api" {
  name = local.api_image
}

resource "docker_container" "redis" {
  name    = "${local.name_prefix}-redis"
  image   = docker_image.redis.image_id
  command = ["redis-server", "--appendonly", "yes"]
  restart = "unless-stopped"

  networks_advanced {
    name = docker_network.private.name
  }

  volumes {
    volume_name    = docker_volume.redis_data.name
    container_path = "/data"
  }

}

resource "docker_container" "api" {
  name    = "${local.name_prefix}-api"
  image   = data.docker_image.api.id
  restart = "unless-stopped"

  env = [
    "SERVICE_NAME=${local.name_prefix}-api",
    "REDIS_HOST=${docker_container.redis.name}",
    "REDIS_PORT=6379",
  ]

  networks_advanced {
    name = docker_network.private.name
  }

  # The only host-published port, bound to loopback only.
  ports {
    internal = 3000
    external = var.host_port
    ip       = "127.0.0.1"
  }
}
