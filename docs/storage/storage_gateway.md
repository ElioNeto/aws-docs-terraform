# AWS Storage Gateway

## O que é?
Serviço híbrido que conecta ambientes on-premises ao armazenamento AWS com cache local.

## Tipos

| Tipo | Protocolo | Uso |
|---|---|---|
| **File Gateway** | NFS / SMB | Acesso a S3 via compartilhamento de arquivos |
| **Volume Gateway** | iSCSI | Volumes com backup em S3 |
| **Tape Gateway** | iSCSI VTL | Substituição de fitas físicas |

## File Gateway

```hcl
resource "aws_storagegateway_gateway" "file" {
  gateway_name   = "file-gateway-dc"
  gateway_timezone = "America/Sao_Paulo"
  gateway_type   = "FILE_S3"
}

resource "aws_storagegateway_smb_file_share" "share" {
  gateway_arn  = aws_storagegateway_gateway.file.arn
  location_arn = aws_s3_bucket.data.arn
  role         = aws_iam_role.storage_gateway.arn
  default_storage_class = "S3_STANDARD"
  guess_mime_type_enabled = true
  file_share_name = "dados-compartilhados"

  cache_attributes {
    cache_stale_timeout_in_seconds = 600
  }
}
```

## Volume Gateway (iSCSI)

```hcl
resource "aws_storagegateway_cached_iscsi_volume" "vol" {
  gateway_arn          = aws_storagegateway_gateway.volume.arn
  volume_size_in_bytes = 107374182400
  target_name          = "backup-volume"
}
```

## Tape Gateway (VTL)

```hcl
resource "aws_storagegateway_gateway" "tape" {
  gateway_name   = "tape-gateway"
  gateway_type   = "VTL"
  gateway_timezone = "America/Sao_Paulo"
}
```

## Boas Práticas

- **File Gateway**: substitua file servers NFS/SMB existentes
- **Volume Gateway**: backups iSCSI com snapshots no S3
- **Tape Gateway**: compatibilidade com Veeam, NetBackup, Backup Exec
- **Cache local**: dimensione para o working set diário (recomendado 20% do total)
- **Monitoramento**: CloudWatch metrics para cache hit ratio
- **Deploy**: como VM em VMware/Hyper-V ou como hardware Appliance
