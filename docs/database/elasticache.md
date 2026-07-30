# Amazon ElastiCache

## O que é?

ElastiCache fornece caches in-memory gerenciados — Redis e Memcached. Reduz latência de acesso a dados armazenados em banco, sessões e páginas frequentemente acessadas.

## Redis vs Memcached

| Característica | Redis | Memcached |
|---|---|---|
| **Estruturas** | Strings, hashes, lists, sets, sorted sets, streams | Apenas strings |
| **Persistência** | RDB (snapshot) + AOF (log) | Nenhuma |
| **Replicação** | Multi-AZ com failover automático | Apenas sharding |
| **Cluster** | Até 500 nós (sharding) | Até 20 nós |
| **Pub/Sub** | Sim | Não |
| **Lua scripting** | Sim | Não |
| **Backup** | Snapshot para S3 | Não |
| **TTL** | Sim (segundos, milissegundos) | Sim |
| **Criptografia** | Em repouso e trânsito | Trânsito |
| **Caso de uso** | 95% dos casos | Cache simples, key-value |

Se você não sabe qual escolher, escolha Redis.

## Redis Modos

### Single-Node (dev)

```hcl
resource "aws_elasticache_cluster" "dev" {
  cluster_id           = "cache-dev"
  engine               = "redis"
  engine_version       = "7.1"
  node_type            = "cache.t3.micro"
  num_cache_nodes      = 1
  parameter_group_name = "default.redis7"
  port                 = 6379
  subnet_group_name    = aws_elasticache_subnet_group.main.name
  security_group_ids   = [aws_security_group.redis.id]

  tags = { Name = "Redis-Dev" }
}
```

### Cluster + Replicação (produção)

```hcl
resource "aws_elasticache_replication_group" "prod" {
  replication_group_id = "redis-prod"
  description         = "Redis cluster em produção"
  engine              = "redis"
  engine_version      = "7.1"
  node_type           = "cache.r6g.large"
  num_cache_clusters  = 3

  # HA
  multi_az_enabled           = true
  automatic_failover_enabled = true

  # Segurança
  port                        = 6379
  transit_encryption_enabled  = true
  at_rest_encryption_enabled  = true
  auth_token                  = var.redis_auth_token

  # Backup
  snapshot_retention_limit = 7
  snapshot_window          = "03:00-04:00"
  maintenance_window       = "mon:04:00-mon:05:00"

  # Sharding (cluster mode)
  cluster_mode {
    num_node_groups         = 3      # 3 shards
    replicas_per_node_group = 2      # 2 réplicas cada = 9 nós total
  }

  subnet_group_name  = aws_elasticache_subnet_group.main.name
  security_group_ids = [aws_security_group.redis.id]

  tags = { Name = "Redis-Cluster-Prod" }
}

resource "aws_elasticache_subnet_group" "main" {
  name       = "redis-subnet-group"
  subnet_ids = var.private_subnet_ids
}

resource "aws_security_group" "redis" {
  name        = "redis-sg"
  description = "Redis access from app"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 6379
    to_port         = 6379
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]
    description     = "Redis from application"
  }
}
```

## Parâmetros Customizados

```hcl
resource "aws_elasticache_parameter_group" "redis7" {
  name   = "redis7-custom"
  family = "redis7"

  parameter {
    name  = "maxmemory-policy"
    value = "allkeys-lru"  # ou allkeys-lfu, volatile-ttl
  }

  parameter {
    name  = "timeout"
    value = "300"
  }

  parameter {
    name  = "activerehashing"
    value = "yes"
  }
}
```

**maxmemory-policy:**

| Policy | Comportamento |
|---|---|
| `noeviction` | Retorna erro se memória acabar (padrão) |
| `allkeys-lru` | Remove as chaves menos usadas recentemente (recomendado para cache) |
| `volatile-lru` | Remove chaves com TTL menos usadas |
| `allkeys-lfu` | Remove as chaves menos frequentemente usadas |
| `volatile-ttl` | Remove chaves com TTL mais próximo do fim |

## Monitoramento

```hcl
resource "aws_cloudwatch_metric_alarm" "redis_memory" {
  alarm_name          = "redis-memoria"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "DatabaseMemoryUsagePercentage"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Average"
  threshold           = 80

  dimensions = {
    CacheClusterId = aws_elasticache_cluster.dev.cluster_id
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

## Preços

| Node Type | vCPU | RAM | Custo/hora | Custo/mês |
|---|---|---|---|---|
| cache.t3.micro | 2 | 0.5 GB | $0.017 | $12.41 |
| cache.t3.small | 2 | 1 GB | $0.034 | $24.82 |
| cache.t3.medium | 2 | 3 GB | $0.069 | $50.37 |
| cache.r6g.large | 2 | 13 GB | $0.169 | $123.37 |
| cache.r6g.xlarge | 4 | 26 GB | $0.338 | $246.74 |
| cache.r6g.2xlarge | 8 | 52 GB | $0.676 | $493.48 |

**Cluster de 9 nós (r6g.large, 3 shards × 3 réplicas):** ~$1.110/mês

## Backup e Restore

```bash
# Criar snapshot manual
aws elasticache create-snapshot \
  --replication-group-id redis-prod \
  --snapshot-name backup-2024-01-01

# Restaurar a partir de snapshot
aws elasticache create-cluster \
  --cluster-id restored-cluster \
  --snapshot-name backup-2024-01-01 \
  --node-type cache.r6g.large
```

## Boas Práticas

1. **Redis** em vez de Memcached (a menos que você só precise de cache key-value)
2. **Cluster mode** para > 50 GB ou > 100k ops/s
3. **Multi-AZ** obrigatório em produção
4. **Criptografia** habilitada (em trânsito e repouso)
5. **Auth token** para proteger acesso não autorizado
6. **maxmemory-policy = allkeys-lru** para cache (não use noeviction)
7. **Monitorar** DatabaseMemoryUsagePercentage (alarme em 80%)
8. **Backup automático** com retenção de 7 dias
