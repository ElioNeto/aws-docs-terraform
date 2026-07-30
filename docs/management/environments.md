# Ambientes: Dev / Staging / Prod

Estrutura de ambientes para gerenciar múltiplos stages.

## Estrutura com Workspaces (Terraform)

Usando `terraform workspace` para isolar ambientes no mesmo diretório.

```bash
# Criar workspaces
terraform workspace new dev
terraform workspace new staging
terraform workspace new prod

# Listar
terraform workspace list

# Selecionar
terraform workspace select dev
```

## Exemplo: Múltiplos Ambientes

### `environments/dev.tfvars`

```hcl
environment = "dev"
instance_type = "t3.micro"
db_instance_class = "db.t3.micro"
min_size = 1
max_size = 2
desired_capacity = 1
domain = "dev.minhaempresa.com.br"
```

### `environments/staging.tfvars`

```hcl
environment = "staging"
instance_type = "t3.small"
db_instance_class = "db.t3.small"
min_size = 2
max_size = 4
desired_capacity = 2
domain = "staging.minhaempresa.com.br"
```

### `environments/prod.tfvars`

```hcl
environment = "prod"
instance_type = "t3.large"
db_instance_class = "db.r6g.large"
min_size = 3
max_size = 10
desired_capacity = 3
domain = "minhaempresa.com.br"
```

## Aplicar

```bash
# Dev
terraform workspace select dev
terraform apply -var-file=environments/dev.tfvars

# Prod
terraform workspace select prod
terraform apply -var-file=environments/prod.tfvars
```

## Key Mapper por Ambiente

```hcl
# backend.hcl dinâmico via workspace
terraform {
  backend "s3" {
    key = "proposta-1/${terraform.workspace}/terraform.tfstate"
  }
}
```

## Estrutura Alternativa com Terragrunt

```
proposals/
  1-fargate/
    terragrunt.hcl      ← raiz
    dev/
      terragrunt.hcl    ← overrides dev
    prod/
      terragrunt.hcl    ← overrides prod
```

### `terragrunt.hcl` (raiz)

```hcl
remote_state {
  backend = "s3"
  config = {
    bucket         = "terraform-state-${get_env("ENV", "dev")}"
    key            = "${path_relative_to_include()}/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-lock"
  }
}
```

## Tags por Ambiente

```hcl
locals {
  tags = {
    Environment = var.environment
    ManagedBy   = "Terraform"
    CostCenter  = lookup(var.cost_centers, var.environment, "000")
    DeployedAt  = timestamp()
  }
}
```

## Diferenciais por Ambiente

| Aspecto | Dev | Staging | Prod |
|---|---|---|---|
| Multi-AZ | Não | Sim | Sim |
| Backup | 7 dias | 14 dias | 35 dias |
| Min size | 1 | 2 | 3 |
| Instance type | Micro | Small | Large+ |
| Domínio | dev.* | staging.* | *.com.br |
| Deploy | Automático | Manual | Aprovação |
