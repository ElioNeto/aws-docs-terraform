#!/bin/bash
set -e

exec > >(tee /var/log/user-data.log|logger -t user-data -s 2>/dev/console) 2>&1

yum update -y
yum install -y docker git awscli jq

systemctl enable docker
systemctl start docker

# Datadog Agent
DD_API_KEY_PARAM="${DD_API_KEY}"
if [ "$DD_API_KEY_PARAM" != "" ]; then
  DD_API_KEY=$(aws ssm get-parameter --name "$DD_API_KEY_PARAM" --with-decryption --query Parameter.Value --output text)
  DD_INSTALL_ONLY=true DD_API_KEY=$DD_API_KEY bash -c "$(curl -L https://s3.amazonaws.com/dd-agent/scripts/install_script_agent7.sh)"
fi

# Pull e run da aplicação
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin ${AWS_ACCOUNT}.dkr.ecr.us-east-1.amazonaws.com

cat <<EOF > /etc/systemd/system/app.service
[Unit]
Description=Frontend App
After=docker.service
Requires=docker.service

[Service]
TimeoutStartSec=0
Restart=always
ExecStartPre=-/usr/bin/docker stop ${APP_NAME}
ExecStartPre=-/usr/bin/docker rm ${APP_NAME}
ExecStart=/usr/bin/docker run --name ${APP_NAME} \
  -p 3000:3000 \
  -e NODE_ENV=${NODE_ENV} \
  -e DB_URL=$(aws ssm get-parameter --name ${SSM_DB_URL} --with-decryption --query Parameter.Value --output text) \
  ${ECR_REPOSITORY}:latest

[Install]
WantedBy=multi-user.target
EOF

systemctl enable app
systemctl start app
