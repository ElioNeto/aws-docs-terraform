#!/bin/bash
set -e

yum update -y
yum install -y docker awscli jq
systemctl enable docker
systemctl start docker

DB_URL=$(aws ssm get-parameter --name ${SSM_DB_URL} --with-decryption --query Parameter.Value --output text)

docker run -d --name scraper \
  -e DB_URL=$DB_URL \
  -e QUEUE_URL=${QUEUE_URL} \
  -e S3_BUCKET=${S3_BUCKET} \
  -e TARGETS="${TARGETS}" \
  --restart always \
  ${ECR_SCRAPER_IMAGE}:latest python scraper.py
