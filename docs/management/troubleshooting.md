# Troubleshooting Guide

Problemas comuns ao implementar as propostas e como resolvê-los.

---

## 1. Erros de Permissão IAM

### "AccessDenied" ao criar recursos

```
Error: creating EC2 Instance: AccessDenied: User: arn:aws:iam::123456789012:user/me
is not authorized to perform: ec2:RunInstances
```

**Causa:** A política IAM do usuário ou role não inclui as permissões necessárias.

**Solução:**

```bash
# Verificar qual política está faltando
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:user/me \
  --action-names ec2:RunInstances ec2:DescribeInstances
```

**Prevenção:** Use políticas AWS managed como `AdministratorAccess` para testes, ou crie uma política custom com as permissões exatas do Terraform.

### "Cannot assume role" no ECS / Lambda

```
StatusCode: 400, ErrorCode: ValidationError, Message: 
IAM Role arn:aws:iam::123456789012:role/ecs-task-role 
cannot be assumed by principal ecs-tasks.amazonaws.com
```

**Causa:** A trust policy da role não lista o serviço correto.

**Solução:**

```hcl
# Trust policy correta para ECS
assume_role_policy = jsonencode({
  Statement = [{
    Effect = "Allow"
    Principal = { Service = "ecs-tasks.amazonaws.com" }
    Action = "sts:AssumeRole"
  }]
})
```

**Trust policy para Lambda:**

```hcl
Principal = { Service = "lambda.amazonaws.com" }
```

---

## 2. Timeout de Rede

### "timeout while waiting for state to become 'success'"

**Causa:** O recurso demorou mais que o timeout padrão do Terraform (geralmente 10-40 min).

**Solução:**

```hcl
resource "aws_db_instance" "postgres" {
  # ...
  timeouts {
    create = "60m"
    update = "120m"
    delete = "30m"
  }
}
```

### Lambda timeout em VPC

```
Task timed out after 300.00 seconds
```

**Causa:** Lambda dentro de VPC sem NAT Gateway ou VPC Endpoint para acessar serviços externos.

**Solução:**

```bash
# Verificar resolução de DNS da Lambda
# 1. Adicionar VPC Endpoint para S3, DynamoDB, ECR
# 2. Ou usar NAT Gateway na VPC
# 3. Ou configurar a Lambda sem VPC (se não precisar de RDS)
```

---

## 3. ECS / Fargate

### "Service did not stabilize" - Tasks não ficam RUNNING

```bash
# Verificar logs da task
aws ecs describe-tasks \
  --cluster nome-cluster \
  --tasks $(aws ecs list-tasks --cluster nome-cluster --query 'taskArns[0]' --output text) \
  --query 'tasks[0].containers[0].lastStatus'
```

**Causas comuns:**
1. Imagem não encontrada no ECR
2. Falta de permissão ECR (Execution Role)
3. Health check do ALB falhando
4. Porta errada no container

**Debug:**

```bash
# Verificar logs do ECS
aws logs get-log-events \
  --log-group-name /ecs/nome-cluster \
  --log-stream-name $(aws logs describe-log-streams \
    --log-group-name /ecs/nome-cluster --order-by LastEventTime \
    --descending --max-results 1 --query 'logStreams[0].logStreamName' --output text)
```

---

## 4. RDS / Aurora

### "Cannot connect to PostgreSQL" do worker

```
psql: error: connection to server at "db.internal" (10.0.x.x), port 5432 failed:
Connection timed out
```

**Causas:**
1. Security Group do RDS não permite tráfego do SG do worker
2. Worker está em subnet pública sem acesso à subnet privada do RDS
3. O worker e o RDS estão em VPCs diferentes

**Solução:**

```bash
# Verificar SGs
aws ec2 describe-security-groups \
  --group-ids sg-do-rds \
  --query 'SecurityGroups[0].IpPermissions[?ToPort==`5432`]'
```

### Conexões excessivas no RDS

```
FATAL: remaining connection slots are reserved for non-replication superuser connections
```

**Causa:** Workers criam mais conexões que o `max_connections` do RDS.

**Solução:**

```hcl
resource "aws_db_parameter_group" "postgres" {
  family = "postgres16"
  parameter {
    name  = "max_connections"
    value = "200"
  }
}
```

Ou use **pgBouncer** (connection pooling) entre os workers e o RDS.

---

## 5. SQS

### Mensagens acumulando na fila (não processadas)

