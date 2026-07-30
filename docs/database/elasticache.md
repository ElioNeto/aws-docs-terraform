# Amazon ElastiCache

## O que é?
Serviço gerenciado de **cache in-memory** compatível com Redis e Memcached.

## Características
- **Redis:** Strings, hashes, lists, pub/sub, persistência, clustering
- **Memcached:** Simples, multi-threaded, sem persistência
- **Replicação:** Multi-AZ com failover automático (Redis)
- **Backup:** Snapshots para S3 (Redis)
- **Security:** Criptografia em trânsito e repouso

## Casos de Uso
- Cache de consultas de banco de dados
- Sessões de usuário
- Rankings e contadores
- Pub/sub para mensageria em tempo real
- Rate limiting de APIs

## Exemplo Terraform

```hcl
resource "aws_elasticache_cluster" "cache" {
  cluster_id           = "cache-sessoes"
  engine               = "redis"
  engine_version       = "7.0"
  node_type            = "cache.t3.micro"
  num_cache_nodes      = 1
  parameter_group_name = "default.redis7"
  port                 = 6379
  subnet_group_name    = aws_elasticache_subnet_group.main.name
  security_group_ids   = [aws_security_group.elasticache.id]

  tags = {
    Name = "Cache-Sessoes"
  }
}

resource "aws_elasticache_replication_group" "redis_cluster" {
  replication_group_id = "redis-cluster-prod"
  description         = "Redis cluster em producao"
  node_type           = "cache.r6g.large"
  num_cache_clusters  = 3
  multi_az_enabled    = true
  automatic_failover_enabled = true
  engine              = "redis"
  engine_version      = "7.0"
  port                = 6379

  subnet_group_name  = aws_elasticache_subnet_group.main.name
  security_group_ids = [aws_security_group.elasticache.id]

  snapshot_retention_limit = 7

  tags = {
    Name = "Redis-Cluster-Prod"
  }
}

resource "aws_elasticache_subnet_group" "main" {
  name       = "elasticache-subnet-group"
  subnet_ids = var.private_subnet_ids
}
```
