# Amazon EC2 (Elastic Compute Cloud)

## O que é?

Amazon EC2 é o serviço de servidores virtuais da AWS. Você aluga capacidade computacional — vCPU, RAM, armazenamento, rede — e tem controle root sobre o sistema operacional. Diferente de serviços gerenciados (RDS, Lambda), você é responsável por patches, hardening, escalabilidade e monitoramento do SO.

## Arquitetura Interna

### Como uma instância funciona

Quando você executa `aws ec2 run-instances`, a AWS:

1. Seleciona um **servidor físico** (servidor Nitro) com capacidade disponível no pool da AZ escolhida
2. Aloca vCPU e memória do hardware físico usando o **Nitro Hypervisor** (substituiu o Xen em 2017)
3. Cria uma **ENI (Elastic Network Interface)** virtual e conecta ao Nitro
4. Anexa o **EBS root volume** (ou instance store)
5. Injeta a **user data** (script de bootstrap)
6. Gera o console log e disponibiliza o **system log**
7. Inicia o boot do SO

### Nitro Hypervisor

Diferente do Xen (usado em instâncias mais antigas), o Nitro é um hypervisor leve e proprietário:

- **Acesso direto ao hardware** para GPU, NVMe e ENA (rede)
- **Sem CPU stealing**: performance previsível, sem contenção
- **Segurança**: cada ENI e volume EBS é isolado via hardware dedicado
- **Encryption**: criptografia automática para instâncias Nitro (sem perda de performance)
- **Suporte a bare metal**: instâncias `.metal` têm acesso direto ao hardware sem hypervisor

### Bare Metal vs Virtualizado

| Aspecto | Virtualizado (Nitro) | Bare Metal (.metal) |
|---|---|---|
| Hypervisor | Sim, leve | Não |
| Performance | 99% do bare metal | 100% |
| Isolamento | Hardware dedicado | Físico completo |
| Licenciamento | Windows padrão | Windows por núcleo |
| Hyper-Threading | Desativado | Disponível |
| R7i.metal-24xl | - | 96 vCPU, 768 GB RAM |
| Caso de uso | Geral | Licenças antigas, performance extrema |

## Famílias de Instância

### General Purpose (A/M/T)

Equilíbrio entre vCPU, memória e rede.

| Série | vCPU | Mem/vCPU | Rede | Destaque |
|---|---|---|---|---|
| **T3** | 2-8 | 1:4 | Até 5 Gbps | CPU Credits (burstable) — ideal para picos esporádicos |
| **T3a** | 2-8 | 1:4 | Até 5 Gbps | AMD EPYC, ~10% mais barato que T3 |
| **M7i** | 2-128 | 1:4 | Até 50 Gbps | Intel Sapphire Rapids, DDR5 |
| **M7g** | 2-64 | 1:4 | Até 40 Gbps | Graviton4 (ARM), 20% melhor performance/preço |
| **A1** | 1-16 | 1:4 | Até 10 Gbps | Graviton1, econômico para cargas leves |

**CPU Credits (T3/T3a/T2):**

- T3 acumula **24 créditos por hora** (1 crédito = 1 vCPU a 100% por 1 minuto)
- Base: `t3.medium` tem baseline de 20% da vCPU — se você usar menos, acumula créditos
- Se os créditos acabam, a instância é **throttled** para a baseline (performance reduzida)
- Use `T2/T3 Unlimited` na inicialização se não quiser throttling (paga $0.05 por vCPU-hora excedente)

### Compute Optimized (C)

Máxima performance de vCPU. Relação vCPU:memória mais alta (1:2).

| Série | vCPU | Mem | Rede | Cache L3 | Destaque |
|---|---|---|---|---|---|
| **C7i** | 2-96 | 4-192 GB | Até 50 Gbps | 60 MB | Intel Sapphire Rapids |
| **C7g** | 2-64 | 4-128 GB | Até 40 Gbps | 32 MB | Graviton4, 25% melhor performance/custo |
| **C6i** | 2-128 | 4-256 GB | Até 50 Gbps | 30 MB | Intel Ice Lake |
| **C6g** | 2-64 | 4-128 GB | Até 25 Gbps | - | Graviton2 |
| **C5** | 2-72 | 4-144 GB | Até 25 Gbps | - | Intel Xeon Skylake (legado) |

