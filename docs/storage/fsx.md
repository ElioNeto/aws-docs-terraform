# Amazon FSx

## O que é?
Sistema de arquivos gerenciados especializados: Lustre (HPC), Windows File Server (SMB), NetApp ONTAP e OpenZFS.

## Tipos

| Tipo | Protocolo | Caso de Uso | Preço/GB |
|---|---|---|---|
| **FSx for Lustre** | POSIX | HPC, ML, processamento científico | $0.145 |
| **FSx for Windows** | SMB | Migração de Windows Server, .NET | $0.132 |
| **FSx for ONTAP** | NFS/SMB/iSCSI | VMware, Oracle, ambientes NetApp | $0.155 |
| **FSx for OpenZFS** | NFS | Clones instantâneos, snapshots | $0.145 |

## FSx for Lustre (HPC)

```hcl
resource "aws_fsx_lustre_file_system" "hpc" {
  storage_capacity        = 2400  # GB
  subnet_ids              = [var.private_subnet_ids[0]]
  deployment_type         = "PERSISTENT_2"
  per_unit_storage_throughput = 1000  # MB/s/TB
  data_compression_type   = "LZ4"

  # Integração com S3
  import_path  = "s3://${aws_s3_bucket.data.bucket}"
  export_path  = "s3://${aws_s3_bucket.data.bucket}/export/"
  auto_import_policy = "NEW_CHANGED"

  tags = { Name = "FSx-Lustre-HPC" }
}
```

## FSx for Windows

```hcl
resource "aws_fsx_windows_file_system" "windows" {
  storage_capacity    = 300
  subnet_ids          = [var.private_subnet_ids[0]]
  throughput_capacity = 1024  # MB/s

  # Integração com Active Directory
  self_managed_active_directory {
    domain_name = "corp.minhaempresa.com"
    user_name   = "svc_fsx"
    password    = var.ad_password
    dns_ips     = ["10.0.1.10", "10.0.1.11"]
  }

  weekly_maintenance_start_time = "06:00:01"

  tags = { Name = "FSx-Windows" }
}
```

## Boas Práticas

- **Lustre**: ideal para cargas de trabalho paralelas (HPC/ML)
- **Windows**: migração fácil de servidores de arquivos Windows
- **ONTAP**: compatibilidade com ambientes NetApp existentes
- **OpenZFS**: snapshots instantâneos e clones para dev/teste
- **Backup automático** via AWS Backup (suporte nativo)
- **Criptografia** em repouso habilitada por padrão
