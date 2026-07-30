# AWS Lambda

## O que é?

AWS Lambda executa código em resposta a eventos sem que você provisione ou gerencie servidores. Você faz upload do código, configura um trigger, e a AWS executa em escala. Você paga apenas pelo tempo de execução e número de requisições.

Diferente de EC2, não há SO para patch, sem SSH, sem agente CloudWatch para instalar. Seu código é a única preocupação.

## Como Lambda Funciona Internamente

### Ciclo de vida de uma invocação

1. **Trigger** — um evento chega (SQS, S3, API Gateway, etc.)
2. **Executor** — o serviço Lambda aloca um **executor** (micro-VM, Firecracker)
3. **Runtime** — carrega o runtime (Python, Node, etc.) e seu código
4. **Handler** — chama sua função handler com o evento como argumento
5. **Resposta** — retorna o resultado para o trigger
6. **Reuso** — o executor fica vivo por ~5-15 minutos para reuso (warm start)

### Firecracker MicroVM

Lambda usa o **Firecracker**, um hypervisor open-source criado pela AWS específico para serverless:

- Cada execução roda em uma **MicroVM** isolada
- Inicialização em **~125ms** (vs ~5s para VM tradicional)
- **512 MB a 10.240 MB** de memória (1 MB granularidade)
- vCPU proporcional à memória (cerca de 1 vCPU a cada 1.769 MB)
- **Isolamento completo**: nem o cliente Lambda consegue ver outros clientes

### Warm vs Cold Start

| Tipo | Duração | Causa |
|---|---|---|
| **Warm** | ~1-5 ms | Executor já está carregado com runtime e código |
| **Cold** | ~200 ms - 5s | Precisa criar MicroVM, baixar runtime, carregar código |
| **Cold + VPC** | ~5-15s | Mesmo acima + criar ENI na VPC |

**Fatores que pioram cold start:**
- Tamanho do deployment (.zip grande)
- Runtime (Java/.NET são piores que Python/Node)
- VPC configurada (criação de ENI)
- Camadas (layers) grandes

**SnapStart** (suportado em Java 11+, Python 3.12+, .NET 8):
```hcl
resource "aws_lambda_function" "app" {
  snap_start {
    apply_on = "PublishedVersions"
  }
}
```
Reduz cold start em até 90% (de 5s para ~200ms) usando snapshot do estado da JVM/runtime.

### Provisioned Concurrency

Mantém N executors aquecidos o tempo todo:

```hcl
resource "aws_lambda_provisioned_concurrency_config" "prod" {
  function_name                     = aws_lambda_function.api.function_name
  qualifier                         = "prod"
  provisioned_concurrent_executions = 10
}
```

**Custo:** paga também pelo tempo ocioso (à parte do preço normal). Use apenas para:
- APIs sensíveis a latência
- Picos previsíveis (hora do almoço, black friday)

## Estatísticas por Runtime

| Runtime | Cold start médio | Tamanho base | Layer SDK |
|---|---|---|---|
| Python 3.12 | ~400 ms | 24 MB | 45 MB (boto3) |
| Node.js 20 | ~350 ms | 45 MB | 20 MB (aws-sdk) |
| Java 21 (sem SnapStart) | ~5s | 60 MB | ~50 MB (SDK v2) |
| Java 21 (com SnapStart) | ~200 ms | 60 MB | ~50 MB |
| .NET 8 (sem SnapStart) | ~3s | 80 MB | ~30 MB |
| .NET 8 (com SnapStart) | ~150 ms | 80 MB | ~30 MB |
| Go 1.x | ~200 ms | 2 MB (binário) | N/A |
| Ruby 3.2 | ~500 ms | 30 MB | ~40 MB |

**Regra geral:** Python e Node são os mais leves e rápidos para cold start. Go gera binários minúsculos (2 MB). Java só é viável com SnapStart.

## Limites Importantes

### Por Função

| Recurso | Limite |
|---|---|
| **Memória** | 128 MB a 10.240 MB |
| **Tempo de execução** | 900 segundos (15 min) |
| **Tamanho do deployment (.zip)** | 50 MB (zippado), 250 MB (deszippado) |
| **Container image** | 10 GB |
| **Camadas (layers)** | 5 layers, 250 MB total |
| **Variáveis de ambiente** | 4 KB |
| **Tamanho do payload (request)** | 6 MB (síncrono), 256 KB (asíncrono) |
| **Tamanho da resposta** | 6 MB |
| **/tmp** | 512 MB a 10.240 MB (proporcional à memória) |
| **File descriptors** | 1.024 |
| **Processos/threads** | 1.024 |

