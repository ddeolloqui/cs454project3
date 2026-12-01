# Project 3: Terraform Infrastructure (CS 454)

David deOlloqui · Fall 2026

Terraform (Docker provider) runs the unchanged Exercise 03 API and Redis locally. It manages an API container, a Redis container, a private network, a named Redis volume, and one configurable host port.

## Versions
- Terraform 1.9.8, provider `kreuzwerker/docker` 4.6.0
- Docker Desktop 29.8.0, Windows 11, Git Bash

**Windows note:** Smart App Control blocks the provider binary, so I ran Terraform in its official container:
```bash
terraform() { MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W)":/work -w /work \
  -v /var/run/docker.sock:/var/run/docker.sock hashicorp/terraform:1.9.8 "$@"; }
export -f terraform
```

## Setup
```bash
docker build -t cs454-project3-api:1.0 ./app
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform validate
terraform apply
curl http://localhost:8080/
```

## Teardown
```bash
terraform destroy
```

## Evidence
Run `bash scripts/collect-evidence.sh`. It runs the whole lifecycle and saves the output of each step to `evidence/`.

## Architecture
```text
localhost:<host_port>
        |
        v
  API container (:3000) ---- private network cs454-dev-net ---- Redis container (no host port)
                                                                      |
                                                            volume cs454-dev-redis-data (/data)
```
The API finds Redis by container name through `REDIS_HOST`. That reference also makes Terraform create Redis first.

## Part B: Controlled change
- Variables: `host_port` and `environment`. Outputs: `api_url` plus the resource names.
- I changed `host_port` from 8080 to 8081. Terraform **replaced** only the API container (1 to add, 1 to destroy), because Docker can't change a container's published ports in place. Redis, the network, and the volume were untouched.

## Part C: State and persistence
- `terraform state list` shows the 5 managed resources (2 containers, network, volume, Redis image) plus a read-only lookup of the app image.
- Replacing only the API container (`terraform apply -replace=docker_container.api`) kept the Redis container and volume, and the count continued from 8 to 11.
- **Testing Redis durability:** replace the Redis container itself (`-replace=docker_container.redis`), then check that the count continues and isn't reset.
- **Configuration vs. state:** the `.tf` files describe what *should* exist, and the state file records what Terraform *actually* created.
- **Manual changes:** if something is changed outside Terraform, the next `plan` detects the drift and tries to change it back to match the config.
- **Destroy:** removes the containers, network, and volume. Because Terraform manages the volume, **the Redis data is deleted**. Images are kept.

## Part D: Terraform vs. Compose
Compose is quick for running containers locally but keeps no state. Terraform has `plan` to preview changes, a state file to track what it owns and detect drift, and the same workflow works for cloud infrastructure.

| Local | Cloud concept | AWS | Azure |
|---|---|---|---|
| API container | Container workload | ECS Fargate | Container Apps |
| Private network | Network isolation | VPC + private subnet | VNet + subnet |
| Redis volume | Persistent storage | EBS / ElastiCache | Azure Disk / Azure Cache for Redis |
| host_port | External endpoint | Load Balancer | Container Apps ingress |

## Sources
- UAH CS 454 Exercise 03, Exercise 06, project-3-starter
- Terraform and Docker provider documentation
- I used Claude (Anthropic) to help write the Terraform files, script, and README. I ran everything myself.