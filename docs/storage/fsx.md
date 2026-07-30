# Amazon FSx

## O que é?

FSx oferece sistemas de arquivos gerenciados especializados. Enquanto EFS é NFS genérico, o FSx oferece Lustre (HPC), Windows File Server (SMB), NetApp ONTAP e OpenZFS — cada um para um caso de uso específico.

## FSx for Lustre

Sistema de arquivos paralelo de alta performance usado em HPC e Machine Learning.

**Performance:**

| Deployment | Throughput | IOPS | Latência |
|---|---|---|---|
| PERSISTENT_1 (125 MB/s) | 125 MB/s/TB | ~10k/TB | < 1ms |
| PERSISTENT_1 (1.000 MB/s) | 1.000 MB/s/TB | ~80k/TB | < 0,5ms |
| PERSISTENT_2 (125 MB/s) | 125 MB/s/TB | ~10k/TB | < 0,4ms |
| PERSISTENT_2 (1.000 MB/s) | 1.000 MB/s/TB | ~80k/TB | < 0,2ms |
| SCRATCH_1 | 200 MB/s/TB | ~15k/TB | < 1ms |

**SCRATCH vs PERSISTENT:**

| | SCRATCH_1 | SCRATCH_2 | PERSISTENT_1 | PERSISTENT_2 |
|---|---|---|---|---|
| Durabilidade | 3x replicado | 6x replicado | 10x replicado | 10x replicado |
| Máximo | 6 TB | 240 TB | 100 TB | 100 TB |
| Ideal para | Processamento temporário | Processamento médio | Dados persistentes | Dados persistentes + performance |

```hcl
resource "aws_fsx_lustre_file_system" "ml" {
  storage_capacity        = 2400
  subnet_ids              = [var.private_subnet_ids[0]]
  deployment_type         = "PERSISTENT_2"
  per_unit_storage_throughput = 1000

  # Data compression (reduz storage em ~50% para dados compressíveis)
  data_compression_type = "LZ4"

  # Integração S3
  import_path  = "s3://${aws_s3_bucket.data.bucket}/input/"
  export_path  = "s3://${aws_s3_bucket.data.bucket}/output/"
  auto_import_policy = "NEW_CHANGED"

  # Backup automático diário
  daily_automatic_backup_start_time = "03:00"
  automatic_backup_retention_days   = 7

  tags = { Name = "FSx-Lustre-ML" }
}
```

## FSx for Windows File Server

Sistema de arquivos SMB compatível com Windows Server.

```hcl
resource "aws_fsx_windows_file_system" "win" {
  storage_capacity    = 300
  subnet_ids          = [var.private_subnet_ids[0]]
  throughput_capacity = 1024  # MB/s

  # Integração com Active Directory
  self_managed_active_directory {
    domain_name = "corp.minhaempresa.com"
    user_name   = "svc_fsx"
    password    = var.ad_password
    dns_ips     = ["10.0.1.10"]
  }

  # Quotas
  storage_type = "SSD"
  copy_tags_to_backups = true

  weekly_maintenance_start_time = "06:00:01"

  tags = { Name = "FSx-Windows" }
}
```

**Feature:** Suporte a Shadow Copies (versões anteriores), quotas de usuário, deduplicação, DFS.

## FSx for NetApp ONTAP

Sistema de arquivos empresarial com protocolos múltiplos:

```hcl
resource "aws_fsx_ontap_file_system" "ontap" {
  storage_capacity    = 1024
  subnet_ids          = [var.private_subnet_ids[0], var.private_subnet_ids[1]]
  deployment_type     = "MULTI_AZ_1"
  throughput_capacity = 512

  tags = { Name = "FSx-ONTAP" }
}
```

**Suporta:** NFS, SMB, iSCSI — mesmo volume acessível via múltiplos protocolos simultaneamente. Ideal para migração de ambientes NetApp on-premises.

## Boas Práticas

- **Lustre**: HPC, ML training, processamento científico
- **Windows**: Migração de file servers Windows legados
- **ONTAP**: Ambientes VMware, Oracle, NetApp existentes
- **Backup**: via AWS Backup (suporte nativo para todos os tipos)
