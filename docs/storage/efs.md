# Amazon EFS (Elastic File System)

## O que é?

EFS é um sistema de arquivos compartilhado (NFSv4.1/v4.2) totalmente gerenciado. Múltiplas instâncias EC2, ECS e EKS podem ler/escrever no mesmo arquivo simultaneamente — como um NAS na nuvem.

Diferente de EBS (um disco por instância), o EFS é compartilhado. Diferente de S3 (objetos via API REST), o EFS usa o protocolo NFS padrão e parece um disco local.

## Arquitetura

EFS é um serviço regional. Os dados são armazenados em múltiplas AZs (padrão) ou em uma única AZ.

```
VPC us-east-1
├── AZ us-east-1a
│   └── Mount Target (ENI) ← 10.0.10.x
│       └── app-server-1 → /mnt/efs
├── AZ us-east-1b
│   └── Mount Target (ENI) ← 10.0.11.x
│       └── app-server-2 → /mnt/efs
└── AZ us-east-1c
    └── Mount Target (ENI) ← 10.0.12.x
```

Cada AZ tem um **Mount Target** (ENI com IP privado). Instâncias acessam o mesmo filesystem via NFS.

## Performance Modes

| Mode | Latência | Throughput | Cenário |
|---|---|---|---|
| **General Purpose** | ~5-10 ms | 50 MB/s por TB | CMS, home directories, web apps |
| **Max I/O** | ~20-30 ms | 1 GB/s por TB | HPC, big data, processamento mídia |

**General Purpose** atende 95% dos casos. Max I/O apenas para workloads que precisam de throughput extremo e toleram latência maior.

## Throughput Modes

### Bursting (padrão)

O throughput escala com o storage:

| Storage | Throughput burst | Throughput contínuo |
|---|---|---|
| 100 GB | 100 MB/s | 5 MB/s |
| 1 TB | 500 MB/s | 50 MB/s |
| 10 TB | 500 MB/s | 500 MB/s |

**Créditos:** EFS acumula créditos quando usa menos que a taxa burst. Consome créditos quando precisa de mais.

**Regra prática:** Se seu filesystem tem > 1 TB, bursting é suficiente.

### Provisioned

Você define o throughput independentemente do storage:

```hcl
resource "aws_efs_file_system" "fast" {
  throughput_mode = "provisioned"
  provisioned_throughput_in_mibps = 1000  # 1 GB/s
}
```

**Custo:** $6.00/MBps/mês provisionado.

### Elastic

Escala automaticamente com a carga:

```hcl
resource "aws_efs_file_system" "elastic" {
  throughput_mode = "elastic"
}
```

**Custo:** $0.06/GB-mês + $0.03/GB do throughput usado.

## Classes de Storage

| Classe | Preço/GB | Acesso | Durabilidade |
|---|---|---|---|
| **Standard** | $0.30 | Frequente | Multi-AZ |
| **Standard-IA** | $0.025 | Infrequente | Multi-AZ |
| **One Zone** | $0.16 | Frequente | Single AZ |
| **One Zone-IA** | $0.013 | Infrequente | Single AZ |

### Lifecycle Policy

Move para IA após período sem acesso:

```hcl
resource "aws_efs_file_system" "shared" {
  lifecycle_policy {
    transition_to_ia = "AFTER_30_DAYS"
  }
}
```

## Configuração Completa

```hcl
resource "aws_efs_file_system" "shared" {
  creation_token   = "efs-compartilhado"
  performance_mode = "generalPurpose"
  throughput_mode  = "bursting"
  encrypted        = true
  kms_key_id       = aws_kms_key.efs.arn

  lifecycle_policy {
    transition_to_ia = "AFTER_30_DAYS"
  }

  lifecycle_policy {
    transition_to_primary_storage_class = "AFTER_1_ACCESS"
  }

  tags = { Name = "EFS-Shared" }
}

# Um mount target por AZ
resource "aws_efs_mount_target" "mt" {
  count           = length(var.private_subnet_ids)
  file_system_id  = aws_efs_file_system.shared.id
  subnet_id       = var.private_subnet_ids[count.index]
  security_groups = [aws_security_group.efs.id]
}

# Security Group
resource "aws_security_group" "efs" {
  name        = "efs-sg"
  description = "NFSv4 access"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 2049
    to_port         = 2049
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]
    description     = "NFS from application"
  }

  tags = { Name = "EFS-SG" }
}
```

## Backup Automático

```hcl
resource "aws_efs_backup_policy" "backup" {
  file_system_id = aws_efs_file_system.shared.id
  backup_policy {
    status = "ENABLED"
  }
}
```

Habilita snapshots automáticos via AWS Backup. Retenção padrão de 35 dias.

## Replicação Cross-Region

```hcl
resource "aws_efs_file_system" "destination" {
  provider = aws.us-west-2
  creation_token = "efs-replica-dr"
}

resource "aws_efs_replication_configuration" "replica" {
  source_file_system_id = aws_efs_file_system.shared.id

  destination {
    availability_zone_name = "us-west-2a"
    file_system_id        = aws_efs_file_system.destination.id
  }
}
```

## Access Points

```hcl
resource "aws_efs_access_point" "app" {
  file_system_id = aws_efs_file_system.shared.id

  posix_user {
    uid = 1000
    gid = 1000
  }

  root_directory {
    path = "/app-data"
    creation_info {
      owner_uid   = 1000
      owner_gid   = 1000
      permissions = "755"
    }
  }
}
```

Use Access Points para isolar o acesso de cada aplicação a um diretório específico, com usuário POSIX próprio.

## Uso com ECS

```hcl
resource "aws_ecs_task_definition" "app" {
  container_definitions = jsonencode([
    {
      name      = "app"
      image     = "app:latest"
      mountPoints = [
        {
          sourceVolume  = "efs-storage"
          containerPath = "/mnt/data"
          readOnly      = false
        }
      ]
    }
  ])

  volume {
    name = "efs-storage"
    efs_volume_configuration {
      file_system_id     = aws_efs_file_system.shared.id
      transit_encryption = "ENABLED"
      authorization_config {
        access_point_id = aws_efs_access_point.app.id
        iam            = "ENABLED"
      }
    }
  }
}
```

## Performance Tuning

### Aumentar throughput

```bash
# Ver throughput atual
aws cloudwatch get-metric-statistics \
  --namespace AWS/EFS \
  --metric-name PermittedThroughput \
  --dimensions Name=FileSystemId,Value=fs-xxx \
  --start-time $(date -d '-1 hour' +%Y-%m-%dT%H:%M:%SZ) \
  --end-time $(date +%Y-%m-%dT%H:%M:%SZ) \
  --period 3600 \
  --statistics Average
```

Se `PercentIOLimit` chega perto de 100%, mude para Max I/O ou provisionado.

## Boas Práticas

1. **General Purpose** para 95% dos casos (Max I/O apenas para HPC)
2. **Bursting** suficiente se > 1 TB de storage
3. **Lifecycle** mova para IA após 30 dias sem acesso
4. **Access Points** para isolar dados por aplicação
5. **Backup automático** via policy (AWS Backup)
6. **EFS Replication** para DR (cross-region)
7. **Criptografia** em repouso e em trânsito (`transit_encryption = "ENABLED"`)
8. **Monitorar** `PercentIOLimit` e `BurstCreditBalance`
9. **EFS é mais caro que S3** — use S3 para objetos grandes, EFS para arquivos compartilhados
