# Farmácia do Eliseu

Sistema de gestão da Farmácia do Eliseu: cadastro de clientes, funcionários e
produtos, PDV com venda à vista e fiado ("Marcar"), acerto de fiado com
"Resto de Conta" e impressão de cupom em impressora térmica.

Substitui o sistema antigo da farmácia **usando o mesmo banco PostgreSQL**, sem
alterar a estrutura dele.

## Stack

| Parte | Tecnologia |
|---|---|
| `backend/` | ASP.NET Core 10 + EF Core (Npgsql). API REST e, em produção, também serve a tela. |
| `frontend/` | React + TypeScript + Vite + MUI. |
| `print-agent/` | Serviço pequeno (.NET) que roda em cada PC com impressora térmica e imprime o cupom ESC/POS. |
| `deploy/` | Gerador do pacote de instalação e scripts do instalador. |
| `docs/` | Regras de negócio, banco de dados, decisões e pendências. |

## Rodando em desenvolvimento

Pré-requisitos: .NET SDK 10, Node 20+, PostgreSQL com uma cópia do banco.

```bash
# 1. Senha do banco (uma vez; fica fora do repositório)
cd backend/FarmaciaEliseu.Api
dotnet user-secrets set "ConnectionStrings:FarmaciaEliseu" "Host=localhost;Port=5432;Database=farmaciaEliseu2;Username=postgres;Password=..."

# 2. Backend — http://localhost:5080
dotnet run

# 3. Frontend — http://localhost:5173
cd ../../frontend && npm install && npm run dev
```

Para imprimir de verdade em desenvolvimento, rode também o agente:
`cd print-agent/FarmaciaEliseu.PrintAgent && dotnet run`.

## Levando para o cliente

```powershell
powershell -ExecutionPolicy Bypass -File deploy\gerar-pacote.ps1
```

Gera `PARA-O-PENDRIVE/`. Detalhes em [deploy/README.md](deploy/README.md).

## Documentação

- [docs/regras-de-negocio.md](docs/regras-de-negocio.md) — como cada tela funciona e por quê.
- [docs/banco-de-dados.md](docs/banco-de-dados.md) — esquema, onde está cada banco, dados que exigem cuidado.
- [docs/decisoes.md](docs/decisoes.md) — decisões tomadas com o cliente e pendências.
- [CLAUDE.md](CLAUDE.md) — regras de trabalho para o Claude Code neste repositório.
