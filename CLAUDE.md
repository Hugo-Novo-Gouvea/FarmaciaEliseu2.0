# CLAUDE.md

Sistema da **Farmácia do Eliseu**: cadastro de clientes, funcionários e produtos
+ PDV, trabalhando tanto com venda à vista ("Dinheiro") quanto fiado
("Marcar"). Roda numa máquina servidor da farmácia e é acessado pelo navegador
nos outros PCs da rede. Todo texto de tela, código e documentação é em
português do Brasil.

Leia antes de mexer:
- [docs/regras-de-negocio.md](docs/regras-de-negocio.md) — o que o cliente pediu, tela por tela.
- [docs/banco-de-dados.md](docs/banco-de-dados.md) — esquema e armadilhas do banco real.
- [docs/decisoes.md](docs/decisoes.md) — decisões já tomadas (não reabrir) e pendências.

## Regras que não se negociam

**Banco de dados do cliente**
- **Nunca alterar a estrutura do banco** (sem migrations, sem `ALTER TABLE`, sem
  índice novo). O EF Core só mapeia tabelas que já existem (Fluent API em
  `FarmaciaContext.cs`). Se uma funcionalidade "precisa" de coluna nova, ela
  precisa ser resolvida com as colunas que existem — isso já aconteceu uma vez
  e quebrou o sistema no cliente (ver `docs/decisoes.md`).
- **Nunca excluir registro existente.** Exclusão no sistema é sempre soft
  delete (`deletado = true`); nenhum endpoint faz `DELETE FROM`.
- **Testes**: só pode apagar o que você mesmo criou, e pelas próprias telas/
  endpoints do sistema (soft delete). Antes de testar, tire uma foto do banco
  (contagens ativas + `max(id)` de cada tabela + dívida em aberto); no fim,
  confira que tudo voltou a bater e que nenhum id antigo foi alterado.
- Teste contra `farmaciaEliseu2` (cópia restaurada do banco real, mesma
  estrutura da produção). O `FarmaciaEliseu` local tem uma coluna a mais que o
  cliente não tem, então "funcionar nele" não prova nada.
- Senhas de banco nunca entram em arquivo versionado (dev: `dotnet
  user-secrets`; produção: `appsettings.Production.json`, que está no
  `.gitignore`).

**Interface**
- A aparência atual (tema vermelho em `frontend/src/theme.ts`, MUI, menu
  lateral) foi **exigência do cliente**. Componentes novos seguem os padrões que
  já existem nas telas; não introduzir outro estilo.
- Fiado se chama **"Marcar"** na tela. Desconto é **só em %**.
- Toda impressão passa por `perguntarEImprimir`: pergunta em loop ("imprimir
  novamente?") até a pessoa dizer não, para tirar quantas vias quiser.
- Mudou tela: rode, tire screenshot e mostre ao usuário.

## Comandos

```bash
# Backend (API + cupom) — http://localhost:5080
cd backend/FarmaciaEliseu.Api && dotnet run

# Apontando para a cópia do banco do cliente (recomendado para testar)
ConnectionStrings__FarmaciaEliseu='Host=localhost;Port=5432;Database=farmaciaEliseu2;Username=postgres;Password=...' \
  dotnet run --urls http://localhost:5080

# Frontend — http://localhost:5173 (proxy /api -> 5080)
cd frontend && npm run dev

# Verificações
cd frontend && npx tsc --noEmit -p tsconfig.app.json && npm run lint
cd backend/FarmaciaEliseu.Api && dotnet build

# Pacote para o pendrive do cliente (gera PARA-O-PENDRIVE/)
powershell -ExecutionPolicy Bypass -File deploy/gerar-pacote.ps1
```

`psql` não está no PATH: use `"/c/Program Files/PostgreSQL/18/bin/psql.exe"`.

Testes de interface são feitos com Playwright num diretório temporário (não há
suíte versionada). Para testar impressão sem imprimir de verdade, intercepte o
agente: `page.route('http://localhost:9123/**', r => r.fulfill({ status: 200, body: '{"ok":true}' }))`.

## Estrutura

```
backend/FarmaciaEliseu.Api/   ASP.NET Core 10 + EF Core (Npgsql). Serve a API e,
                              em produção, também o front buildado (wwwroot).
  Controllers/                Um por recurso. VendasController (PDV),
                              ItensReceberController (baixa de fiado / resto de conta),
                              MovimentosController (consulta, cupom, cancelar).
  Services/CupomService.cs    Gera o cupom ESC/POS (40 colunas) em Base64.
frontend/                     React + TypeScript + Vite + MUI.
  src/pages/                  Uma página por item do menu.
  src/components/CrudPage.tsx CRUD genérico usado por Clientes/Funcionários/Produtos.
  src/printing/               Pergunta-e-imprime + cliente do agente local.
print-agent/                  Programa que roda em cada PC com impressora térmica
                              (localhost:9123) e manda os bytes crus para ela.
deploy/                       gerar-pacote.ps1 + instalador/ (o que vai no pendrive).
docs/                         Regras de negócio, banco e decisões.
```

## Armadilhas conhecidas

- Cliente avulso é `clientes_id = 1` ("CLIENTE NAO INFORMADO"); produto avulso
  é `produtos_id = 1`, com descrição livre gravada em `produtos_descricao`.
- Baixa de fiado acontece **no nível da venda**, não do item: não existe coluna
  de pagamento por item no banco do cliente. O que não foi pago vira uma venda
  nova com um item "RESTO DE CONTA" (igual ao sistema antigo).
- "Em aberto" = `data_pagamento IS NULL`. Existem vendas antigas com a data
  sentinela `1901-01-01` (522 na cópia do cliente) que hoje **não** contam como
  em aberto.
- ~60 mil produtos: buscas de produto são sempre no backend.
- 787 produtos têm `\r\n` no fim da descrição; o cupom limpa isso na impressão.
- Não existe coluna de estoque em `produtos` — o sistema não controla
  quantidade em estoque.
- O instalador precisa ser regerado (`gerar-pacote.ps1`) a cada mudança antes
  de ir ao cliente; o zip não se atualiza sozinho.
