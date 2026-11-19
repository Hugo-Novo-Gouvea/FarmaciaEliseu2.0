using FarmaciaEliseu.Api.Data;
using FarmaciaEliseu.Api.DTOs;
using FarmaciaEliseu.Api.Models;
using FarmaciaEliseu.Api.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace FarmaciaEliseu.Api.Controllers;

// Quitação por item (não pela venda inteira): permite marcar itens
// específicos de diferentes vendas em aberto como pagos, e opcionalmente
// lançar um único item novo "RESTO DE CONTA" com a diferença quando o valor
// pago for menor que o total dos itens selecionados.
[ApiController]
[Route("api/[controller]")]
public class ItensReceberController : ControllerBase
{
    private const int ProdutoAvulsoId = 1;

    private readonly FarmaciaContext _context;

    public ItensReceberController(FarmaciaContext context)
    {
        _context = context;
    }

    // Item em aberto = item de uma venda que ainda nao foi paga. O banco da
    // farmacia nao guarda pagamento por item (nao existe coluna para isso), e o
    // sistema antigo sempre trabalhou assim: quem e pago ou nao e a VENDA. Os
    // itens aqui servem para o operador enxergar o que compoe a divida e
    // escolher quanto o cliente esta pagando.
    [HttpGet]
    public async Task<ActionResult<PagedResult<ItemPendenteDto>>> GetAll(
        [FromQuery] int page = 1,
        [FromQuery] int pageSize = 25,
        [FromQuery] string? search = null,
        [FromQuery] int? clientesId = null)
    {
        page = Math.Max(page, 1);
        pageSize = Math.Clamp(pageSize, 1, 200);

        var query =
            (from item in _context.ItensPorMovimento
             join mov in _context.Movimentos on item.MovimentosId equals mov.MovimentosId
             where mov.DataPagamento == null
             select new { item, mov }).AsNoTracking();

        if (clientesId is not null)
        {
            query = query.Where(x => x.mov.ClientesId == clientesId);
        }

        if (!string.IsNullOrWhiteSpace(search))
        {
            var term = search.Trim();
            query = query.Where(x =>
                (x.mov.ClientesNome != null && EF.Functions.ILike(x.mov.ClientesNome, $"%{term}%")) ||
                (x.item.ProdutosDescricao != null && EF.Functions.ILike(x.item.ProdutosDescricao, $"%{term}%")));
        }

        var totalCount = await query.CountAsync();
        var pagina = await query
            .OrderByDescending(x => x.mov.DataVenda)
            .Skip((page - 1) * pageSize)
            .Take(pageSize)
            .ToListAsync();

        var itens = pagina.Select(x => new ItemPendenteDto(
            x.item.IpmId, x.mov.MovimentosId, x.mov.CodigoMovimento, x.mov.ClientesId, x.mov.ClientesNome,
            x.item.ProdutosDescricao, x.item.ProdutosCodigoProduto, x.item.Quantidade,
            x.item.PrecoTotalDiaVenda, x.mov.DataVenda));

        return Ok(new PagedResult<ItemPendenteDto>(itens, totalCount));
    }

