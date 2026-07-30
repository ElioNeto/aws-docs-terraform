# Amazon OpenSearch Service

## O que é?
Sucessor do Amazon Elasticsearch. Serviço para **busca, monitoramento e análise de logs** em tempo real.

## Características
- **Full-text search:** Análise de texto, fuzzy search
- **Dashboards:** Kibana integrado para visualização
- **Alerting:** Alertas baseados em queries
- **Anomaly Detection:** ML para detecção de anomalias
- **Cross-cluster search:** Busca em múltiplos clusters

## Casos de Uso
- Centralização de logs (ELK Stack)
- Aplicações de busca (e-commerce, conteúdo)
- Monitoramento de infraestrutura
- Análise de segurança (SIEM)
- Search em documentos

## Exemplo Terraform

```hcl
resource "aws_opensearch_domain" "logs" {
  domain_name    = "logs-aplicacao"
  engine_version = "OpenSearch_2.5"

  cluster_config {
    instance_type  = "r6g.large.search"
    instance_count = 3

    dedicated_master_enabled = true
    dedicated_master_type    = "r6g.large.search"
    dedicated_master_count   = 3
  }

  ebs_options {
    ebs_enabled = true
    volume_size = 100
    volume_type = "gp3"
  }

  node_to_node_encryption {
    enabled = true
  }

  encrypt_at_rest {
    enabled = true
  }

  domain_endpoint_options {
    enforce_https       = true
    tls_security_policy = "Policy-Min-TLS-1-2-2019-07"
  }

  log_publishing_options {
    cloudwatch_log_group_arn = aws_cloudwatch_log_group.opensearch.arn
    log_type                = "INDEX_SLOW_LOGS"
  }

  advanced_security_options {
    enabled                        = true
    internal_user_database_enabled = true
    master_user_options {
      master_user_name     = "admin"
      master_user_password = var.opensearch_password
    }
  }

  tags = {
    Name = "OpenSearch-Logs"
  }
}
```
