# AWS Snow Family

## O que é?

Dispositivos físicos para transportar dados para a AWS quando a rede é lenta ou os dados são volumosos demais para transferência via internet.

**Quando usar:** Quando o tempo de transferência via internet é maior que 1-2 semanas.

```
Tempo de transferência = Tamanho dos dados / Largura de banda disponível

Exemplo: 100 TB a 100 Mbps = 100 × 1.024 × 8 / 100 = ~8.192 segundos = ~95 dias

Com Snowball Edge: 1-2 semanas (incluindo shipping)
```

## Snowcone

O menor dispositivo da família — portátil, cabe em uma mochila (~2 kg).

| Especificação | Snowcone | Snowcone SSD |
|---|---|---|
| Storage | 8 TB HDD | 4 TB NVMe |
| Compute | 2 vCPU, 4 GB RAM | 2 vCPU, 4 GB RAM |
| Peso | 2.1 kg | 2.1 kg |
| Rede | 10 GbE | 10 GbE |
| Bateria | Não | Não |
| Proteção | Tampa metálica | Tampa metálica |

**Casos de uso:** IoT, borda, coleta de dados em campo, migração de servidores remotos.

## Snowball Edge

O dispositivo padrão para migrações de dados.

### Storage Optimized (80 TB)

| Especificação | Valor |
|---|---|
| Storage | 80 TB HDD + 1 TB SSD (para metadados) |
| Compute | 40 vCPU, 80 GB RAM |
| Rede | 10/25/40 GbE |
| Cluster | Até 10 dispositivos (800 TB) |

### Compute Optimized (42 TB + GPU)

| Especificação | Valor |
|---|---|
| Storage | 42 TB HDD + 7.68 TB NVMe |
| Compute | 52 vCPU + GPU (NVIDIA T4) |
| RAM | 416 GB |
| Rede | 10/25/40 GbE |

**Casos de uso:** Processamento na borda, ML inference, transcoding de vídeo, migração de dados.

## Snowmobile

Um container de 45 pés montado em um caminhão.

| Especificação | Valor |
|---|---|
| Storage | Até 100 PB |
| Segurança | 24h vigilância, GPS, criptografia |
| Rede | 1 Tbps |
| Ambiente | Controle de temperatura, UPS |

**Casos de uso:** Migração de data centers completos, > 10 PB por vez.

## Fluxo de Trabalho

1. Solicitar dispositivo no console AWS
2. Dispositivo é enviado para seu endereço
3. Conectar à rede local
4. Instalar Snowball Client ou usar NFS
5. Copiar dados para o dispositivo
6. Devolver o dispositivo (etiqueta de devolução inclusa)
7. AWS importa os dados para S3
8. Dados disponíveis no bucket S3

## Criptografia

Todos os dados são criptografados em repouso com **KMS**:

```bash
# Inicializar dispositivo com chave KMS
aws snowball create-job \
  --job-type IMPORT \
  --resources '{"S3Resources":[{"BucketArn":"arn:aws:s3:::meu-bucket"}]}' \
  --description "Migração dados" \
  --address-id addr-xxx \
  --kms-key-arn arn:aws:kms:us-east-1:xxx
```

## Preços

| Dispositivo | Taxa | Inclui | Extra/dia |
|---|---|---|---|
| Snowcone | $200/30 dias | 30 dias | $15 |
| Snowball Edge (80 TB) | $300/10 dias | 10 dias | $45 |
| Snowball Edge (Compute) | $500/10 dias | 10 dias | $75 |
| Snowmobile | $0.005/GB | 30 dias | Negociável |

**Data transfer:** Grátis para importação. $0.01/GB para exportação.

## Boas Práticas

1. **Snowcone** para < 10 TB ou locais remotos
2. **Snowball Edge** para 10-80 TB
3. **Snowmobile** para > 10 PB
4. **Criptografia sempre ativada** (KMS obrigatório)
5. **Múltiplos dispositivos em paralelo** para acelerar (> 80 TB)
6. **Planejar 2-3 semanas** para cada job (shipping + transferência + import)
7. **Testar o fluxo** com um dispositivo pequeno antes de escalar
8. **Snowball Client** monitora progresso da transferência
9. **Deletar dados locais** apenas após confirmar que chegou no S3
