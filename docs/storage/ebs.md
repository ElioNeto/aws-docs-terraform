# Amazon EBS (Elastic Block Store)

## O que é?

EBS fornece volumes de armazenamento em bloco persistente para instâncias EC2. Funciona como discos virtuais conectados via rede. Cada volume pode ser anexado a uma instância por vez (exceto io1/io2 Multi-Attach).

## Arquitetura: Como EBS funciona

Um volume EBS não fica "dentro" do servidor EC2. Ele é um dispositivo de rede separado, conectado via **Nitro** (ou Xen em instâncias antigas):

1. Dados são escritos no volume via rede (EBS é um serviço separado)
2. O volume replica os dados automaticamente dentro da AZ (três cópias)
3. Snapshots vão para S3 (incrementais)
4. Criptografia acontece no servidor EBS antes de ir para o disco

**Latência adicional:** 1-5ms comparado a disco local (NVMe instance store). Para workloads que precisam de latência < 1ms, use instance store.

## Tipos de Volume (Deep Dive)

### gp3 (General Purpose SSD)

**O EBS para 95% dos casos.** Superior ao gp2 em tudo:

| Característica | gp2 | gp3 |
|---|---|---|
| IOPS base | 3 IOPS/GB (mín 100) | **3.000 fixos** (grátis) |
| IOPS máx | 16.000 (5.334 GB) | 16.000 |
| Throughput base | 128 MB/s (> 214 GB) | **125 MB/s fixos** |
| Throughput máx | 250 MB/s | 1.000 MB/s |
| Preço/GB | $0.10 | **$0.08** (20% mais barato) |

**IOPS extra no gp3:** $0.005/IOPS/mês acima de 3.000

```hcl
resource "aws_ebs_volume" "gp3_max" {
  availability_zone = "us-east-1a"
  size              = 100
  type              = "gp3"
  iops              = 16000    # máximo gp3
  throughput        = 1000     # máximo gp3
}
```

Custo extra IOPS: (16.000 - 3.000) × $0.005 = $65/mês extra.

**Regra prática:** Ative IOPS extra apenas se você realmente precisa. Teste com 3.000 primeiro.

### io2 (Provisioned IOPS SSD)

**Para bancos de dados que precisam de IOPS consistentes e previsíveis:**

| Característica | io1 | io2 |
|---|---|---|
| IOPS máx/GB | 50 | **500** |
| IOPS máx/volume | 64.000 | **256.000** |
| Durabilidade | 99,9% | **99,999%** (50x menos falhas) |
| Multi-Attach | Sim | Sim |
| Preço/GB | $0.125 | $0.125 |

```hcl
resource "aws_ebs_volume" "io2" {
  availability_zone = "us-east-1a"
  size              = 500
  type              = "io2"
  iops              = 50000
  multi_attach_enabled = true
}
```

**Ideal para:** PostgreSQL, MySQL, Oracle, SAP HANA, qualquer banco transacional com requisitos de IOPS.

### st1 (Throughput Optimized HDD)

- **Uso:** Big data, data warehouses, processamento de logs
- **Throughput:** Até 500 MB/s (burst) / 40 MB/s por TB (baseline)
- **Não pode ser volume root** (não serve para boot)
- **Preço:** $0.045/GB

```hcl
resource "aws_ebs_volume" "st1" {
  size = 1000
  type = "st1"
}
```

### sc1 (Cold HDD)

- **Uso:** Archive, backup de baixa frequência
- **Throughput:** Até 250 MB/s (burst) / 12 MB/s por TB (baseline)
- **Preço:** $0.015/GB

## Snapshots

### Como snapshots funcionam

1. **Primeiro snapshot:** copia todos os blocos alocados do volume para o S3
2. **Snapshots subsequentes:** copiam apenas blocos alterados (incrementais)
3. **Restore:** você cria um novo volume a partir do snapshot

```bash
# Forçar snapshot consistente: congele o sistema de arquivos
sudo xfs_freeze -f /mount/point
aws ec2 create-snapshot --volume-id vol-xxx --description "Backup consistente"
sudo xfs_freeze -u /mount/point
```

### Fast Snapshot Restore (FSR)

Restaura volumes a partir de snapshots em segundos (em vez de minutos):

```hcl
resource "aws_ebs_fast_snapshot_restore" "fsr" {
  availability_zone = "us-east-1a"
  snapshot_id       = aws_ebs_snapshot.backup.id
}
```

**Custo:** $0.75 por AZ por snapshot por mês.

### Preços de Snapshot

| Tamanho | Preço/GB/mês |
|---|---|
| Primeiro snapshot (100 GB) | $0.05/mês |
| Incremental (10 GB/mês) | $0.005/mês |
| Fast Snapshot Restore | $0.75/AZ/snapshot/mês |

## DLM (Data Lifecycle Manager)

