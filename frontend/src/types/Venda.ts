export type FormaPagamento = 'dinheiro' | 'marcar'

export interface ItemCarrinho {
  chave: string
  produtosId: number
  descricao: string
  codigoProduto: string | null
  quantidade: number
  precoUnitario: number
  // A farmácia só trabalha com desconto em porcentagem (0 = sem desconto).
  descontoPercentual: number
}

export interface VendaItemInput {
  produtosId: number
  descricaoAvulso?: string | null
  quantidade: number
  precoUnitario: number
}

export interface VendaInput {
  clientesId: number
  funcionariosId: number
  formaPagamento: FormaPagamento
  itens: VendaItemInput[]
  descontoTotal?: number
}
