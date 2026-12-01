output "api_url" {
  description = "Usable local HTTP endpoint for the API."
  value       = "http://localhost:${var.host_port}"
}

output "api_container_name" {
  description = "Name of the API container."
  value       = docker_container.api.name
}

output "redis_container_name" {
  description = "Name of the Redis container (not published to the host)."
  value       = docker_container.redis.name
}

output "redis_volume_name" {
  description = "Named Docker volume holding Redis data."
  value       = docker_volume.redis_data.name
}

output "network_name" {
  description = "Private Docker network shared by the API and Redis."
  value       = docker_network.private.name
}
