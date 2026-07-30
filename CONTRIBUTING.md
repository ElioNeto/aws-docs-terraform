# Contribuindo

Guia de setup local para desenvolver e testar as propostas Terraform.

## Pré-requisitos

```bash
# 1. tfenv (versão do Terraform)
git clone https://github.com/tfutils/tfenv.git ~/.tfenv
echo 'export PATH="$HOME/.tfenv/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
tfenv install 1.7.5
tfenv use 1.7.5

# 2. AWS CLI
pip install awscli
aws configure

# 3. pre-commit hooks
pip install pre-commit
pre-commit install

# 4. direnv (opcional)
# Gerencia variáveis de ambiente por diretório
echo 'eval "$(direnv hook bash)"' >> ~/.bashrc
```

## Setup do Projeto

```bash
git clone git@github.com:ElioNeto/aws-docs-terraform.git
cd aws-docs-terraform

# Escolher uma proposta para trabalhar
cd proposals/1-fargate

# Inicializar Terraform
terraform init

# Validar
terraform validate

# Ver formato
terraform fmt -check
```

## Variáveis de Ambiente

Crie um arquivo `.envrc` na raiz da proposta:

```bash
# .envrc
export AWS_REGION=us-east-1
export TF_VAR_db_password="dev-password-123"
export TF_VAR_datadog_api_key=""
export TF_VAR_domain="dev.minhaempresa.com.br"
export TF_VAR_certificate_arn="arn:aws:acm:us-east-1:123456789012:certificate/xxx"
export TF_VAR_alert_email="dev@minhaempresa.com"
```

Ative com `direnv allow`.

## Workflow de Desenvolvimento

```bash
# 1. Criar branch
git checkout -b feat/minha-melhoria

# 2. Fazer alterações
# Editar arquivos .tf

# 3. Validar localmente
terraform fmt -check
terraform validate
tflint

# 4. Testar (se possível em ambiente dev)
terraform plan -var-file=dev.tfvars

# 5. Commitar
git add -A
git commit -m "feat: minha melhoria"

# 6. Abrir PR para main
git push origin feat/minha-melhoria
```

## Estrutura de Branches

| Branch | Uso |
|---|---|
| `main` | Produção (GitHub Pages + docs) |
| `feat/*` | Novas funcionalidades |
| `fix/*` | Correções |
| `docs/*` | Documentação |

## CI/CD

O repositório possui duas pipelines:

1. **Build and Deploy MkDocs** — Gera o site estático e publica no GitHub Pages
2. **Terraform Checks** — Valida sintaxe e formatação dos arquivos .tf

Ambas rodam automaticamente em push para `main`.

## Convenções de Código

### Terraform

- Use `terraform fmt` antes de commitar
- Nomes de recursos em `snake_case`
- Tags obrigatórias: `Name`, `Environment`, `ManagedBy`
- Variáveis sempre com `description` e `type`
- Outputs com `description`

### Markdown (documentação)

- Tabelas com formatação alinhada
- Code blocks com linguagem especificada (`hcl`, `bash`, `python`)
- Imagens em formato PNG
- Diagramas Mermaid para arquitetura

## Reportando Problemas

Abra uma issue em https://github.com/ElioNeto/aws-docs-terraform/issues

Inclua:
- Proposta afetada (1-5)
- Serviço AWS relacionado
- Terraform output relevante
- Código mínimo para reproduzir
