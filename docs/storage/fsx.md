# Amazon FSx

## O que é?
Serviço de **sistemas de arquivos gerenciados** especializados: Lustre (alta performance) e Windows File Server (SMB).

## Características
- **FSx for Lustre:** Altíssimo throughput, integrado com S3
- **FSx for Windows:** Compatível SMB, AD, quotas, dedup
- **FSx for NetApp ONTAP:** NFS, SMB, iSCSI, snapshots
- **FSx for OpenZFS:** NFS, clones, snapshots

## Casos de Uso
- **Lustre:** Machine Learning, HPC, processamento científico
- **Windows File Server:** Migração de servidores Windows, aplicações .NET
- **NetApp ONTAP:** Ambientes VMware, bancos de dados Oracle

## Exemplo Terraform

```hcl
resource "aws_fsx_lustre_file_system" "hpc" {
  storage_capacity   = 2400
  subnet_ids         = ["subnet-0123456789abcdef0"]
  deployment_type    = "PERSISTENT_1"
  per_unit_storage_throughput = 200

  tags = {
    Name = "FSx-HPC-Cluster"
  }
}

resource "aws_fsx_windows_file_system" "windows" {
  storage_capacity    = 300
  subnet_ids          = ["subnet-0123456789abcdef0"]
  throughput_capacity = 1024
  weekly_maintenance_start_time = "06:00:01"

  tags = {
    Name = "FSx-Windows-Arquivos"
  }
}
```
