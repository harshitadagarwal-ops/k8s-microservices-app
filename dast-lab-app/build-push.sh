#!/usr/bin/env bash
# Build + push the DAST lab login app image (multi-arch amd64+arm64).
set -euo pipefail
REG=105673693246.dkr.ecr.us-east-1.amazonaws.com
cd "$(dirname "$0")"
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin "$REG"
docker buildx create --name multiarch --use 2>/dev/null || docker buildx use multiarch
docker buildx inspect --bootstrap
docker buildx build --platform linux/amd64,linux/arm64 \
  -t "$REG/dast-lab/login-app:latest" --push .
echo ">> DONE"