```bash
# Verificar profundidade da fila
aws sqs get-queue-attributes \
  --queue-url https://sqs.us-east-1.amazonaws.com/123456789012/fila \
  --attribute-names ApproximateNumberOfMessagesVisible
```

**Causas:**
1. Workers estão ocupados / crasharam
2. Visibility timeout muito baixo (mensagens voltam para fila)
3. Dead Letter Queue está recebendo todas as mensagens

**Solução:**

```bash
# Verificar DLQ
aws sqs receive-message --queue-url https://sqs.us-east-1.amazonaws.com/123456789012/dlq

# Aumentar visibility timeout (mínimo 6x o tempo de processamento)
aws sqs set-queue-attributes \
  --queue-url https://sqs.us-east-1.amazonaws.com/123456789012/fila \
  --attributes VisibilityTimeout=900
```

---

## 6. EKS / Kubernetes

### Pods em CrashLoopBackOff

```bash
kubectl describe pod nome-pod -n namespace
kubectl logs nome-pod -n namespace --previous
```

**Causas comuns:**
1. Imagem não encontrada (ECR sem pull secrets)
2. Resource limits muito baixos (OOMKilled)
3. Variáveis de ambiente ausentes

### IRSA não funciona

```bash
# Verificar se o service account tem a annotation correta
kubectl describe sa worker-sa -n default

# A annotation deve ser:
# eks.amazonaws.com/role-arn: arn:aws:iam::123456789012:role/eks-worker
```

---

## 7. Lambda

### Cold Start lento (>5s)

**Causa:** Lambda em VPC precisa criar ENI antes de executar.

**Solução:**
1. Provisioned Concurrency (mantém N instâncias aquecidas)
2. SnapStart (Java, Python, .NET)
3. Remover VPC se não acessar RDS ou ElastiCache

```hcl
resource "aws_lambda_function" "worker" {
  # Provisioned Concurrency
  reserved_concurrent_executions = 10
}

# Ou SnapStart (suportado para Python 3.12+)
resource "aws_lambda_function" "api" {
  snap_start {
    apply_on = "PublishedVersions"
  }
}
```

---

## 8. Terraform

### "Invalid state lock" no S3

```
Error: Error acquiring the state lock
```

**Causa:** Outro processo segurando o lock no DynamoDB.

**Solução:**

```bash
# Forçar remoção do lock (cuidado!)
aws dynamodb delete-item \
  --table-name terraform-lock \
  --key '{"LockID": {"S": "terraform-state/bucket/stack.tfstate-md5"}}'
```

### "Resource already exists" ao criar

```
Error: creating RDS DB Instance: AlreadyExistsException
```

**Causa:** Recurso foi criado manualmente ou em outro stack.

**Solução:**

```bash
# Importar recurso existente para o state
 terraform import aws_db_instance.postgres nome-do-db
```

---

## 9. CloudWatch / Logs

### Logs não aparecem no CloudWatch

**Causas:**
1. Permissão IAM faltando (`logs:CreateLogStream`, `logs:PutLogEvents`)
2. Grupo de logs não existe
3. Agente CloudWatch não instalado / configurado

**Solução:**

```bash
# Verificar se o grupo existe
aws logs describe-log-groups --log-group-name-prefix /ecs/

# Testar envio manual de log
aws logs put-log-events \
  --log-group-name /ecs/nome-grupo \
  --log-stream-name test \
  --log-events timestamp=$(date +%s000),message="test"
```

---

## 10. Erros de Terraform Apply

### "Error loading state: S3 bucket does not exist"

**Causa:** O bucket S3 do backend remoto precisa ser criado antes do primeiro apply.

**Solução:**

```bash
# Criar bucket manualmente no console ou CLI
aws s3 mb s3://terraform-state-minhaempresa
aws dynamodb create-table \
  --table-name terraform-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST
```

Ou use um backend local para o primeiro apply, depois migre para remoto.

---

## Comandos de Diagnóstico Rápido

```bash
# Testar credenciais AWS
aws sts get-caller-identity

# Verificar SGs
aws ec2 describe-security-groups --group-ids sg-xxx

# Verificar logs do ECS
aws logs tail /ecs/nome-grupo --since 5m

# Verificar fila SQS
aws sqs get-queue-attributes --queue-url <url> --attribute-names All

# Verificar health do ALB
aws elbv2 describe-target-health --target-group-arn <arn>

# SSH via Session Manager
aws ssm start-session --target i-xxx
```
