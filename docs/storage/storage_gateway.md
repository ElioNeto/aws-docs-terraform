# AWS Storage Gateway

## O que é?

Storage Gateway conecta ambientes on-premises ao armazenamento AWS, fornecendo acesso a dados na nuvem com cache local para baixa latência. Você implanta como VM (VMware, Hyper-V) ou como hardware.

## Como funciona

```
On-premises                      AWS
┌──────────────┐          ┌──────────────────┐
│ App Server   │──NFS/SMB→│ File Gateway     │──HTTPS→│ S3 Bucket       │
│ /mnt/gateway │          │ (cache local)    │        │ s3://dados/     │
└──────────────┘          └──────────────────┘        └──────────────────┘
```

Dados acessados com frequência ficam no cache local (latência < 1ms). Dados frios são servidos do S3 (latência ~50ms).

## File Gateway

Acesso a S3 via NFS ou SMB.

```hcl
resource "aws_storagegateway_gateway" "file" {
  gateway_name     = "file-gateway-dc"
  gateway_timezone = "America/Sao_Paulo"
  gateway_type     = "FILE_S3"

  gateway_cached_volume_upload_config {
    upload_timeout_in_seconds = 3600
  }
}

# Compartilhamento SMB
resource "aws_storagegateway_smb_file_share" "share" {
  gateway_arn  = aws_storagegateway_gateway.file.arn
  location_arn = aws_s3_bucket.data.arn
  role         = aws_iam_role.storage_gateway.arn

  default_storage_class = "S3_STANDARD"
  guess_mime_type_enabled = true
  file_share_name = "dados-compartilhados"

  # Cache
  cache_attributes {
    cache_stale_timeout_in_seconds = 600
  }

  # Autenticação
  authentication = "ActiveDirectory"
  valid_user_list = ["DOMINIO\\usuario1", "DOMINIO\\usuario2"]
}

# Compartilhamento NFS
resource "aws_storagegateway_nfs_file_share" "nfs" {
  gateway_arn  = aws_storagegateway_gateway.file.arn
  location_arn = aws_s3_bucket.data.arn
  role         = aws_iam_role.storage_gateway.arn
  client_list  = ["10.0.0.0/8", "192.168.0.0/16"]
}
```

## Volume Gateway (iSCSI)

Apresenta volumes iSCSI que fazem backup para S3:

```hcl
resource "aws_storagegateway_gateway" "volume" {
  gateway_name   = "volume-gateway"
  gateway_type   = "CACHED"  # ou "STORED"
}

# Cache: dados locais para acesso rápido, backup no S3
resource "aws_storagegateway_cached_iscsi_volume" "cache" {
  gateway_arn          = aws_storagegateway_gateway.volume.arn
  volume_size_in_bytes = 1073741824000  # 1 TB
  target_name          = "backup-volume"
}
```

**CACHED vs STORED:**

| | CACHED | STORED |
|---|---|---|
| Dados primários | S3 (na AWS) | Local (on-premises) |
| Backup | Automático no S3 | Snapshot manual |
| Capacidade | Ilimitada (S3) | Limitada ao storage local |
| Ideal para | DR, migração | Latência zero local |

## Tape Gateway (VTL)

Substitui bibliotecas de fitas físicas por virtual tapes no S3/Glacier:

```hcl
resource "aws_storagegateway_gateway" "tape" {
  gateway_name   = "tape-gateway"
  gateway_type   = "VTL"
  gateway_timezone = "America/Sao_Paulo"
}

resource "aws_storagegateway_virtual_tape" "tape_1" {
  gateway_arn = aws_storagegateway_gateway.tape.arn
  tape_size_in_bytes = 107374182400  # 100 GB
}

resource "aws_storagegateway_virtual_tape_pool" "pool" {
  pool_name  = "GlacierPool"
  storage_class = "GLACIER"
}
```

**Compatível com:** Veeam, NetBackup, Backup Exec, CommVault — qualquer software que suporte iSCSI VTL.

## Preços

| Componente | Custo |
|---|---|
| Gateway (File/Volume/Tape) | $0.025/hora (~$18/mês) |
| Cache SSD | $0.15/GB/mês |
| Cache HDD | $0.045/GB/mês |
| Virtual tapes | S3 Standard pricing |
| Data transfer out | Preço padrão AWS |
| Snapshots manuais | Preço EBS snapshot |

## Boas Práticas

1. **Cache local** = working set diário (20-30% do total é suficiente para maioria dos casos)
2. **File Gateway** para substituir file servers NFS/SMB
3. **Volume Gateway** para backup de servidores Windows/Linux via iSCSI
4. **Tape Gateway** para compatibilidade com software de backup legado
5. **Monitorar** cache hit ratio via CloudWatch (deve ser > 90%)
6. **Gateway HA** em cluster (dois gateways, mesmo filesystem)
7. **Deploy em VMware** (mais flexível que Hyper-V para storage)
