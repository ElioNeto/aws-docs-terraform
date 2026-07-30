# Amazon ElastiCache

## O que é?
Serviço gerenciado de **cache in-memory** compatível com Redis e Memcached.

## Redis vs Memcached

| Característica | Redis | Memcached |
|---|---|---|
| **Estruturas** | Strings, hashes, lists, sets, sorted sets | Apenas strings |
| **Persistência** | Sim (RDB/AOF) | Não |
| **Replicação** | Multi-AZ com failover | Apenas sharding |
| **Pub/Sub** | Sim | Não |
| **Lua scripting** | Sim | Não |
| **Backup** | Snapshots para S3 | Não |
| **Cluster mode** | Sim (até 500 nós) | Sim (auto discovery) |

## Redis Cluster (Produção)

```hcl
resource "aws_elasticache_replication_group" "redis" {
  replication_group_id = "redis-prod"
  description         = "Redis cluster para sessões e cache"
  engine              = "redis"
  engine_version      = "7.0"
  node_type           = "cache.r6g.large"
  num_cache_clusters  = 3

  # Alta disponibilidade
  multi_az_enabled              = true
  automatic_failover_enabled    = true

  # Security
  port                = 6379
  transit_encryption_enabled  = true
  at_rest_encryption_enabled  = true

  subnet_group_name  = aws_elasticache_subnet_group.main.name
  security_group_ids = [aws_security_group.redis.id]

  # Backup
  snapshot_retention_limit = 7
  snapshot_window          = "03:00-04:00"
  maintenance_window       = "mon:04:00-mon:05:00"

  # Cluster mode (data sharding)
  cluster_mode {
    num_node_groups         = 3
    replicas_per_node_group = 1
  }

  tags = { Name = "Redis-Cluster" }
}

resource "aws_elasticache_subnet_group" "main" {
  name       = "redis-subnet-group"
  subnet_ids = var.private_subnet_ids
}
```

## Redis Cache Simples (Dev)

```hcl
resource "aws_elasticache_cluster" "cache" {
  cluster_id           = "cache-dev"
  engine               = "redis"
  engine_version       = "7.0"
  node_type            = "cache.t3.micro"
  num_cache_nodes      = 1
  parameter_group_name = "default.redis7"
  port                 = 6379

  subnet_group_name  = aws_elasticache_subnet_group.main.name
  security_group_ids = [aws_security_group.redis.id]
}
```

## Memcached

```hcl
resource "aws_elasticache_cluster" "memcached" {
  cluster_id           = "memcached-cluster"
  engine               = "memcached"
  engine_version       = "1.6"
  node_type            = "cache.t3.medium"
  num_cache_nodes      = 2
  az_mode              = "cross-az"
  port                 = 11211
}
```

## Security Group

```hcl
resource "aws_security_group" "redis" {
  name        = "redis-sg"
  description = "Redis access"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 6379
    to_port         = 6379
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]
  }
}
```

## Monitoramento

```hcl
resource "aws_cloudwatch_metric_alarm" "redis_cpu" {
  alarm_name          = "redis-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "EngineCPUUtilization"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Average"
  threshold           = 80

  dimensions = {
    CacheClusterId = aws_elasticache_cluster.cache.cluster_id
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

## Parâmetros Customizados

```hcl
resource "aws_elasticache_parameter_group" "redis7" {
  name   = "redis7-custom"
  family = "redis7"

  parameter {
    name  = "timeout"
    value = "300"
  }

  parameter {
    name  = "maxmemory-policy"
    value = "allkeys-lru"
  }
}
```

## Preços

| Node Type | vCPU | Memória | Preço/hora |
|---|---|---|---|
| cache.t3.micro | 2 | 0.5 GB | $0.017 |
| cache.t3.medium | 2 | 3 GB | $0.069 |
| cache.r6g.large | 2 | 13 GB | $0.169 |
| cache.r6g.xlarge | 4 | 26 GB | $0.338 |

## Casos de Uso por Estrutura Redis

| Estrutura | Uso |
|---|---|
| **String** | Cache simples, sessões, rate limiting |
| **Hash** | Objetos (perfil de usuário, carrinho) |
| **List** | Filas, histórico recente |
| **Set** | Tags, likes, relacionamentos |
| **Sorted Set** | Leaderboards, rankings |
| **Pub/Sub** | Notificações em tempo real |

## Boas Práticas

- **Redis** para 95% dos casos (Memcached apenas para cache muito simples)
- **Cluster mode** para dados > 50 GB ou throughput > 100k ops/s
- **Multi-AZ** obrigatório em produção (failover automático)
- **Criptografia** habilitada em trânsito e repouso
- **Backup automático** para Redis (snapshot diário)
- **Monitoramento** de `CacheHits` vs `CacheMisses` (hit ratio > 90%)
- **Evite** `FLUSHALL` em produção (use TTL para expiração natural)
