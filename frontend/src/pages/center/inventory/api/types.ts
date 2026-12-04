/* «Инвентарь» (CTR-AST-010): учебники, ноутбуки, наборы — выдача ученику или сотруднику и возврат.
   Модуль включается тарифом: без него сервер отвечает FORBIDDEN. Ответы — backend/internal/modules/inventory/dto.go. */

export interface Asset {
  id: number
  name: string
  category: string
  /** available — на месте, issued — выдан. */
  status: 'available' | 'issued'
}

export type HolderKind = 'student' | 'staff'

export interface AssetIssue {
  id: number
  assetId: number
  holderKind: HolderKind
  holderId: number
  note: string
  status: 'issued' | 'returned'
  issuedAt: string
  returnedAt?: string
}
