#!/bin/bash
set -e

yum update -y
yum install -y docker git awscli jq python3.12
systemctl enable docker
systemctl start docker

# Datadog Agent
DD_API_KEY=$(aws ssm get-parameter --name ${DD_API_KEY} --with-decryption --query Parameter.Value --output text)
DD_INSTALL_ONLY=true DD_API_KEY=$DD_API_KEY bash -c "$(curl -L https://s3.amazonaws.com/dd-agent/scripts/install_script_agent7.sh)"

# Iniciar múltiplos workers Python como processos
DB_URL=$(aws ssm get-parameter --name ${SSM_DB_URL} --with-decryption --query Parameter.Value --output text)

for i in $(seq 1 ${WORKER_COUNT}); do
  cat <<EOF > /etc/systemd/system/worker-$i.service
[Unit]
Description=Python Worker $i
After=docker.service

[Service]
WorkingDirectory=/opt/workers
ExecStart=/usr/bin/docker run --name worker-$i \
  -e DB_URL=$DB_URL \
  -e QUEUE_URL=${QUEUE_URL} \
  -e S3_BUCKET=${S3_BUCKET} \
  -e WORKER_ID=$i \
  ${ECR_WORKER_IMAGE}:latest python worker.py
Restart=always
EOF
  systemctl enable worker-$i
  systemctl start worker-$i
done
