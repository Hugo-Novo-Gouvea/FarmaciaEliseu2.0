namespace FarmaciaEliseu.Api.Services;

// O "DOC" impresso no rodapé do cupom é a coluna codigo_movimento. O sistema
// antigo gravava ali um número de 6 dígitos sem ordem nenhuma — nas 48 mil
// vendas já existentes há 1.620 códigos repetidos, então nunca foi sequência
// nem chave única, é só uma referência para o cliente conferir a notinha.
//
// Este sistema gravava 0, e o cupom só imprime o DOC quando o código é maior
// que zero — por isso a linha sumiu das vendas novas.
public static class CodigoMovimentoGerador
{
    public static int Gerar() => Random.Shared.Next(100_000, 1_000_000);
}