```hcl
resource "aws_dlm_lifecycle_policy" "backup" {
  description        = "Snapshots automáticos diários com retenção de 30 dias"
  state              = "ENABLED"
  execution_role_arn = aws_iam_role.dlm.arn

  policy_details {
    resource_types = ["VOLUME"]

    schedule {
      name = "daily"

      create_rule {
        interval      = 24
        interval_unit = "HOURS"
        times         = ["03:00"]
        location      = "us-east-1a"
      }

      retain_rule {
        count = 30
      }

      fast_restore_rule {
        availability_zones = ["us-east-1a", "us-east-1b"]
        count              = 3
      }

      tags_to_add = {
        CreatedBy = "DLM"
      }

      copy_tags = true
    }

    parameters {
      no_reboot = false
    }
  }
}
```

## Criptografia

### Por padrão na conta

```hcl
resource "aws_ebs_encryption_by_default" "enable" {
  enabled = true
}
```

A partir dessa configuração, todo novo volume EBS será criptografado automaticamente com a chave padrão da AWS (ou sua própria KMS).

### Por volume (se não ativado globalmente)

```hcl
resource "aws_ebs_volume" "encrypted" {
  encrypted  = true
  kms_key_id = aws_kms_key.ebs.arn
}
```

**Criptografia EBS não tem custo extra** — é grátis. A KMS cobra $0.03/10k chamadas, que para EBS é irrelevante.

## Multi-Attach (io1/io2)

Permite que até 16 instâncias EC2 acessem o mesmo volume simultaneamente:

```hcl
resource "aws_ebs_volume" "shared" {
  availability_zone = "us-east-1a"
  type              = "io2"
  size              = 100
  iops              = 30000
  multi_attach_enabled = true
}

resource "aws_volume_attachment" "attach_1" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.shared.id
  instance_id = aws_instance.server_1.id
}

resource "aws_volume_attachment" "attach_2" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.shared.id
  instance_id = aws_instance.server_2.id
}
```

**Limitação:** Apenas io1/io2, apenas cluster-aware filesystems (OCFS2, GFS2, Windows Cluster).

## Instance Store (NVMe local)

Discos físicos dentro do servidor EC2. Diferente de EBS:

| Aspecto | EBS | Instance Store |
|---|---|---|
| **Persistência** | Persiste após stop/terminate | Perdido ao parar/terminar |
| **Latência** | 1-5ms (rede) | < 1ms (NVMe direto) |
| **Throughput** | Até 4.000 MB/s | Até 16 GB/s |
| **Tamanho** | Até 64 TB | Até 30 TB (I4i) |
| **Backup** | Snapshot | Deve copiar para S3 manualmente |
| **Custo** | Por GB/hora | Incluso na instância |

```hcl
# Instance store só funciona em instâncias com NVMe local (I3, I4i, D3, etc)
resource "aws_instance" "i4i" {
  ami           = "ami-xxx"
  instance_type = "i4i.4xlarge"  # 2x 1.875 TB NVMe
}
```

## Performance Tuning

### gp3: IOPS vs Throughput

| Configuração | IOPS | Throughput | Custo/GB | Custo IOPS extra |
|---|---|---|---|---|
| gp3 padrão | 3.000 | 125 MB/s | $0.08 | $0 |
| gp3 otimizado IOPS | 16.000 | 125 MB/s | $0.08 | $65/mês |
| gp3 otimizado throughput | 3.000 | 1.000 MB/s | $0.08 | $35/mês |
| gp3 máximo | 16.000 | 1.000 MB/s | $0.08 | $100/mês |

### io2: IOPS Provisionado

Para bancos, o IOPS necessário se calcula:

```
IOPS necessário = (Total de reads + Total de writes por segundo) × 1.5 (folga)

Exemplo: 5.000 selects/s + 2.000 inserts/s = 7.000 × 1.5 = 10.500 IOPS
```

## Monitoramento

```hcl
resource "aws_cloudwatch_metric_alarm" "ebs_burst" {
  alarm_name          = "ebs-burst-balance"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "BurstBalance"
  namespace           = "AWS/EBS"
  period              = 300
  statistic           = "Average"
  threshold           = 20

  dimensions = {
    VolumeId = aws_ebs_volume.data.id
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

**BurstBalance** indica quantos créditos de burst restam (gp2, st1, sc1). Se chegar a 0, o volume opera na baseline (performance reduzida).

## Boas Práticas

1. **gp3 é o padrão** — mais barato e mais rápido que gp2
2. **Criptografia por padrão** na conta (`ebs_encryption_by_default`)
3. **Snapshots via DLM** (diário com retenção de 30 dias)
4. **io2** apenas para bancos com IOPS > 16.000 (gp3 não atende)
5. **Evite gp2** — 20% mais caro que gp3 com menos performance
6. **Instance store** para cache/temp (Nunca para dados que você não pode perder)
7. **BurstBalance** monitorado para gp2/st1/sc1 (se chegar a 0, performance cai drasticamente)
8. **Snapshot de boot volume** antes de alterações críticas (deploy, update de SO)
