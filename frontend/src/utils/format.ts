// Formato brasileiro completo: ponto no milhar e vírgula nos centavos
// (30000 -> "R$ 30.000,00"). É o mesmo formato que o cupom impresso já usa.
export const formatMoney = (value: number | string | null | undefined) =>
  value === null || value === undefined || value === ''
    ? ''
    : `R$ ${Number(value).toLocaleString('pt-BR', {
        minimumFractionDigits: 2,
        maximumFractionDigits: 2,
      })}`

export const formatDateTime = (value: string | null | undefined) =>
  value ? new Date(value).toLocaleString('pt-BR') : ''

export const diasEmAberto = (dataVenda: string | null | undefined) => {
  if (!dataVenda) return null
  const diffMs = Date.now() - new Date(dataVenda).getTime()
  return Math.max(0, Math.floor(diffMs / (1000 * 60 * 60 * 24)))
}

// Arredonda para centavos. Somar preços em ponto flutuante gera resíduo
// (22.99 + 36.44 + 8.99 === 68.41999999999999); todo valor em R$ que vai para
// a API ou é comparado passa por aqui.
export const emCentavos = (v: number) => Math.round(v * 100) / 100
