# AWS DataSync

## O que é?
Serviço para **transferir grandes volumes de dados** entre on-premises e AWS, ou entre serviços AWS.

## Características
- **Velocidade:** 10x mais rápido que ferramentas open-source
- **Sources:** NFS, SMB, HDFS, S3, EFS, FSx
- **Validation:** Verificação de integridade automática
- **Incremental:** Transfere apenas mudanças
- **Bandwidth limit:** Controle de uso de banda
- **Scheduling:** Agendamento de transferências

## Casos de Uso
- Migração de dados de storage on-premises para S3/EFS
- Transferência contínua para Data Lake
- Backup de servidores de arquivos
- Replicação cross-region de dados

## Exemplo Terraform

```hcl
resource "aws_datasync_agent" "agent" {
  name                = "datasync-agent-dc"
  activation_key      = var.activation_key
  security_group_arns = [aws_security_group.datasync.arn]
  subnet_arns         = [var.subnet_arn]

  tags = {
    Name = "DataSync-Agent"
  }
}

resource "aws_datasync_location_nfs" "nfs_source" {
  server_hostname = "192.168.1.200"
  subdirectory    = "/dados"
  on_prem_config {
    agent_arns = [aws_datasync_agent.agent.arn]
  }
}

resource "aws_datasync_location_s3" "s3_target" {
  s3_bucket_arn = aws_s3_bucket.data_lake.arn
  subdirectory  = "/migracao/"
  s3_config {
    bucket_access_role_arn = aws_iam_role.datasync.arn
  }
}

resource "aws_datasync_task" "migration" {
  name                       = "migracao-nfs-s3"
  source_location_arn        = aws_datasync_location_nfs.nfs_source.arn
  destination_location_arn   = aws_datasync_location_s3.s3_target.arn
  cloudwatch_log_group_arn    = aws_cloudwatch_log_group.datasync.arn

  options {
    verify_mode          = "POINT_IN_TIME_CONSISTENT"
    overwrite_mode       = "ALWAYS"
    atime                = "BEST_EFFORT"
    mtime                = "PRESERVE"
    posix_permissions    = "PRESERVE"
  }

  schedule {
    schedule_expression = "cron(0 2 * * ? *)"
  }

  tags = {
    Name = "Task-Migracao"
  }
}
```
