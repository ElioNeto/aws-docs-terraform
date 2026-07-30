# AWS Storage Gateway

## O que é?
Serviço híbrido que conecta ambientes **on-premises** ao armazenamento da AWS. Fornece acesso a dados na nuvem com baixa latência local.

## Características
- **File Gateway:** Acesso NFS/SMB ao S3
- **Volume Gateway:** iSCSI com backups para S3
- **Tape Gateway:** Substitui fitas físicas (VTL)
- **Cache local:** Dados frequentemente acessados ficam locais

## Casos de Uso
- Backup de servidores locais para S3
- Migração gradual para nuvem
- Disaster Recovery com baixo custo
- Substituição de bibliotecas de fitas

## Exemplo Terraform

```hcl
resource "aws_storagegateway_gateway" "gateway" {
  gateway_name   = "file-gateway-principal"
  gateway_timezone = "America/Sao_Paulo"
  gateway_type   = "FILE_FSX_SMB"
}

resource "aws_storagegateway_smb_file_share" "share" {
  gateway_arn  = aws_storagegateway_gateway.gateway.arn
  location_arn = aws_s3_bucket.backup.arn
  role         = aws_iam_role.storage_gateway.arn
  default_storage_class = "S3_STANDARD"
}
```