**Ideal para:** Servidores web, batch processing, encoding de vídeo, HPC, bancos de dados leves.

### Memory Optimized (R/X/Z)

Alta relação memória:vCPU. Para workloads que carregam grandes datasets em RAM.

| Série | vCPU | Memória | Destaque |
|---|---|---|---|
| **R7i** | 2-128 | 16-1.024 GB | DDR5, Intel Sapphire Rapids |
| **R7g** | 2-64 | 16-512 GB | Graviton4 |
| **X2iedn** | 4-128 | 64-2.048 GB | Intel Ice Lake, 1:16 ratio |
| **X2idn** | 4-128 | 64-1.024 GB | Intel Ice Lake, 1:8 ratio |
| **R6i** | 2-128 | 8-1.024 GB | Intel Ice Lake |
| **R6g** | 2-64 | 8-512 GB | Graviton2 |
| **z1d** | 2-48 | 16-384 GB | 4.0 GHz (mais rápida do mundo) |

**Ideal para:** Bancos de dados in-memory (Redis, SAP HANA), caches grandes, analytics, Spark.

### Storage Optimized (I/D/H)

Armazenamento NVMe local de alta performance. Discos físicos conectados diretamente ao servidor.

| Série | vCPU | Storage | Destaque |
|---|---|---|---|
| **I4i** | 4-128 | 937 GB - 30 TB NVMe | Intel Ice Lake, até 4.6 GB/s de throughput |
| **I3** | 2-72 | 475 GB - 15 TB NVMe | Intel Broadwell |
| **D3** | 4-48 | 6 TB - 48 TB HDD | Maior densidade (D3en: até 336 TB) |
| **H1** | 4-64 | 1-16 TB HDD | Hadoop, MapReduce |

**Ideal para:** Bancos NoSQL (Cassandra, MongoDB), data warehouses distribuídos, logs.

### GPU Accelerated (P/G/VT)

Instâncias com GPUs NVIDIA para computação paralela.

| Série | GPU | vCPU | Memória GPU | Destaque |
|---|---|---|---|---|
| **P4d** | 8x A100 | 96 | 320 GB | ML Training, HPC, até 600 GB/s NVLink |
| **P3** | 8x V100 | 64 | 128 GB | ML Training, CFD |
| **G5** | 1-4x A10G | 16-64 | 24-96 GB | ML Inference, renderização, gaming |
| **G4dn** | 1-4x T4 | 16-64 | 16-64 GB | Inferência leve, transcoding |
| **VT1** | 1-4x Xilinx | 16-48 | - | Transcoding de vídeo (hardware dedicado) |

## Modelos de Precificação

### On-Demand

Você paga por hora (Linux) ou por segundo (Windows, alguns outros). Sem compromisso.

| Instância | Preço/hora | Preço/mês (730h) |
|---|---|---|
| t3.micro | $0.0104 | $7.59 |
| t3.medium | $0.0416 | $30.37 |
| t3.large | $0.0832 | $60.74 |
| m7i.large | $0.0928 | $67.74 |
| c7i.large | $0.0850 | $62.05 |
| r7i.large | $0.1092 | $79.72 |
| p4d.24xlarge | $32.7726 | $23.924 |

### Reserved Instances

Você reserva capacidade por 1 ou 3 anos. Recebe desconto em troca do compromisso.

| Termo | Pagamento | Desconto médio |
|---|---|---|
| 1 ano, parcial | Mensal | ~30% |
| 1 ano, total | À vista | ~40% |
| 3 anos, parcial | Mensal | ~50% |
| 3 anos, total | À vista | ~60% |

**Standard vs Convertible:**

| Tipo | Modificar | Desconto |
|---|---|---|
| **Standard** | Só AZ, tamanho (dentro da família) | Máximo |
| **Convertible** | Família, SO, tenant, AZ | ~10% menos |

### Spot Instances

Instâncias sobrando no datacenter da AWS. Podem ser interrompidas a qualquer momento.

| Estratégia | Descrição |
|---|---|
| **Price only** | Define preço máximo (obsoleto) |
| **Capacity optimized** | Escolhe pool com mais capacidade disponível |
| **Lowest price** | Pool mais barato |
| **Duration** | Spot com duração fixa (1-6h) — sem interrupção |

