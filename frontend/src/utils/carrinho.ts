import type { ItemCarrinho } from '../types/Venda'

// Desconto em % aceito pela tela: nunca negativo nem acima de 100.
export function limitarPercentual(valor: number): number {
  if (!Number.isFinite(valor)) return 0
  return Math.min(100, Math.max(0, valor))
}

// Valor bruto da linha (sem desconto).
export function calcularBrutoItem(item: ItemCarrinho): number {
  return item.quantidade * item.precoUnitario
}

// Desconto em R$ que a porcentagem da linha representa.
export function calcularDescontoItem(item: ItemCarrinho): number {
  return calcularBrutoItem(item) * (limitarPercentual(item.descontoPercentual) / 100)
}

// Valor final da linha, já com o desconto aplicado.
export function calcularTotalItem(item: ItemCarrinho): number {
  return calcularBrutoItem(item) - calcularDescontoItem(item)
}