### Por Conta

| Recurso | Limite padrão | Solicitação |
|---|---|---|
| **Concorrência** | 1.000 execuções simultâneas | Sim (até dezenas de milhares) |
| **Funções** | 200 por região | Sim |
| **Layers** | 5 por função | Não |
| **Elastic Network Interface (VPC)** | ~250 | Sim |

## Triggers (Fontes de Evento)

### Synchronous (esperam resposta)

- **API Gateway REST/HTTP/WebSocket**: recebe HTTP, invoca Lambda, retorna resposta
- **ALB**: rota HTTP para Lambda (target group Lambda)
- **Cognito**: triggers de ciclo de vida (pré sign-up, post confirmation)
- **Lex**: processamento de intenções do chatbot
- **CloudFront (Lambda@Edge)**: processamento em edge locations

### Asynchronous (fire-and-forget)

- **S3 Notifications**: ObjectCreated, ObjectRemoved
- **SNS**: mensagens pub/sub
- **EventBridge**: eventos de serviços AWS ou customizados
- **CloudWatch Logs**: processamento de logs em streaming
- **SES**: recebimento de email
- **CodeCommit**: pull request, push

### Stream-based

- **DynamoDB Streams**: CDC (Change Data Capture) da tabela
- **Kinesis**: streaming de dados ordenado
- **MSK (Kafka)**: streaming via Apache Kafka

### Queue-based

- **SQS Standard**: fila de mensagens (at-least-once)
- **SQS FIFO**: fila ordenada (exactly-once)

## Configuração Avançada de Event Source Mapping (SQS)

```hcl
resource "aws_lambda_event_source_mapping" "sqs" {
  event_source_arn              = aws_sqs_queue.worker.arn
  function_name                 = aws_lambda_function.worker.arn
  enabled                       = true
  batch_size                    = 10        # mensagens por invocação (máx 10)
  maximum_batching_window_in_seconds = 30   # espera até 30s para lotar o batch
  maximum_retry_attempts        = 3          # tentativas antes da DLQ
  maximum_record_age_in_seconds = 86400     # 1 dia máximo na fila
  parallelization_factor        = 2          # processa partições em paralelo (SQS)
  
  # Filtro: processa apenas mensagens com status "pending"
  filter_criteria {
    filter {
      pattern = jsonencode({
        body = {
          status = ["pending"]
        }
      })
    }
  }
}
```

## Permissões por Trigger

Cada trigger precisa de uma permissão específica:

```hcl
# API Gateway
resource "aws_lambda_permission" "apigw" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http.execution_arn}/*/*"
}

# S3
resource "aws_lambda_permission" "s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.processa.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.uploads.arn
}

# SNS
resource "aws_lambda_permission" "sns" {
  statement_id  = "AllowSNSInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.processa.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = aws_sns_topic.pedidos.arn
}
```

## Estrutura de Pastas para Código

### Python

```
lambda/
├── handler.py           ← código principal
├── requirements.txt     ← dependências
├── utils/
│   └── db.py
└── tests/
    └── test_handler.py
```

Empacotamento:

```bash
# Pip install no diretório
pip install -r requirements.txt -t .

# Zipar
zip -r lambda.zip handler.py utils/ *.py *.dist-info
```

### Node.js

```
lambda/
├── index.js
├── package.json
├── node_modules/
└── utils/
    └── db.js
```

### Container (qualquer runtime)

```dockerfile
FROM public.ecr.aws/lambda/python:3.12
COPY handler.py .
COPY requirements.txt .
RUN pip install -r requirements.txt
CMD ["handler.handler"]
```

## Layers (Dependências Compartilhadas)

```hcl
# Criar layer
resource "aws_lambda_layer_version" "requests" {
  filename         = "requests-layer.zip"
  layer_name       = "python-requests"
  description      = "Requests library for Python 3.12"
  compatible_runtimes      = ["python3.12"]
  compatible_architectures = ["x86_64", "arm64"]
  license_info     = "MIT"
}

# Usar na função
resource "aws_lambda_function" "app" {
  layers = [aws_lambda_layer_version.requests.arn]
}
```