**Quando usar Spot:**
- Processamento batch (EMR, AWS Batch)
- Renderização, encoding
- CI/CD workers
- Ambientes de teste e staging
- Workloads stateless e fault-tolerant

**Quando NÃO usar Spot:**
- Bancos de dados
- Servidores web com sessão local
- Aplicações que não suportam interrupção abrupta

### Savings Plans

Você se compromete com um gasto por hora ($/h) por 1 ou 3 anos. Desconto automático em qualquer instância.

| Tipo | Cobre | Desconto |
|---|---|---|
| **Compute** | EC2, Lambda, Fargate | ~30-60% |
| **EC2** | Instâncias EC2 de família específica | ~30-60% |
| **SageMaker** | Instâncias de ML | ~30-60% |

## Elastic Block Store (EBS)

### Tipos de Volume

| Tipo | IOPS base | IOPS máx | Throughput | Preço/GB |
|---|---|---|---|---|
| **gp3** | 3.000 (grátis) | 16.000 | 1.000 MB/s | $0.08 |
| **gp2** | 3 IOPS/GB | 16.000 | 250 MB/s | $0.10 |
| **io1** | Provisionado | 64.000 | 1.000 MB/s | $0.125 |
| **io2** | Provisionado | 256.000 | 4.000 MB/s | $0.125 |
| **st1** | - | 500 | 500 MB/s | $0.045 |
| **sc1** | - | 250 | 250 MB/s | $0.015 |

### gp3 Deep Dive

O gp3 é o volume SSD de uso geral atual. Superior ao gp2 em tudo:

- **IOPS base**: 3.000 (grátis, equivalente a um gp2 de 1.000 GB)
- **IOPS extra**: $0.005 por IOPS/mês acima de 3.000 (até 16.000)
- **Throughput base**: 125 MB/s (grátis)
- **Throughput extra**: $0.04 por MB/s acima de 125 (até 1.000 MB/s)

**Regra prática:** 95% dos casos usam gp3 puro sem IOPS extra. Apenas bancos relacionais pesados precisam de io1/io2.

### Snapshots

Snapshots são **incrementais**: o primeiro copia tudo, os seguintes copiam apenas os blocos alterados. Você pode criar snapshots enquanto o volume está em uso (mas o snapshot será crash-consistent).

```bash
# Criar snapshot
aws ec2 create-snapshot --volume-id vol-12345678 --description "Backup pre-deploy"

# Copiar para outra região (DR)
aws ec2 copy-snapshot \
  --source-region us-east-1 \
  --source-snapshot-id snap-12345678 \
  --destination-region us-west-2

# Criar volume de 500 GB a partir de snapshot
aws ec2 create-volume \
  --snapshot-id snap-12345678 \
  --volume-type gp3 \
  --size 500
```

### Lifecycle Manager (DLM)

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
      }

      retain_rule { count = 30 }

      fast_restore_rule {
        availability_zones = ["us-east-1a", "us-east-1b"]
        count              = 3
      }
    }
  }
}
```

## Elastic Network Interface (ENI)

Cada instância tem uma ENI primária (eth0). Você pode anexar ENIs adicionais.

| Instância | ENIs máx | IPs por ENI |
|---|---|---|
| t3.micro | 2 | 2 |
| t3.large | 3 | 6 |
| m7i.large | 3 | 10 |
| c7i.24xlarge | 15 | 50 |

**Cada ENI pode ter:**
- 1 IP privado primário
- Múltiplos IPs privados secundários
- 1 Elastic IP (por IP privado)
- 1+ Security Groups
- Source/destination check (desabilitar para NAT)

## Elastic IPs (EIPs)

Endereços IPv4 públicos estáticos que você aloca para sua conta.

```bash
aws ec2 allocate-address --domain vpc
aws ec2 associate-address --instance-id i-xxx --allocation-id eipalloc-xxx
```

**Limite:** 5 EIPs por região (solicite aumento via ticket). **Custo:** ~$3.60/mês por EIP não associado.

## Hibernação

Instâncias podem ser **hibernadas** (não apenas desligadas):

```bash
aws ec2 stop-instances --instance-id i-xxx --hibernate
```

- RAM é preservada no EBS (até 150 GB)
- Boot é mais rápido que iniciar do zero (RAM carregada do snapshot)
- Suportado por C3, C4, C5, I3, M4, M5, M5a, R3, R4, R5, T2, T3
- **Não suporta GPU**, bare metal, instâncias menores que t3.micro

## Colocação (Placement Groups)

Controla onde as instâncias são fisicamente alocadas.

| Tipo | Descrição | Latência | Uso |
|---|---|---|---|
| **Cluster** | Mesmo rack, mesmo AZ | ~0.1 ms | HPC, MPI, baixa latência extrema |
| **Spread** | Racks diferentes | Normal | Alta disponibilidade (máx 7 instâncias/grupo) |
| **Partition** | Partições de rack | Normal | Big data (HDFS, Cassandra) — partições isoladas |

```hcl
resource "aws_placement_group" "cluster" {
  name     = "hpc-cluster"
  strategy = "cluster"
}
```

## User Data e Metadata

### User Data

Script executado na primeira inicialização da instância:

```bash
#!/bin/bash
yum update -y
yum install -y docker git awscli
systemctl enable docker
systemctl start docker
docker run -d -p 80:80 nginx
```

### Instance Metadata (IMDSv2)

IMDS é um endpoint HTTP interno (`169.254.169.254`) que fornece metadados da instância.

```bash
# IMDSv1 (menos seguro)
curl http://169.254.169.254/latest/meta-data/

