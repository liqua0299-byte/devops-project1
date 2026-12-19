#!/usr/bin/env bash
set -uo pipefail

NEW_IMAGE="$1"
REGISTRY="$2"
REGION="$3"
NAME="flask-app"

aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY" || exit 1

# Remember what is running now, for rollback
PREV_IMAGE=$(docker inspect --format '{{.Config.Image}}' "$NAME" 2>/dev/null || true)
echo "Previous image: ${PREV_IMAGE:-none}"

docker pull "$NEW_IMAGE" || exit 1
docker rm -f "$NAME" >/dev/null 2>&1 || true
docker run -d --name "$NAME" --restart unless-stopped -p 80:5000 "$NEW_IMAGE"

# Health check: up to 10 tries, 3 seconds apart
healthy=false
for i in $(seq 1 10); do
  if curl -fs http://localhost/health >/dev/null; then
    healthy=true
    break
  fi
  sleep 3
done

if [ "$healthy" = true ]; then
  echo "Deploy OK: $NEW_IMAGE"
  exit 0
fi

echo "Health check FAILED. Rolling back..."
docker logs --tail 20 "$NAME" || true
docker rm -f "$NAME" || true

if [ -n "$PREV_IMAGE" ]; then
  docker run -d --name "$NAME" --restart unless-stopped -p 80:5000 "$PREV_IMAGE"
  echo "Rolled back to $PREV_IMAGE"
else
  echo "No previous image to roll back to"
fi

exit 1