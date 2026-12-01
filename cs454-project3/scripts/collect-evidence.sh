set -euo pipefail

cd "$(dirname "$0")/.."
EVID="evidence"
PORT1="${PORT1:-8080}"
PORT2="${PORT2:-8081}"
ENVNAME="dev"
API_IMAGE="cs454-project3-api:1.0"
API_CTR="cs454-${ENVNAME}-api"
REDIS_CTR="cs454-${ENVNAME}-redis"

mkdir -p "$EVID"
rm -f "$EVID"/*.txt

log() {
  local file="$EVID/$1"; shift
  ( echo "\$ $*"; eval "$*" 2>&1; rc=$?; echo; exit $rc ) | tee -a "$file"
}
note() { local file="$EVID/$1"; shift; echo "# $*" | tee -a "$file"; }

redis_count() { curl -s "http://localhost:$1/" | grep -o '"redisCount": [0-9]*' | grep -o '[0-9]*$'; }

wait_for_api() {
  for _ in $(seq 1 30); do
    if curl -s "http://localhost:$1/" | grep -q '"redisError": null'; then return 0; fi
    sleep 1
  done
  echo "API on port $1 did not become ready" >&2; return 1
}

write_tfvars() {
  printf 'host_port   = %s\nenvironment = "%s"\n' "$1" "$ENVNAME" > terraform.tfvars
}

for tool in docker terraform curl; do
  command -v "$tool" >/dev/null || { echo "Missing required tool: $tool" >&2; exit 1; }
done

note 00-prereqs-and-versions.txt "Tool versions"
log 00-prereqs-and-versions.txt "terraform version"
log 00-prereqs-and-versions.txt "docker version --format 'Docker client {{.Client.Version}} / server {{.Server.Version}}'"
note 00-prereqs-and-versions.txt "Build the unchanged Exercise 03 app image (prerequisite, outside Terraform)"
log 00-prereqs-and-versions.txt "docker build -q -t $API_IMAGE ./app"
log 00-prereqs-and-versions.txt "docker image ls $API_IMAGE"

write_tfvars "$PORT1"
note 01-init-fmt-validate.txt "terraform.tfvars used for the first apply:"
log 01-init-fmt-validate.txt "cat terraform.tfvars"
log 01-init-fmt-validate.txt "terraform init -no-color"
log 01-init-fmt-validate.txt "terraform fmt -recursive"
log 01-init-fmt-validate.txt "terraform fmt -check -recursive && echo 'fmt check passed'"
log 01-init-fmt-validate.txt "terraform validate -no-color"

log 02-plan.txt "terraform plan -no-color"

log 03-apply.txt "terraform apply -auto-approve -no-color"
log 03-apply.txt "terraform output -no-color"

wait_for_api "$PORT1"
note 04-http-test.txt "Three requests: redisCount increments and redisError is null, so the API talks to Redis"
for _ in 1 2 3; do log 04-http-test.txt "curl -s http://localhost:$PORT1/"; done
note 04-http-test.txt "Only the API publishes a host port. Redis has no host binding:"
log 04-http-test.txt "docker ps --filter name=cs454-$ENVNAME --format 'table {{.Names}}\t{{.Image}}\t{{.Ports}}'"
log 04-http-test.txt "docker port $REDIS_CTR || true"
log 04-http-test.txt "echo \"redis published ports: [\$(docker port $REDIS_CTR)] (empty = not published)\""

note 05-state-list.txt "Resources Terraform believes it owns"
log 05-state-list.txt "terraform state list"

write_tfvars "$PORT2"
note 06-change-plan.txt "Changed host_port in terraform.tfvars from $PORT1 to $PORT2:"
log 06-change-plan.txt "cat terraform.tfvars"
log 06-change-plan.txt "terraform plan -no-color -out=change.tfplan"

log 07-change-apply.txt "terraform apply -no-color change.tfplan"
rm -f change.tfplan
log 07-change-apply.txt "terraform output -no-color api_url"
wait_for_api "$PORT2"
log 07-change-apply.txt "curl -s http://localhost:$PORT2/"
log 07-change-apply.txt "curl -s --max-time 3 http://localhost:$PORT1/ || echo 'old port $PORT1 no longer answers (expected)'"
log 07-change-apply.txt "docker ps --filter name=cs454-$ENVNAME --format 'table {{.Names}}\t{{.ID}}\t{{.Ports}}'"

F=08-persistence.txt
curl -s "http://localhost:$PORT2/" >/dev/null
BEFORE_COUNT="$(redis_count "$PORT2")"
API_ID_BEFORE="$(docker inspect -f '{{.Id}}' "$API_CTR")"
REDIS_ID_BEFORE="$(docker inspect -f '{{.Id}}' "$REDIS_CTR")"
note $F "BEFORE: redisCount=$BEFORE_COUNT"
note $F "BEFORE: api container id   = $API_ID_BEFORE"
note $F "BEFORE: redis container id = $REDIS_ID_BEFORE"
log $F "docker volume inspect -f '{{.Name}} created {{.CreatedAt}}' cs454-$ENVNAME-redis-data"

log $F "terraform apply -auto-approve -no-color -replace=docker_container.api"

wait_for_api "$PORT2"
API_ID_AFTER="$(docker inspect -f '{{.Id}}' "$API_CTR")"
REDIS_ID_AFTER="$(docker inspect -f '{{.Id}}' "$REDIS_CTR")"
log $F "curl -s http://localhost:$PORT2/"
AFTER_COUNT="$(redis_count "$PORT2")"
note $F "AFTER:  redisCount=$AFTER_COUNT (new API process: localCount restarted, hostname changed)"
note $F "AFTER:  api container id   = $API_ID_AFTER"
note $F "AFTER:  redis container id = $REDIS_ID_AFTER"
log $F "docker volume inspect -f '{{.Name}} created {{.CreatedAt}}' cs454-$ENVNAME-redis-data"
if [ "$API_ID_BEFORE" != "$API_ID_AFTER" ] && [ "$REDIS_ID_BEFORE" = "$REDIS_ID_AFTER" ] && [ "$AFTER_COUNT" -gt "$BEFORE_COUNT" ]; then
  note $F "RESULT: PASS. API container replaced, Redis container and volume unchanged, count continued ($BEFORE_COUNT -> $AFTER_COUNT)"
else
  note $F "RESULT: CHECK MANUALLY. Expected API replaced, Redis unchanged, and count to increase"
fi

log 09-destroy.txt "terraform destroy -auto-approve -no-color"
note 09-destroy.txt "Verification: Terraform state and Docker should show no managed resources left"
log 09-destroy.txt "terraform state list; echo \"(state entries: \$(terraform state list | wc -l | tr -d ' '))\""
log 09-destroy.txt "docker ps -a --filter name=cs454-$ENVNAME --format '{{.Names}}'; echo '(containers listed above; none expected)'"
log 09-destroy.txt "docker network ls --filter name=cs454-$ENVNAME --format '{{.Name}}'; echo '(networks listed above; none expected)'"
log 09-destroy.txt "docker volume ls --filter name=cs454-$ENVNAME --format '{{.Name}}'; echo '(volumes listed above; none expected, so Redis data was deleted)'"
note 09-destroy.txt "Images not deleted by destroy (redis keep_locally=true; API image is an unmanaged data source):"
log 09-destroy.txt "docker image ls --format '{{.Repository}}:{{.Tag}}' | grep -E 'redis:7-alpine|cs454-project3-api:1.0' || true"

write_tfvars "$PORT1"
echo
echo "Done. Evidence written to $EVID/:"
ls -1 "$EVID"