**Estrutura do layer ZIP:**

```
python/
├── requests/
├── requests-2.31.0.dist-info/
└── ...
```

## Lambda em VPC

```hcl
resource "aws_lambda_function" "vpc_lambda" {
  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [aws_security_group.lambda.id]
  }
}
```

**Quando usar VPC:**
- Acessar RDS, ElastiCache, OpenSearch dentro da VPC
- Acessar recursos on-premises via DX/VPN
- Compliance que exige isolamento de rede

**Quando NÃO usar VPC:**
- Tudo que acessa apenas serviços AWS (S3, DynamoDB, SQS, SNS) — use VPC Endpoints
- APIs simples sem banco relacional
- Processamento de arquivos S3 sem dependência de rede interna

> **Custo de VPC:** Cold start 5-15s mais lento + custo de NAT Gateway se não tiver VPC Endpoints.

## Performance Tuning

### Memória ótima

A **vCPU é proporcional à memória**. Mais memória = mais CPU.

```
128 MB → ~0.07 vCPU
512 MB → ~0.28 vCPU
1.024 MB → ~0.58 vCPU
3.008 MB → ~1.67 vCPU (1 vCPU completo)
10.240 MB → ~6 vCPUs
```

**Regra prática:** 
- Aumente a memória até que o tempo de execução pare de reduzir proporcionalmente
- O custo é memória × tempo: 2.048 MB por 0.5s CUSTA O MESMO que 512 MB por 2s
- Encontre o ponto ótimo onde o tempo de execução é mínimo para o custo desejado

### Armadilhas de performance comuns

1. **Re-criar clientes a cada invocação**: Crie `boto3`, `redis`, `requests` FORA do handler
2. **Log excessivo**: logging no nível DEBUG em produção custa caro (CloudWatch)
3. **Carregar arquivos grandes**: carregue no cold start, não no warm
4. **Tempo de conexão com banco**: use connection pooling (RDS Proxy ou DynamoDB Accelerator)
5. **Payload desnecessário**: filtre no trigger (SQS filter criteria, S3 event filter)

```python
# CERTO: cliente criado fora do handler (reusa entre invocações)
import boto3
s3 = boto3.client("s3")

def handler(event, context):
    return s3.list_buckets()

# ERRADO: cliente criado a cada invocação
def handler(event, context):
    s3 = boto3.client("s3")  # Não faça isso
    return s3.list_buckets()
```

### Funções Assimétricas vs Síncronas

| Aspecto | Síncrona | Assíncrona |
|---|---|---|
| **Trigger** | API Gateway, ALB | S3, SNS, EventBridge |
| **Tempo máximo** | Só para erro ou timeout | 15 minutos |
| **Retry** | Cliente retry | 2 tentativas automáticas |
| **DLQ** | Manual | Configurável no Event Invoke Config |
| **Resultado** | Retorna para o cliente | Descartado (a menos que tenha destino) |

## Event Invoke Config (Retry + DLQ)

```hcl
resource "aws_lambda_function" "async_fn" {
  # Configurar retry e DLQ para invocações assíncronas
  event_invoke_config {
    maximum_event_age_in_seconds = 3600
    maximum_retry_attempts       = 2
    
    destination_config {
      on_failure {
        destination = aws_sqs_queue.dlq.arn
      }
      on_success {
        destination = aws_sns_topic.success.arn
      }
    }
  }
}
```

## Destinos (Destinations)

A partir de novembro de 2019, você pode configurar destinos para o resultado da execução:

```hcl
resource "aws_lambda_function_event_invoke_config" "dest" {
  function_name = aws_lambda_function.processa.function_name
  
  destination_config {
    on_success {
      destination = aws_sqs_queue.resultado.arn
    }
    on_failure {
      destination = aws_sqs_queue.dlq.arn
    }
  }
}
```

Destinos suportados: SQS, SNS, Lambda, EventBridge.

## Code Signing

