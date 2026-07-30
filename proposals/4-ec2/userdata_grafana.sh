#!/bin/bash
set -e

yum update -y
yum install -y wget tar

# Download Grafana
wget https://dl.grafana.com/oss/release/grafana-${GRAFANA_VERSION}.linux-amd64.tar.gz
tar -zxvf grafana-${GRAFANA_VERSION}.linux-amd64.tar.gz
mv grafana-${GRAFANA_VERSION} /opt/grafana

cat <<EOF > /etc/systemd/system/grafana.service
[Unit]
Description=Grafana
After=network.target

[Service]
ExecStart=/opt/grafana/bin/grafana-server --homepath=/opt/grafana
Restart=always
User=root

[Install]
WantedBy=multi-user.target
EOF

# Configurar datasource Datadog via plugin
/opt/grafana/bin/grafana-cli plugins install grafana-datadog-datasource

cat <<EOF > /opt/grafana/conf/provisioning/datasources/datasource.yaml
apiVersion: 1
datasources:
  - name: Prometheus
    type: prometheus
    url: http://localhost:9090
    access: proxy
  - name: CloudWatch
    type: cloudwatch
    access: proxy
    jsonData:
      authType: default
      defaultRegion: us-east-1
  - name: Datadog
    type: grafana-datadog-datasource
    access: proxy
    jsonData:
      site: datadoghq.com
    secureJsonData:
      apiKey: $(aws ssm get-parameter --name ${DD_API_KEY} --with-decryption --query Parameter.Value --output text)
EOF

cat <<EOF > /opt/grafana/conf/grafana.ini
[server]
http_port = 3000
domain = grafana.${DOMAIN}

[security]
admin_user = admin
admin_password = ${ADMIN_PASSWORD}

[auth.anonymous]
enabled = false
EOF

systemctl enable grafana
systemctl start grafana
