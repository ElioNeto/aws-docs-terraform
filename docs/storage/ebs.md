# Amazon EBS (Elastic Block Store)

## O que é?
Armazenamento em **bloco** persistente para instâncias EC2. Funciona como discos virtuais conectados via rede com alta durabilidade.

## Tipos de Volume

| Tipo | Uso | Max IOPS | Max Throughput | Preço/GB |
|---|---|---|---|---|
| **gp3** | SSD uso geral, boot, apps | 16.000 | 1.000 MB/s | $0.08 |
| **gp2** | SSD uso geral (legado) | 16.000 | 250 MB/s | $0.10 |
| **io1** | SSD alta performance (bancos) | 64.000 | 1.000 MB/s | $0.125 |
| **io2** | SSD alta performance + durability | 256.000 | 4.000 MB/s | $0.125 |
| **st1** | HDD throughput (logs, big data) | 500 | 500 MB/s | $0.045 |
| **sc1** | HDD cold (backup, archive) | 250 | 250 MB/s | $0.015 |

## Volume gp3 (Recomendado)

```hcl
resource "aws_ebs_volume" "data" {
  availability_zone = "us-east-1a"
  size              = 100
  type              = "gp3"
  iops              = 3000    # padrão, sem custo extra até 3000
  throughput        = 125     # padrão, sem custo extra até 125 MB/s

  encrypted = true
  kms_key_id = aws_kms_key.ebs.arn

  tags = { Name = "Volume-Dados" }
}

resource "aws_volume_attachment" "attach" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.data.id
  instance_id = aws_instance.app.id
}
```

## Snapshots (Backup)

```hcl
# Snapshot manual
resource "aws_ebs_snapshot" "backup" {
  volume_id   = aws_ebs_volume.data.id
  description = "Backup pre-deploy"

  tags = { Name = "Snapshot-Semanal" }
}

# Snapshot copy cross-region (DR)
resource "aws_ebs_snapshot_copy" "dr" {
  source_snapshot_id = aws_ebs_snapshot.backup.id
  source_region      = "us-east-1"
  destination_region = "us-west-2"
}

# Lifecycle para snapshots automáticos
resource "aws_ebs_snapshot_import" "from_ami" {
  # Configuração para importar de imagem on-premises
}

# Limpeza de snapshots antigos (recomendado via DLM)
resource "aws_dlm_lifecycle_policy" "snapshots" {
  description        = "DLM for EBS snapshots"
  state              = "ENABLED"
  execution_role_arn = aws_iam_role.dlm.arn

  policy_details {
    resource_types = ["VOLUME"]
    schedule {
      name = "daily-snapshots"
      create_rule {
        interval      = 24
        interval_unit = "HOURS"
        times         = ["03:00"]
      }
      retain_rule {
        count = 30
      }
      tags_to_add = {
        SnapshotCreator = "DLM"
      }
    }
  }
}
```

## Multi-Attach (io1/io2)

```hcl
resource "aws_ebs_volume" "shared" {
  availability_zone = "us-east-1a"
  type              = "io2"
  iops              = 30000
  size              = 100
  multi_attach_enabled = true
}
```

## Performance Tuning

| Cenário | Recomendação |
|---|---|
| Boot (SO) | gp3, 20 GB, 3000 IOPS |
| Banco de dados transacional | io2, ≥ 100 GB, ≥ 10000 IOPS |
| Data warehouse | st1, maior throughput possível |
| Logs/arquivos | gp3 com throughput provisionado |
| Archive | sc1, 1-5 anos |

## Boas Práticas

- **gp3** é o melhor custo-benefício para 95% dos casos
- **Snapshots** são incrementais (primeiro é completo, depois só diferenças)
- **Criptografia** sempre ativada (`encrypted = true`) — sem custo extra
- **Root volumes**: Use gp3 de 30 GB mínimo
- **Snapshots automáticos**: DLM para backup sem Lambda
- **IOPS provisionadas**: Apenas para bancos (io1/io2)
- **Evite gp2**: 20% mais caro que gp3 com menos performance
