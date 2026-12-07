#!/bin/sh
# Promeut exactement le digest testé, en conservant la configuration ECS existante.
set -eu
: "${RELEASE_IMAGE:?Image de release manquante}"
: "${ECS_CLUSTER:?Cluster manquant}"
: "${ECS_SERVICE:?Service manquant}"
: "${ECS_CONTAINER:?Nom du conteneur manquant}"
: "${HEALTH_URL:?URL de santé manquante}"
printf '%s\n' "$RELEASE_IMAGE" | grep -Eq '@sha256:[0-9a-f]{64}$'
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
aws ecs describe-services --cluster "$ECS_CLUSTER" --services "$ECS_SERVICE" > "$WORK/service.json"
# Refuser une infrastructure non préparée ou un autre déploiement en cours.
jq -e '.services[0] | .status == "ACTIVE" and .deploymentController.type == "ECS" and ((.deploymentConfiguration.strategy // "ROLLING") == "ROLLING") and .desiredCount >= 2 and .runningCount == .desiredCount and .deploymentConfiguration.minimumHealthyPercent == 100 and .deploymentConfiguration.maximumPercent == 200 and .deploymentConfiguration.deploymentCircuitBreaker.enable == true and .deploymentConfiguration.deploymentCircuitBreaker.rollback == true and (.deployments | length == 1) and .deployments[0].rolloutState == "COMPLETED"' "$WORK/service.json" >/dev/null
PREVIOUS=$(jq -er '.services[0].taskDefinition' "$WORK/service.json")
aws ecs describe-task-definition --task-definition "$PREVIOUS" --query taskDefinition > "$WORK/task.json"
# Retirer les propriétés calculées par AWS, non acceptées à la création.
jq --arg name "$ECS_CONTAINER" --arg image "$RELEASE_IMAGE" '
  if ([.containerDefinitions[] | select(.name == $name)] | length) != 1 then error("Conteneur introuvable") else . end
  | del(.taskDefinitionArn,.revision,.status,.requiresAttributes,.compatibilities,.registeredAt,.registeredBy,.deregisteredAt)
  | .containerDefinitions |= map(if .name == $name then .image = $image else . end)
' "$WORK/task.json" > "$WORK/new-task.json"
NEW=$(aws ecs register-task-definition --cli-input-json "file://$WORK/new-task.json" --query 'taskDefinition.taskDefinitionArn' --output text)
echo "Déploiement : $PREVIOUS -> $NEW"
aws ecs update-service --cluster "$ECS_CLUSTER" --service "$ECS_SERVICE" --task-definition "$NEW" >/dev/null
if ! aws ecs wait services-stable --cluster "$ECS_CLUSTER" --services "$ECS_SERVICE"; then
  echo 'ECS non stabilisé : vérifier les événements et le circuit breaker.' >&2
  exit 1
fi
aws ecs describe-services --cluster "$ECS_CLUSTER" --services "$ECS_SERVICE" > "$WORK/after.json"
# Le waiter peut réussir après un rollback : vérifier la révision réellement active.
jq -e --arg task "$NEW" '.services[0] | .taskDefinition == $task and .runningCount == .desiredCount and (.deployments | length == 1) and .deployments[0].rolloutState == "COMPLETED"' "$WORK/after.json" >/dev/null || { echo 'Révision attendue non active (rollback possible)'; exit 1; }
# Contrôle applicatif : un endpoint Actuator accessible depuis le runner est attendu.
if ! HEALTH=$(curl --fail --silent --show-error --retry 5 --retry-delay 3 --connect-timeout 5 --max-time 15 "$HEALTH_URL") || ! printf '%s' "$HEALTH" | jq -e '.status == "UP"' >/dev/null; then
  echo 'Smoke test KO : retour à la révision précédente.' >&2
  aws ecs update-service --cluster "$ECS_CLUSTER" --service "$ECS_SERVICE" --task-definition "$PREVIOUS" >/dev/null
  aws ecs wait services-stable --cluster "$ECS_CLUSTER" --services "$ECS_SERVICE"
  aws ecs describe-services --cluster "$ECS_CLUSTER" --services "$ECS_SERVICE" | jq -e --arg task "$PREVIOUS" '.services[0] | .taskDefinition == $task and .deployments[0].rolloutState == "COMPLETED"' >/dev/null
  exit 1
fi
echo 'Déploiement et smoke test réussis.'
