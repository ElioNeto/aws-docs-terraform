# Amazon EFS (Elastic File System)

## O que é?
Sistema de **arquivos compartilhado** (NFS) elástico e gerenciado. Múltiplas instâncias EC2 podem acessar simultaneamente.

## Características
- **Elasticidade:** Cresce e diminui automaticamente
- **Performance:** Bursting (uso geral) ou Provisioned Throughput
- **Classes:** Standard e Infrequent Access (IA)
- **Segurança:** POSIX permissions, KMS encryption
- **Compatível com:** Linux (via NFSv4)

## Casos de Uso
- Diretórios home compartilhados
- Aplicações web com conteúdo compartilhado
- Big data e análises
- CMS e gerenciamento de conteúdo
- Contêineres (ECS/EKS com persistência)

## Exemplo Terraform

```hcl
resource "aws_efs_file_system" "shared" {
  creation_token = "efs-compartilhado"
  performance_mode = "generalPurpose"
  throughput_mode  = "bursting"
  encrypted        = true

  tags = {
    Name = "EFS-Aplicacao"
  }
}

resource "aws_efs_mount_target" "mount" {
  count = 3
  file_system_id  = aws_efs_file_system.shared.id
  subnet_id       = element(var.subnet_ids, count.index)
  security_groups = [aws_security_group.efs.id]
}

resource "aws_efs_backup_policy" "policy" {
  file_system_id = aws_efs_file_system.shared.id
  backup_policy {
    status = "ENABLED"
  }
}
```
