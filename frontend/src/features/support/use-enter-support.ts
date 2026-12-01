/* Вход SuperAdmin в кабинет центра (режим поддержки, PLT-CTR-050): сначала причина и запись в журнал аудита, потом переход.
   Без записи вход не выполняется (NFR-SEC-030). enter открывает окно причины; ui — это окно, его ставят в разметку экрана. */
import { createElement, useState } from 'react'
import { SupportEnterDialog } from './SupportEnterDialog'

export const supportUrl = (centerId: number) => `/center/profile?center=${centerId}&support=1`

export type SupportTarget = { id: number; name: string }

export function useEnterSupportNav() {
  const [target, setTarget] = useState<SupportTarget | null>(null)
  return {
    enter: (c: SupportTarget) => setTarget(c),
    ui: createElement(SupportEnterDialog, { center: target, onClose: () => setTarget(null) }),
  }
}