# IMDSv2 (obrigatório desde 2024 — recomenda-se)
TOKEN=$(curl -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
curl -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/
```

**Dados disponíveis via metadata:**
- `ami-id`, `instance-id`, `instance-type`, `local-hostname`, `local-ipv4`, `public-hostname`, `public-ipv4`
- `iam/security-credentials/role-name` (credenciais temporárias)
- `placement/availability-zone`
- `network/interfaces/macs/`
- `tags/instance/Name`

## CloudWatch e Monitoramento

### Métricas Padrão (grátis, 5 min)

| Métrica | Descrição |
|---|---|
| CPUUtilization | % de uso da CPU |
| NetworkIn | Bytes recebidos |
| NetworkOut | Bytes enviados |
| DiskReadOps | Operações de leitura em disco |
| DiskWriteOps | Operações de escrita em disco |
| StatusCheckFailed | Falha no check do sistema ou da instância |

### Métricas Detalhadas (pago, 1 min)

```hcl
resource "aws_instance" "app" {
  monitoring = true  # CloudWatch detailed monitoring (1 min)
}
```

**Custo:** $3.50/instância/mês para métricas de 1 minuto.

### CloudWatch Agent (métricas do SO)

```bash
# Instalar agente na instância
wget https://s3.amazonaws.com/amazoncloudwatch-agent/linux/amd64/latest/AmazonCloudWatchAgent.zip
unzip AmazonCloudWatchAgent.zip
./install.sh

# Configurar
cat > /opt/aws/amazon-cloudwatch-agent/bin/config.json <<EOF
{
  "metrics": {
    "metrics_collected": {
      "mem": { "measurement": ["mem_used_percent"] },
      "disk": { "measurement": ["disk_used_percent"] },
      "swap": { "measurement": ["swap_used_percent"] }
    }
  }
}
EOF

/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config -m ec2 -s -c file:/opt/aws/amazon-cloudwatch-agent/bin/config.json
```

## Auto Scaling

### Launch Template vs Launch Configuration

| Característica | Launch Template | Launch Config |
|---|---|---|
| **Versões** | Sim (versionado) | Não |
| **T3 Unlimited** | Sim | Não |
| **Spot configs** | Avançada | Básica |
| **Network interfaces** | Múltiplas | Apenas uma |
| **Tag on create** | Sim | Não |
| **Gerenciamento** | Moderno | Legado |

Sempre use Launch Template.

### Scaling Policies Detalhadas

```hcl
# Target Tracking (recomendado)
resource "aws_autoscaling_policy" "cpu" {
  name                   = "cpu-target-70"
  autoscaling_group_name = aws_autoscaling_group.web.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 70.0
  }
}

# Step Scaling (custom)
resource "aws_autoscaling_policy" "step_up" {
  name                   = "step-scale-up"
  autoscaling_group_name = aws_autoscaling_group.web.name
  policy_type            = "StepScaling"
  adjustment_type        = "ChangeInCapacity"

  step_adjustment {
    scaling_adjustment          = 2
    metric_interval_lower_bound = 0
    metric_interval_upper_bound = 20
  }

  step_adjustment {
    scaling_adjustment          = 4
    metric_interval_lower_bound = 20
  }
}