```hcl
resource "aws_signer_signing_profile" "lambda_signer" {
  platform_id = "AWSLambda-SHA384-ECDSA"
}

resource "aws_lambda_code_signing_config" "config" {
  allowed_publishers {
    signing_profile_version_arns = [aws_signer_signing_profile.lambda_signer.version_arn]
  }
  description = "Code signing config for Lambda"
}

resource "aws_lambda_function" "app" {
  code_signing_config_arn = aws_lambda_code_signing_config.config.arn
}
```

Garante que apenas código assinado por você seja executado.

## Controle de Concorrência

```hcl
# Reservado: apenas esta função usa
resource "aws_lambda_function" "critical" {
  reserved_concurrent_executions = 10
}

# Sem reserva: compete com outras funções (até o limite da conta)
resource "aws_lambda_function" "normal" {
  # sem reserved_concurrent_executions
}
```

**Sem reserva:** se uma função fizer pico (ex: processamento de 10M eventos), ela pode consumir toda a concorrência da conta e throttlear as outras.

## Monitoramento

### Métricas padrão (CloudWatch)

| Métrica | Descrição |
|---|---|
| **Invocations** | Número de execuções |
| **Errors** | Exceções não tratadas |
| **Duration** | Tempo médio de execução (ms) |
| **Throttles** | Execuções rejeitadas (limite de concorrência) |
| **ConcurrentExecutions** | Execuções simultâneas |
| **ProvisionedConcurrencyUtilization** | % de provisioned concurrency usado |
| **IteratorAge** | Atraso em stream (DynamoDB/Kinesis) |

### Alarmes Recomendados

```hcl
resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  alarm_name          = "lambda-erro-worker"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = 300
  statistic           = "Sum"
  threshold           = 0

  dimensions = {
    FunctionName = aws_lambda_function.worker.function_name
  }
  alarm_actions = [aws_sns_topic.alerts.arn]
}

resource "aws_cloudwatch_metric_alarm" "lambda_throttles" {
  alarm_name          = "lambda-throttle-worker"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "Throttles"
  namespace           = "AWS/Lambda"
  period              = 60
  statistic           = "Sum"
  threshold           = 5

  dimensions = {
    FunctionName = aws_lambda_function.worker.function_name
  }
  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

## Custos

| Componente | Preço |
|---|---|
| **1M requests** | $0.20 |
| **Tempo (x86)** | $0.0000166667/GB-s |
| **Tempo (ARM/Graviton)** | $0.0000133333/GB-s (20% mais barato) |
| **Provisioned Concurrency** | $0.0000041667/GB-s (ocioso) |
| **Lambda@Edge** | $0.00005/request |
| **SnapStart** | Grátis |

### Exemplo prático: função de 512 MB, 2s, 10M execuções/mês

```
Requests: 10.000.000 × $0.20/1M = $2,00
Tempo: 512 MB × 2s × 10M = 10.240.000 GB-s
  Preço: 10.240.000 × $0.0000166667 = $170,67
Total: ~$172,67/mês
```

Mesma carga em EC2 t3.medium: ~$30/mês. Lambda é mais caro para cargas constantes e mais barato para cargas esporádicas.

## Limitações Conhecidas

- **Cold start** não desaparece, apenas mitiga (Provisioned Concurrency ou SnapStart)
- **Logs custam caro**: CloudWatch Logs é um dos maiores custos inesperados
- **Não pode rodar mais de 15 min**: processos longos não cabem
- **Execução paralela limitada**: 1.000 concorrências padrão (pode aumentar)
- **Dependências nativas**: algumas bibliotecas Python (.so, .dll) podem não funcionar
- **Montagem de file system**: apenas EFS (não S3 como POSIX)

## Boas Práticas Consolidadas

1. **Crie clientes fora do handler** (reusa entre invocações warm)
2. **Menor deployment possível** (cold start mais rápido)
3. **Evite VPC a menos que necessário** (cold start 5-15s mais lento)
4. **Configure DLQ** para falhas em funções assíncronas
5. **Use layers** para dependências compartilhadas entre funções
6. **ARM/Graviton** para 20% de economia (se compatível)
7. **SnapStart** para Java/.NET/Python com cold start alto
8. **Reserved concurrency** para funções críticas (evita throttling)
9. **Monitoring**: alarme para erros e throttles (não espere o usuário reclamar)
10. **Teste de carga**: Lambda escala, mas sua dependência (banco, API) pode não aguentar
