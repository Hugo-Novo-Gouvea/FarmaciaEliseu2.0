using System.Globalization;
using System.Text;
using FarmaciaEliseu.Api.DTOs;

namespace FarmaciaEliseu.Api.Services;

// Gera o cupom/recibo em ESC/POS (bytes crus, Base64) para impressoras
// térmicas de 40 colunas. Layout portado do sistema antigo (CupomService de
// FarmaciaEliseu.Web) para os DTOs deste backend.
//
// Quem decide se o dinheiro sai impresso é só o "Informar valor" da tela de
// venda (informarValor). Ser fiado nao esconde mais valor nenhum: isso so
// muda a linha PAGAMENTO.
public class CupomService
{
    // Largura típica de bobina 40 colunas
    private const int Cols = 40;

    // informarValor = false imprime o cupom sem nenhum valor: só quantidade e
    // descrição dos itens, sem a coluna de total e sem o bloco de totais.
    public string GerarBase64Venda(MovimentoDetalheDto venda, int? codigoFichario = null, bool informarValor = true)
    {
        var bytes = BuildReceipt(venda, codigoFichario, informarValor);
        return Convert.ToBase64String(bytes);
    }

    private byte[] BuildReceipt(MovimentoDetalheDto venda, int? codigoFichario, bool informarValor)
    {
        // Define se é venda FIADO (Marcar)
        // Se não tem data de pagamento, é Fiado.
        bool isFiado = venda.DataPagamento == null;

        // Comandos ESC/POS
        byte[] boldOn = new byte[] { 0x1B, 0x45, 0x01 };
        byte[] boldOff = new byte[] { 0x1B, 0x45, 0x00 };
        byte[] cutPaper = new byte[] { 0x1D, 0x56, 0x42, 0x00 }; // Guilhotina

        // --- Helpers Locais ---
        string Line(string s)
        {
            if (s.Length > Cols) s = s[..Cols];
            return s + "\r\n";
        }

        string Center(string s)
        {
            s ??= "";
            if (s.Length >= Cols) return s[..Cols];
            int left = (Cols - s.Length) / 2;
            return new string(' ', left) + s;
        }

        string Money(decimal v) => v.ToString("N2", new CultureInfo("pt-BR"));

        string FitLeft(string s, int width)
        {
            s ??= "";
            if (s.Length > width) return s[..width];
            return s.PadRight(width);
        }

        string FitRight(string s, int width)
        {
            s ??= "";
            if (s.Length > width) return s[^width..];
            return s.PadLeft(width);
        }

        string RightLine(string s)
        {
            s ??= "";
            if (s.Length > Cols) s = s[^Cols..];
            return new string(' ', Math.Max(0, Cols - s.Length)) + s;
        }
        // ----------------------

        var parts = new List<byte[]>();

        // 1. CABEÇALHO
        parts.Add(Encoding.ASCII.GetBytes(Line("")));

        parts.Add(boldOn);
        parts.Add(Encoding.ASCII.GetBytes(Line(Center(ToAscii("FARMACIA ELISEU")))));
        parts.Add(boldOff);

        parts.Add(Encoding.ASCII.GetBytes(Line(Center(ToAscii("Amaro Franco de Oliveira,560,Jardim Sol")))));
        parts.Add(Encoding.ASCII.GetBytes(Line(Center(ToAscii("(19) 98121-6227")))));
        parts.Add(Encoding.ASCII.GetBytes(Line(Center($"Data: {(venda.DataVenda ?? DateTime.Now):dd/MM/yy HH:mm:ss}"))));
        parts.Add(Encoding.ASCII.GetBytes(Line(new string('-', Cols))));

        // 2. DADOS DA VENDA

        // --- CLIENTE EM NEGRITO ---
        string nomeCliente = ToAscii(venda.ClientesNome ?? "CONSUMIDOR");
        parts.Add(boldOn);
        parts.Add(Encoding.ASCII.GetBytes(Line("")));
        parts.Add(Encoding.ASCII.GetBytes(Line("CLIENTE: ")));
        parts.Add(Encoding.ASCII.GetBytes(Line(nomeCliente)));
        parts.Add(Encoding.ASCII.GetBytes(Line("")));
        parts.Add(boldOff);

        // --- VENDEDOR ---
        parts.Add(Encoding.ASCII.GetBytes(Line("VENDEDOR: " + ToAscii(venda.FuncionariosNome ?? ""))));

        // --- FICHARIO (SE HOUVER) ---
        if (codigoFichario is > 0)
        {
            parts.Add(Encoding.ASCII.GetBytes(Line("FICHARIO: " + codigoFichario)));
        }

        parts.Add(Encoding.ASCII.GetBytes(Line(new string('-', Cols))));

        // 3. ITENS
        // Cabeçalho: QTD  DESCRICAO (Resumida) VALOR
        string header = informarValor
            ? string.Concat(FitLeft("QTD", 4), " ", FitLeft("ITEM", 26), " ", FitLeft("TOTAL", 8))
            : string.Concat(FitLeft("QTD", 4), " ", FitLeft("ITEM", 26));
        parts.Add(Encoding.ASCII.GetBytes(Line(header)));

        if (venda.Itens != null && venda.Itens.Any())
        {
            foreach (var item in venda.Itens)
            {
                string desc = ToAscii(item.ProdutosDescricao ?? "");
                if (desc.Length > 26) desc = desc[..26];

                string inicioLinha = string.Concat(
                    FitRight((item.Quantidade ?? 0).ToString(), 3), "  ",
                    FitLeft(desc, 26)
                );

                string linha;
                if (!informarValor)
                {
                    linha = inicioLinha;
                }
                else
                {
                    // Quem manda no dinheiro impresso é só o "Informar valor"
                    // da tela de venda. Antes o fiado trocava todo valor por
                    // APRAZO mesmo com "Sim" marcado, e aí o operador pedia o
                    // valor e a notinha saía sem ele.
                    linha = string.Concat(inicioLinha, " ", FitRight(Money(item.PrecoTotalDiaVenda ?? 0), 8));
                }
                parts.Add(Encoding.ASCII.GetBytes(Line(linha)));
            }
        }
        else
        {
            parts.Add(Encoding.ASCII.GetBytes(Line("SEM ITENS REGISTRADOS")));
        }

        parts.Add(Encoding.ASCII.GetBytes(Line(new string('-', Cols))));

        // 4. TOTAIS — o bloco inteiro some quando é para não informar valor.
        if (informarValor)
        {
            var valorTotal = venda.ValorTotal ?? 0;
            var descontoTotal = venda.DescontoTotal ?? 0;

            // O desconto sempre aparece quando existe, inclusive no fiado: o
            // cliente precisa ver o abatimento que foi dado.
            if (descontoTotal > 0)
            {
                parts.Add(Encoding.ASCII.GetBytes(Line(RightLine("SUBTOTAL: " + Money(valorTotal + descontoTotal)))));
                parts.Add(Encoding.ASCII.GetBytes(Line(RightLine("DESCONTO: -" + Money(descontoTotal)))));
            }

            parts.Add(boldOn);
            parts.Add(Encoding.ASCII.GetBytes(Line(RightLine("TOTAL A PAGAR: " + Money(valorTotal)))));
            parts.Add(boldOff);
        }

        // FORMA DE PAGAMENTO
        string formaPag = isFiado ? "MARCAR / FIADO" : "DINHEIRO / PAGO";
        parts.Add(Encoding.ASCII.GetBytes(Line("PAGAMENTO: " + ToAscii(formaPag))));

        // 5. RODAPÉ
        parts.Add(Encoding.ASCII.GetBytes(Line("")));
        parts.Add(Encoding.ASCII.GetBytes(Line("")));
        parts.Add(Encoding.ASCII.GetBytes(Line(Center("________________________________"))));
        parts.Add(Encoding.ASCII.GetBytes(Line(Center("ASSINATURA CLIENTE"))));
        parts.Add(Encoding.ASCII.GetBytes(Line("")));

        // --- DOC ---
        if (venda.CodigoMovimento is > 0)
            parts.Add(Encoding.ASCII.GetBytes(Line(Center($"DOC: {venda.CodigoMovimento}"))));
        // -----------

        parts.Add(Encoding.ASCII.GetBytes(Line(Center("OBRIGADO PELA PREFERENCIA!"))));

        // Espaço final e corte
        parts.Add(Encoding.ASCII.GetBytes("\r\n\r\n\r\n\r\n\r\n\r\n\r\n\r\n"));
        parts.Add(cutPaper);

        // Junta tudo num único buffer
        int totalBytes = parts.Sum(p => p.Length);
        var buf = new byte[totalBytes];
        int pos = 0;
        foreach (var p in parts)
        {
            Buffer.BlockCopy(p, 0, buf, pos, p.Length);
            pos += p.Length;
        }

        return buf;
    }

    private static string ToAscii(string s)
    {
        s ??= "";
        string n = s.Normalize(NormalizationForm.FormD);
        var semAcento = new string(
            n.Where(c => CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark).ToArray());

        // Caractere de controle vira espaço e as pontas caem fora. 787 produtos
        // do cadastro real terminam em CR+LF na descrição: se esses bytes
        // chegassem na impressora, ela quebrava a linha no meio do item e a
        // quantidade ficava sozinha na linha de cima, sem o produto do lado.
        // O cadastro é do cliente e não se mexe nele — a limpeza é aqui.
        var limpo = semAcento.Select(c => c < 0x20 || c == 0x7F ? ' ' : c > 0x7F ? '?' : c).ToArray();
        return new string(limpo).Trim();
    }
}
