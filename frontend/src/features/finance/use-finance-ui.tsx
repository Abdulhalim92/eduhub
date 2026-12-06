/* Панель и диалоги финансов центра для экрана: openFinance(id) — панель «Финансы центра», openTopUp(center) — пополнение.
   Пополнение открывается и из меню строки, и поверх панели; после сохранения панель и реестр перечитываются (теги centerMoneyTags). */
import { useState } from 'react'
import type { CenterDto } from '@/features/centers/api/types'
import { FinanceSheet } from './FinanceSheet'
import { TopUpDialog } from './TopUpDialog'

export function useFinanceUi() {
  const [financeId, setFinanceId] = useState<number | null>(null)
  const [topUp, setTopUp] = useState<CenterDto | null>(null)

  const ui = (
    <>
      <FinanceSheet centerId={financeId} onClose={() => setFinanceId(null)} onTopUp={setTopUp} />
      <TopUpDialog center={topUp} onClose={() => setTopUp(null)} />
    </>
  )
  return { openFinance: setFinanceId, openTopUp: setTopUp, ui }
}