    // Baixa no nivel da VENDA, que e a unica granularidade que o banco da
    // farmacia suporta (nao existe coluna de pagamento por item). O fluxo e o
    // mesmo que o sistema antigo sempre usou, e que ja deixou mais de 4 mil
    // lancamentos no banco:
    //   1. as vendas dos itens selecionados sao fechadas;
    //   2. o que sobrou delas (o que o cliente nao pagou agora) vira uma venda
    //      nova em aberto com um item "RESTO DE CONTA".
    // O fechamento das vendas e atomico (WHERE data_pagamento IS NULL): se duas
    // pessoas fizerem a baixa das mesmas vendas ao mesmo tempo, so a primeira
    // passa; a segunda recebe conflito em vez de gerar dois "resto de conta".
    [HttpPost("quitar")]
    public async Task<ActionResult<QuitarItensResultDto>> Quitar(QuitarItensInputDto dto)
    {
        if (dto.IpmIds is null || dto.IpmIds.Count == 0)
        {
            return BadRequest("Selecione ao menos um item.");
        }

        // Tudo em centavos. A tela soma os itens em ponto flutuante (22,99 + 36,44
        // + 8,99 chega como 68,41999999999999) e o banco antigo tem itens com 4
        // casas (320,6345). Sem arredondar, quitar a conta inteira deixava um
        // "Resto de Conta" fantasma de R$ 0,00 em aberto - ou era recusado como
        // "maior que o total", dependendo do lado para onde a conta errava.
        var valorPago = Math.Round(dto.ValorPago, 2, MidpointRounding.AwayFromZero);

        if (valorPago <= 0)
        {
            return BadRequest("O valor pago deve ser maior que zero.");
        }

        var idsUnicos = dto.IpmIds.Distinct().ToList();
        var agora = DateTime.Now;

        await using var transaction = await _context.Database.BeginTransactionAsync();

        var itensSelecionados = await _context.ItensPorMovimento
            .AsNoTracking()
            .Where(i => idsUnicos.Contains(i.IpmId))
            .ToListAsync();

        if (itensSelecionados.Count != idsUnicos.Count)
        {
            await transaction.RollbackAsync();
            return Conflict("Algum item selecionado não foi encontrado. Atualize a lista e tente novamente.");
        }

        var movimentosIds = itensSelecionados.Select(i => i.MovimentosId!.Value).Distinct().ToList();
        var movimentos = await _context.Movimentos
            .AsNoTracking()
            .Where(m => movimentosIds.Contains(m.MovimentosId))
            .ToListAsync();

        var clientesIds = movimentos.Select(m => m.ClientesId).Distinct().ToList();
        if (clientesIds.Count > 1)
        {
            await transaction.RollbackAsync();
            return BadRequest("Os itens selecionados pertencem a clientes diferentes.");
        }

        if (movimentos.Any(m => m.DataPagamento != null))
        {
            await transaction.RollbackAsync();
            return Conflict("Alguma das vendas selecionadas já foi paga. Atualize a lista e tente novamente.");
        }

        // O que entra na baixa e o valor INTEIRO das vendas envolvidas, nao so
        // dos itens marcados: a venda fecha por completo e a diferenca e
        // carregada como resto de conta.
        var valorTotalDasVendas = await _context.ItensPorMovimento
            .AsNoTracking()
            .Where(i => movimentosIds.Contains(i.MovimentosId!.Value))
            .SumAsync(i => (decimal?)i.PrecoTotalDiaVenda) ?? 0;
        var totalEmCentavos = Math.Round(valorTotalDasVendas, 2, MidpointRounding.AwayFromZero);

        if (valorPago > totalEmCentavos)
        {
            await transaction.RollbackAsync();
            return BadRequest("O valor pago não pode ser maior que o total das vendas envolvidas.");
        }

        var valorRestante = totalEmCentavos - valorPago;

        Funcionario? funcionario = null;
        if (valorRestante > 0)
        {
            if (dto.FuncionariosId is null)
            {
                await transaction.RollbackAsync();
                return BadRequest("Informe o funcionário responsável para lançar o resto de conta.");
            }

            funcionario = await _context.Funcionarios.AsNoTracking().FirstOrDefaultAsync(f => f.FuncionariosId == dto.FuncionariosId);
            if (funcionario is null)
            {
                await transaction.RollbackAsync();
                return BadRequest("Funcionário não encontrado.");
            }
        }

        // Fecha as vendas envolvidas. O WHERE data_pagamento == null garante que
        // so passa quem chegou primeiro.
        var vendasFechadas = await _context.Movimentos
            .Where(m => movimentosIds.Contains(m.MovimentosId) && m.DataPagamento == null)
            .ExecuteUpdateAsync(setters => setters
                .SetProperty(m => m.DataPagamento, agora)
                .SetProperty(m => m.ValorPago, m => m.ValorTotal)
                .SetProperty(m => m.DataUltimoRegistro, agora));

        if (vendasFechadas != movimentosIds.Count)
        {
            await transaction.RollbackAsync();
            return Conflict(
                "Alguma das vendas foi paga por outra pessoa agora mesmo. Atualize a lista e tente novamente.");
        }

        int? novoMovimentoId = null;

        if (valorRestante > 0)
        {
            var clienteId = clientesIds[0];
            var cliente = clienteId != null
                ? await _context.Clientes.AsNoTracking().FirstOrDefaultAsync(c => c.ClientesId == clienteId)
                : null;

            var novoMovimento = new Movimento
            {
                CodigoMovimento = CodigoMovimentoGerador.Gerar(),
                ClientesId = clienteId,
                ClientesNome = cliente?.Nome ?? movimentos[0].ClientesNome,
                FuncionariosId = funcionario!.FuncionariosId,
                FuncionariosNome = funcionario.Nome,
                ValorTotal = valorRestante,
                DescontoTotal = 0,
                ValorPago = 0,
                DataVenda = agora,
                DataPagamento = null,
                DataCadastro = agora,
                DataUltimoRegistro = agora,
                Deletado = false
            };
            _context.Movimentos.Add(novoMovimento);
            await _context.SaveChangesAsync();

            _context.ItensPorMovimento.Add(new ItemPorMovimento
            {
                MovimentosId = novoMovimento.MovimentosId,
                ProdutosId = ProdutoAvulsoId,
                ProdutosDescricao = "RESTO DE CONTA",
                ProdutosCodigoProduto = null,
                Quantidade = 1,
                PrecoUnitarioDiaVenda = valorRestante,
                PrecoTotalDiaVenda = valorRestante,
                PrecoUnitarioAtual = valorRestante,
                PrecoTotalAtual = valorRestante,
                DataCadastro = agora,
                Deletado = false
            });

            novoMovimentoId = novoMovimento.MovimentosId;
        }

        await _context.SaveChangesAsync();
        await transaction.CommitAsync();

        return Ok(new QuitarItensResultDto(
            vendasFechadas, valorTotalDasVendas, valorPago, Math.Max(valorRestante, 0), novoMovimentoId));
    }
}
