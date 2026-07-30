# Amazon EFS (Elastic File System)

## O que é?
Sistema de **arquivos compartilhado** (NFS) elástico e gerenciado. Múltiplas instâncias EC2, ECS e EKS acessam simultaneamente.

## Performance Modes

| Mode | Uso | Latência |
|---|---|---|
| **General Purpose** | CMS, home directories, web serving | Baixa (< 10ms) |
| **Max I/O** | Big data, media processing, HPC | Mais alta, maior throughput |

## Throughput Modes

| Mode | Cálculo | Ideal para |
|---|---|---|
| **Bursting** | 50 MB/s por TB de storage | Uso geral |
| **Provisioned** | Configura manual | Throughput previsível |
| **Elastic** | Automático com base na carga | Cargas variáveis |

## Configuração Completa

```hcl
resource "aws_efs_file_system" "shared" {
  creation_token   = "efs-compartilhado"
  performance_mode = "generalPurpose"
  throughput_mode  = "bursting"
  encrypted        = true

  lifecycle_policy {
    transition_to_ia = "AFTER_30_DAYS"
  }

  tags = { Name = "EFS-Shared" }
}

# Mount targets (um por AZ)
resource "aws_efs_mount_target" "mount" {
  count           = length(var.private_subnet_ids)
  file_system_id  = aws_efs_file_system.shared.id
  subnet_id       = var.private_subnet_ids[count.index]
  security_groups = [aws_security_group.efs.id]
}

# Security Group
resource "aws_security_group" "efs" {
  name        = "efs-sg"
  description = "NFS access from app"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 2049
    to_port         = 2049
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]
  }
}

# Backup automático
resource "aws_efs_backup_policy" "backup" {
  file_system_id = aws_efs_file_system.shared.id
  backup_policy {
    status = "ENABLED"
  }
}
```

## EFS Replication

```hcl
resource "aws_efs_file_system" "destination" {
  provider = aws.us-west-2
  creation_token = "efs-replica"
}

resource "aws_efs_replication_configuration" "replica" {
  source_file_system_id = aws_efs_file_system.shared.id
  destination {
    provider = aws.us-west-2
    region   = "us-west-2"
    file_system_id = aws_efs_file_system.destination.id
  }
}
```

## EFS Access Points

```hcl
resource "aws_efs_access_point" "app" {
  file_system_id = aws_efs_file_system.shared.id

  posix_user {
    uid = 1000
    gid = 1000
  }

  root_directory {
    path = "/app"
    creation_info {
      owner_uid   = 1000
      owner_gid   = 1000
      permissions = "755"
    }
  }
}
```

## Uso com ECS / EKS

```yaml
# Kubernetes PV
apiVersion: v1
kind: PersistentVolume
metadata:
  name: efs-storage
spec:
  capacity:
    storage: 100Gi
  accessModes:
    - ReadWriteMany
  nfs:
    path: /
    server: fs-12345678.efs.us-east-1.amazonaws.com
```

## Preços

| Classe | Preço/GB/mês |
|---|---|
| **Standard** | $0.30 |
| **IA (Infrequent Access)** | $0.025 |
| **IA access** | $0.01 por arquivo lido |

## Boas Práticas

- **Lifecycle policy**: mova para IA após 30-60 dias
- **Access Points**: isole diretórios por aplicação
- **Security Group**: restrinja à porta 2049 apenas dos SGs necessários
- **Throughput**: monitore `PercentIOLimit` para saber se precisa de mais throughput
- **Backup automático**: habilitado via policy
- **Replicação cross-region**: para DR
