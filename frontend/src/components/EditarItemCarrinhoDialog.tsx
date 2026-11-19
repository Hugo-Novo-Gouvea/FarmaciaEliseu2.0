import { useEffect, useState } from 'react'
import {
  Button,
  Dialog,
  DialogActions,
  DialogContent,
  DialogTitle,
  InputAdornment,
  TextField,
  Typography,
} from '@mui/material'
import type { ItemCarrinho } from '../types/Venda'
import { calcularBrutoItem, calcularDescontoItem, calcularTotalItem, limitarPercentual } from '../utils/carrinho'
import { formatMoney } from '../utils/format'

interface EditarItemCarrinhoDialogProps {
  item: ItemCarrinho | null
  onClose: () => void
  onConfirmar: (chave: string, alteracoes: Partial<ItemCarrinho>) => void
}

export function EditarItemCarrinhoDialog({ item, onClose, onConfirmar }: EditarItemCarrinhoDialogProps) {
  const [quantidade, setQuantidade] = useState('1')
  const [precoUnitario, setPrecoUnitario] = useState('0')
  const [descontoPercentual, setDescontoPercentual] = useState('')

  useEffect(() => {
    if (item) {
      setQuantidade(String(item.quantidade))
      setPrecoUnitario(String(item.precoUnitario))
      setDescontoPercentual(item.descontoPercentual > 0 ? String(item.descontoPercentual) : '')
    }
  }, [item])

  if (!item) return null

  const preview: ItemCarrinho = {
    ...item,
    quantidade: Math.max(1, Number(quantidade) || 1),
    precoUnitario: Math.max(0, Number(precoUnitario) || 0),
    descontoPercentual: limitarPercentual(Number(descontoPercentual) || 0),
  }

  const handleConfirmar = () => {
    onConfirmar(item.chave, {
      quantidade: preview.quantidade,
      precoUnitario: preview.precoUnitario,
      descontoPercentual: preview.descontoPercentual,
    })
  }

  return (
    <Dialog open={item !== null} onClose={onClose} fullWidth maxWidth="xs">
      <DialogTitle>Editar item</DialogTitle>
      <DialogContent sx={{ display: 'flex', flexDirection: 'column', gap: 2, mt: 1 }}>
        <Typography variant="body2" color="text.secondary">
          {item.descricao}
        </Typography>

        <TextField
          label="Quantidade"
          type="number"
          value={quantidade}
          onChange={(e) => setQuantidade(e.target.value)}
          fullWidth
        />
        <TextField
          label="Preço unitário (R$)"
          type="number"
          value={precoUnitario}
          onChange={(e) => setPrecoUnitario(e.target.value)}
          fullWidth
        />
        <TextField
          label="Desconto"
          type="number"
          value={descontoPercentual}
          onChange={(e) => setDescontoPercentual(e.target.value)}
          placeholder="0"
          slotProps={{
            input: { endAdornment: <InputAdornment position="end">%</InputAdornment> },
            htmlInput: { min: 0, max: 100 },
          }}
          fullWidth
        />

        <Typography variant="body2" color="text.secondary">
          Bruto: {formatMoney(calcularBrutoItem(preview))}
          {calcularDescontoItem(preview) > 0 && <> · Desconto: -{formatMoney(calcularDescontoItem(preview))}</>}
        </Typography>
        <Typography variant="subtitle1" sx={{ fontWeight: 'bold' }}>
          Total: {formatMoney(calcularTotalItem(preview))}
        </Typography>
      </DialogContent>
      <DialogActions>
        <Button onClick={onClose}>Cancelar</Button>
        <Button variant="contained" onClick={handleConfirmar}>
          Salvar
        </Button>
      </DialogActions>
    </Dialog>
  )
}
