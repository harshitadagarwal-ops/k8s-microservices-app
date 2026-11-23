#!/usr/bin/env bash
# Push dast-auth-app source to the EC2 instance and build/run it with Docker.
# Run this after `terraform apply` has created the instance and it has had
# ~30-60s to finish the Docker install from user-data.
set -euo pipefail
cd "$(dirname "$0")"

PUBLIC_IP="$(terraform output -raw public_ip)"
KEY_FILE="./dast-auth-lab-key.pem"
APP_DIR="../../dast-auth-app"
REMOTE_DIR="/opt/dast-auth-app"

echo ">> Target: ec2-user@${PUBLIC_IP}"

echo ">> Waiting for SSH..."
for i in $(seq 1 30); do
  if ssh -i "$KEY_FILE" -o StrictHostKeyChecking=no -o ConnectTimeout=5 \
      "ec2-user@${PUBLIC_IP}" "echo ok" 2>/dev/null; then
    break
  fi
  sleep 5
done

echo ">> Copying app source..."
scp -i "$KEY_FILE" -o StrictHostKeyChecking=no -r \
  "$APP_DIR"/* "ec2-user@${PUBLIC_IP}:${REMOTE_DIR}/"

echo ">> Building and running container..."
ssh -i "$KEY_FILE" -o StrictHostKeyChecking=no "ec2-user@${PUBLIC_IP}" bash -s <<'EOF'
set -euo pipefail
source /etc/dast-auth-app.env
cd /opt/dast-auth-app
sudo docker build -t dast-auth-app:latest .
sudo docker rm -f dast-auth-app 2>/dev/null || true
sudo docker run -d --name dast-auth-app \
  --restart unless-stopped \
  -p "${APP_PORT}:8080" \
  -v /opt/dast-auth-app/data:/data \
  dast-auth-app:latest
sudo docker ps --filter name=dast-auth-app
EOF

echo ">> DONE. App should be reachable at: http://${PUBLIC_IP}:$(grep APP_PORT <<< "$(ssh -i "$KEY_FILE" -o StrictHostKeyChecking=no ec2-user@${PUBLIC_IP} cat /etc/dast-auth-app.env)" | cut -d= -f2)/health"