# Scheduled (previsível)
resource "aws_autoscaling_schedule" "scale_up" {
  scheduled_action_name  = "scale-up-morning"
  autoscaling_group_name = aws_autoscaling_group.web.name
  min_size              = 5
  max_size              = 20
  desired_capacity      = 10
  recurrence            = "0 8 * * MON-FRI"
}
```

### Warm Pools

Instâncias pré-inicializadas que ficam prontas para servir tráfego imediatamente:

```hcl
resource "aws_autoscaling_group" "web" {
  warm_pool {
    pool_state                  = "Running"  # ou "Stopped" (mais barato)
    min_size                    = 2
    max_group_prepared_capacity = 10
  }
}
```

**Custo:** paga pelo EC2 mesmo parado (mas reduz latência de 2-3 min para < 5 s).

## Lifecycle Hooks

Executa ações durante launch ou terminate de instâncias:

```hcl
resource "aws_autoscaling_lifecycle_hook" "drain" {
  name                   = "drain-hook"
  autoscaling_group_name = aws_autoscaling_group.web.name
  lifecycle_transition   = "autoscaling:EC2_INSTANCE_TERMINATING"
  heartbeat_timeout      = 300
  default_result         = "CONTINUE"

  notification_target_arn = aws_sqs_queue.drain.arn
  role_arn                = aws_iam_role.lifecycle.arn
}
```

## Colocação de Preços 2024 — Tabela Rápida

| Tipo | On-Demand/h | RI 1 ano | RI 3 anos | Spot (médio) |
|---|---|---|---|---|
| t3.micro | $0.0104 | $0.0068 | $0.0047 | $0.0031 |
| t3.medium | $0.0416 | $0.0260 | $0.0180 | $0.0125 |
| t3.large | $0.0832 | $0.0529 | $0.0370 | $0.0250 |
| m7i.large | $0.0928 | $0.0557 | $0.0389 | $0.0278 |
| c7i.large | $0.0850 | $0.0511 | $0.0357 | $0.0255 |
| r7i.large | $0.1092 | $0.0655 | $0.0459 | $0.0328 |
| p4d.24xlarge | $32.77 | $21.30 | $14.74 | $9.83 |

## Troubleshooting Comum

### "Instance is in stopped state" após stop/start

Instâncias baseadas em **instance store** (não EBS) perdem dados ao parar. Verifique se o root device é EBS.

### "Insufficient capacity" ao lançar

AZ específica sem capacidade disponível para o tipo solicitado. Solução:

```bash
# Tentar outra AZ
aws ec2 run-instances --placement AvailabilityZone=us-east-1b

# Ou solicitar aumento de limite
# O console AWS > Service Quotas
```

### "Instance status check failed"

A instância está rodando mas o SO não responde:

```bash
aws ec2 get-console-output --instance-id i-xxx --output text
```

Causas comuns:
- Kernel panic
- Disco cheio
- Memory leak
- Driver não compatível
- /etc/fstab incorreto

### "Connection refused" na porta 22/3389

Security Group não permite acesso SSH/RDP:

```bash
aws ec2 authorize-security-group-ingress \
  --group-id sg-xxx \
  --protocol tcp \
  --port 22 \
  --cidr SEU_IP/32
```

Ou use Session Manager (SSM) como alternativa sem abrir porta:

```bash
aws ssm start-session --target i-xxx
```

## Boas Práticas Consolidadas

1. **Sempre gp3**, nunca gp2 (20% mais barato com mais performance)
2. **IMDSv2 obrigatório** (`http_tokens = "required"`)
3. **Termination protection** em instâncias de produção
4. **SSM Session Manager** substitui SSH (sem expor porta 22)
5. **Tags** em tudo — sem tags você não consegue rastrear custo
6. **Snapshots automáticos** via DLM (diário, retenção 30 dias)
7. **Reserved + Spot** mix: RI para baseline, Spot para picos
8. **Warm pools** para aplicações que não toleram inicialização lenta
9. **Lifecycle hooks** para drenagem de conexões antes do terminate
10. **CloudWatch Agent** para métricas de memória e disco (não vêm por padrão)
