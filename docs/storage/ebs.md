# Amazon EBS (Elastic Block Store)

## O que é?
Armazenamento em **bloco** persistente para instâncias EC2. Funciona como discos virtuais conectados à rede.

## Características
- **Tipos de volume:** gp2/gp3 (SSD uso geral), io1/io2 (SSD alta performance), st1 (HDI throughput), sc1 (HDI cold)
- **Snapshots:** Backup incremental para S3
- **Criptografia:** Criptografia em repouso com KMS
- **Elasticidade:** Aumente tamanho e performance sem parar a instância

## Casos de Uso
- Sistema de arquivos raiz de instâncias EC2
- Bancos de dados relacionais
- Aplicações que exigem baixa latência
- Armazenamento de dados persistentes

## Exemplo Terraform

```hcl
resource "aws_ebs_volume" "data" {
  availability_zone = "us-east-1a"
  size              = 100
  type              = "gp3"
  iops              = 3000
  throughput        = 125

  tags = {
    Name = "Volume-Dados-Aplicacao"
  }
}

resource "aws_volume_attachment" "attach" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.data.id
  instance_id = "i-0123456789abcdef0"
}

resource "aws_ebs_snapshot" "backup" {
  volume_id = aws_ebs_volume.data.id
  description = "Snapshot semanal do volume de dados"
  tags = {
    Name = "Backup-Semanal"
  }
}

resource "aws_ebs_snapshot_copy" "backup_cross_region" {
  source_snapshot_id = aws_ebs_snapshot.backup.id
  source_region      = "us-east-1"
  destination_region = "us-west-2"
}
```
