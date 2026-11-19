# Regras de negócio

O sistema é um gerenciador de clientes, produtos e PDV para uma farmácia que
vende tanto à vista quanto fiado. Tudo aqui foi pedido pelo cliente; quando uma
regra parecer estranha, ela provavelmente veio do jeito que a farmácia trabalha
ou do sistema antigo que este substitui.

## Cadastros

### Clientes
Serve para consultar dados e vincular vendas. A farmácia não tem compromisso
com a completude dos dados: **só o nome é obrigatório** (validado na tela e no
servidor). Qualquer outro dado preenchido é guardado.

**Cliente avulso**: quem só quer comprar, sem cadastro, é lançado no cliente de
`id = 1` ("CLIENTE NAO INFORMADO"). Na tela de venda é o botão "Avulso".
Também dá para cadastrar um cliente novo direto da venda (botão ao lado da
busca).

### Funcionários
Serve **apenas** para registrar quem fez cada venda. Não existe login: na hora
da venda a pessoa escolhe o funcionário na lista, mesmo com o risco de alguém
escolher o nome de outro. Decisão consciente do cliente. Só o nome é
obrigatório.

### Produtos
Preço, nome, código de barras e o que mais for útil para vender. Obrigatórios:
descrição, preço de venda e código de barras. A busca da tela procura por
descrição e por código de barras.

Não há controle de estoque: a tabela de produtos do banco não tem coluna de
quantidade (já era assim no sistema antigo, e a estrutura do banco não pode ser
alterada).

## Vender (PDV)

Antes dos itens, a pessoa escolhe:
- **Cliente** (busca pelo nome) ou **Avulso**;
- **Funcionário** que está vendendo;
- **Forma de pagamento**: "Dinheiro" ou "Marcar" (fiado). Abre em "Marcar",
  que é o caso mais comum;
- **Informar valor**: se o cupom sai com os valores ou só com quantidade e
  descrição. Abre em "Não".

### Fluxo de lançamento de item (tudo pelo teclado)

1. **Código de barras ou nome** — passa o leitor, ou digita parte do nome.
   O Enter (ou o Enter automático do leitor) busca o produto.
   - Achou pelo código de barras: vai direto para o passo 2.
   - Não é código de barras: abre a lista de produtos com aquele nome. Um
     mesmo remédio costuma ter dezenas de apresentações (DIPIRONA tem ~100 no
     cadastro real), então a lista mostra até 200, o foco já cai no primeiro,
     as setas andam e o Enter escolhe. Várias palavras afinam a busca em
     qualquer ordem ("dipirona gotas" = "gotas dipirona"). Esc fecha e devolve
     o termo ao campo para refinar.
2. **Quantidade** — Enter vai para o desconto.
3. **Desconto (%)** — só porcentagem, de 0 a 100. Vazio = sem desconto. Enter
   registra o item na tabela e o foco volta ao código de barras.

O mesmo produto lido duas vezes sem desconto soma na mesma linha; com
desconto, cada leitura vira uma linha própria.

### Item avulso
Para vender algo que não está cadastrado (teste, regra interna): botão "Item
avulso", informa descrição, quantidade e valor unitário. É gravado no produto
`id = 1` com a descrição digitada.

### Tabela de itens
Cada linha pode ser editada (quantidade, preço, desconto %) ou excluída se foi
lançada errada. O rodapé mostra subtotal, desconto total e total.

### Finalizar
Grava a venda e os itens numa transação. Cada venda recebe um número "DOC" de 6
dígitos (impresso no cupom), no mesmo formato do sistema antigo. Em seguida
pergunta se quer imprimir.

## Impressão

Três pontos imprimem cupom: ao **finalizar a venda**, ao **acertar um fiado**
(Contas a Receber) e na **Movimentação** (reimpressão). Em todos, depois de
cada via a pergunta se repete ("imprimir novamente?") até a pessoa responder
não — assim ela tira quantas vias quiser.

O cupom é ESC/POS de 40 colunas, gerado no backend e enviado ao agente de
impressão do próprio PC (`print-agent`, em `localhost:9123`), que manda para a
impressora padrão do Windows. Mostra quantidade e descrição de cada item, e,
quando "Informar valor" está em Sim, os valores, subtotal, desconto e total.
Rodapé com assinatura e DOC.

## Movimentação

Consulta de todas as vendas, com busca e paginação no servidor (são dezenas de
milhares). Clicar na linha abre o detalhe com os itens, e dali dá para
**reimprimir** ou **cancelar a venda** (soft delete da venda e dos itens).

## Contas a Receber (acerto de fiado)

Quando o cliente volta para pagar o que comprou em "Marcar":

1. Informa o **cliente**. A tela lista **cada item** de cada venda em aberto
   dele, um por um — porque às vezes o cliente quer pagar só o item X da venda
   Y.
2. Marca os itens que estão sendo pagos (vários de uma vez, ou "selecionar
   todos").
3. Escolhe o funcionário e:
   - **Dar Baixa**: paga exatamente o que foi marcado;
   - **Resto de Conta**: o cliente entrega um valor qualquer (ex.: deve 1.000
     e paga 500). Informa quanto foi pago.

Como o banco não guarda pagamento por item, a baixa age na **venda**: as vendas
dos itens marcados são fechadas, e a diferença entre o total delas e o que foi
pago vira uma **venda nova em aberto com um item "RESTO DE CONTA"**. É
exatamente como o sistema antigo fazia. A tela mostra antes de confirmar
quantas vendas serão fechadas e quanto vira resto de conta.

Depois da baixa, oferece o cupom: o do resto de conta (o que o cliente ainda
deve), ou o da venda quitada quando não sobrou nada.

## Outras telas

- **Início**: vendas do dia, fiado em aberto e últimas vendas.
- **Cobrança**: só consulta — contas em aberto há mais de N dias, das mais
  antigas para as mais novas.
- **Fechamento de Caixa**: resumo de um dia — vendas no dia, recebido em
  dinheiro, o que ficou pendente (fiado), recebido de dívidas antigas, e o
  total por funcionário.
