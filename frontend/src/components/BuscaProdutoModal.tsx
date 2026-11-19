import {
  Box,
  CircularProgress,
  Dialog,
  DialogContent,
  DialogTitle,
  ListItemText,
  MenuItem,
  MenuList,
  Typography,
} from '@mui/material'
import { LIMITE_BUSCA_POR_NOME } from '../api/produtos'
import type { Produto } from '../types/Produto'
import { formatMoney } from '../utils/format'

interface BuscaProdutoModalProps {
  open: boolean
  termo: string
  resultados: Produto[]
  loading: boolean
  onClose: () => void
  onSelect: (produto: Produto) => void
}

// Lista de produtos encontrados pelo nome digitado no PDV. Um mesmo remédio
// costuma ter dezenas de apresentações, então a escolha é feita pelo
// teclado — o foco já cai no primeiro item, as setas andam e o Enter
// escolhe — sem o operador precisar largar o teclado para usar o mouse.
export function BuscaProdutoModal({ open, termo, resultados, loading, onClose, onSelect }: BuscaProdutoModalProps) {
  const atingiuLimite = resultados.length >= LIMITE_BUSCA_POR_NOME

  return (
    // disableRestoreFocus: ao escolher, quem decide o foco é a tela de venda
    // (vai para a quantidade). Sem isso o Dialog devolveria o foco ao campo
    // de código de barras logo depois.
    <Dialog open={open} onClose={onClose} fullWidth maxWidth="sm" disableRestoreFocus>
      <DialogTitle sx={{ pb: 1 }}>
        Resultados para "{termo}"
        {!loading && resultados.length > 0 && (
          <Typography variant="body2" color="text.secondary">
            {atingiuLimite
              ? `Mostrando os ${LIMITE_BUSCA_POR_NOME} primeiros — digite mais do nome para encontrar mais rápido.`
              : `${resultados.length} produto(s) encontrado(s). Use as setas e aperte Enter para escolher.`}
          </Typography>
        )}
      </DialogTitle>
      <DialogContent dividers sx={{ p: 0 }}>
        {loading && <CircularProgress size={24} sx={{ display: 'block', mx: 'auto', my: 4 }} />}

        {!loading && resultados.length === 0 && (
          <Typography color="text.secondary" sx={{ p: 3, textAlign: 'center' }}>
            Nenhum produto encontrado.
          </Typography>
        )}

        {!loading && resultados.length > 0 && (
          <MenuList autoFocusItem disablePadding>
            {resultados.map((produto) => (
              <MenuItem key={produto.produtosId} onClick={() => onSelect(produto)} divider>
                <ListItemText
                  primary={produto.descricao}
                  secondary={[
                    produto.codigoBarras ? `Cód. barras: ${produto.codigoBarras}` : null,
                    produto.laboratorio || null,
                  ]
                    .filter(Boolean)
                    .join(' · ')}
                  slotProps={{ primary: { sx: { whiteSpace: 'normal' } } }}
                />
                <Box sx={{ pl: 2, fontWeight: 600, whiteSpace: 'nowrap' }}>{formatMoney(produto.precoVenda)}</Box>
              </MenuItem>
            ))}
          </MenuList>
        )}
      </DialogContent>
    </Dialog>
  )
}
