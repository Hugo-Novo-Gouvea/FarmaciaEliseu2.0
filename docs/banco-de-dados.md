# Banco de dados

PostgreSQL herdado do sistema antigo da farmácia. **A estrutura não pode ser
alterada e nenhum registro existente pode ser apagado** — o sistema só lê e
grava nas colunas que já existem, e exclusão é sempre `deletado = true`.

## Onde está cada banco

| Banco | Onde | Para quê |
|---|---|---|
| `farmaciaEliseu` | servidor do cliente (PostgreSQL 16) | produção. O nome tem `f` minúsculo — o PostgreSQL diferencia. |
| `farmaciaEliseu2` | máquina de desenvolvimento | cópia restaurada do backup real do cliente (16/09/2026). **Use este para testar.** |
| `FarmaciaEliseu` | máquina de desenvolvimento | cópia mais antiga, com uma coluna a mais (`itens_por_movimento.data_pagamento_item`) que **não existe no cliente**. Não confie em testes feitos só nele. |

O backup original fica em `backup-banco/` (fora do git — tem dados pessoais
reais). O arquivo em formato custom (`backup_20260916.sql`, 13 MB) é o melhor
para restaurar: `pg_restore -d <banco_novo> backup_20260916.sql`.

O banco do cliente tem as 5 tabelas em **dois schemas**: `public` (o vivo,
usado pelo sistema) e `codigo` (uma cópia parada desde janeiro/2026). Ignore
o `codigo`.

## Tabelas (schema `public`, conferido no banco do cliente)

Nenhuma FOREIGN KEY é declarada: os relacionamentos são mantidos pela
aplicação, e nomes/descrições são copiados (desnormalizados) para as tabelas
filhas no momento da venda. Todas têm `deletado boolean` e datas de cadastro/
último registro.

**clientes** — `clientes_id`, `nome`, `endereco`, `rg`, `cpf`, `telefone`,
`celular`, `data_nascimento` (*date* no cliente, *timestamp* na cópia antiga —
não causa problema), `codigo_fichario`.

**funcionarios** — `funcionarios_id`, `nome`, `codigo_antigo` (dado do sistema
antigo; não aparece na tela e é preservado na edição).

**produtos** — `produtos_id`, `descricao`, `unidade_medida`, `preco_compra`
(não aparece na tela; preservado na edição), `preco_venda`, `localizacao`,
`laboratorio`, `principio`, `generico`, `codigo_produto`, `codigo_barras`.
Não existe coluna de estoque.

**movimentos** (vendas) — `movimentos_id`, `codigo_movimento` (o "DOC"),
`clientes_id`/`clientes_nome`, `funcionarios_id`/`funcionarios_nome`,
`valor_total`, `desconto_total`, `valor_pago`, `data_venda`, `data_pagamento`.

**itens_por_movimento** — `ipm_id`, `movimentos_id`, `produtos_id`,
`produtos_descricao`, `produtos_codigo_produto`, `quantidade`,
`preco_unitario_dia_venda`, `preco_total_dia_venda`, `preco_unitario_atual`,
`preco_total_atual`. São 12 colunas; **não há coluna de pagamento por item**.

## Como as regras de negócio viram dados

Não existe coluna de "forma de pagamento". Ela é representada assim:

| Situação | `data_pagamento` | `valor_pago` |
|---|---|---|
| Venda em Dinheiro | data da venda | = `valor_total` |
| Venda Marcar (fiado), em aberto | `NULL` | 0 |
| Fiado acertado | data do acerto | = `valor_total` |

- `valor_total` já é líquido de desconto, e é sempre igual à soma de
  `preco_total_dia_venda` dos itens (o desconto % de cada linha é aplicado no
  preço unitário gravado). `desconto_total` guarda a soma dos descontos, para
  o cupom mostrar SUBTOTAL / DESCONTO.
- **Resto de conta**: venda nova em aberto com um único item de descrição
  `RESTO DE CONTA`. O sistema antigo já trabalhava assim.
- **Cliente avulso** = `clientes_id 1` ("CLIENTE NAO INFORMADO"); **produto
  avulso** = `produtos_id 1` ("PRODUTO GENERICO"), com a descrição digitada
  gravada em `produtos_descricao`.
- **`codigo_movimento`** (DOC): no sistema antigo é um número de até 6 dígitos
  **sem ordem e com repetições** (não é chave). O sistema gera um aleatório de
  6 dígitos (`CodigoMovimentoGerador`). Vendas criadas antes de 20/10/2026 por
  este sistema ficaram com 0.

## Dados que exigem cuidado

- **Data sentinela `1901-01-01`** em `data_pagamento`: vendas antigas (522 na
  cópia do cliente) com essa data e `valor_pago = 0`. Hoje são tratadas como
  pagas (fora do Contas a Receber). Ver `decisoes.md`.
- **Descrições com `\r\n`**: 787 produtos terminam com quebra de linha na
  descrição. Na tela não aparece; no cupom quebrava a linha do item. O
  `CupomService` limpa caracteres de controle ao imprimir.
- **Produtos com preço 0,00**: existem no cadastro (o sistema antigo
  permitia). Aparecem na busca normalmente.
- **Volume** (cópia de 16/09): ~65 mil vendas, ~160 mil itens, ~60 mil
  produtos, ~1.600 clientes. Listagens de vendas e buscas de produto são
  sempre paginadas/limitadas no servidor.
