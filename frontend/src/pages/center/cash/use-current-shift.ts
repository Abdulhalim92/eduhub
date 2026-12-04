/* Текущая смена кассы. Отдельного метода «текущая смена» у сервера нет: берём смену, открытую в этом браузере
   (запоминается при открытии), иначе смену последнего платежа — и проверяем у сервера, что она ещё открыта. */
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetPaymentsQuery, useGetShiftQuery } from './api/cashApi'

const key = (centerId: number) => `liniya.shift.${centerId}`

export function rememberShift(centerId: number, id: number | null) {
  try {
    if (id) localStorage.setItem(key(centerId), String(id))
    else localStorage.removeItem(key(centerId))
  } catch {
    /* без хранилища смена найдётся по последнему платежу */
  }
}

const remembered = (centerId: number) => {
  try {
    return Number(localStorage.getItem(key(centerId))) || 0
  } catch {
    return 0
  }
}

export function useCurrentShift() {
  const { center } = useCabinet()
  const centerId = center?.id ?? 0
  const payments = useGetPaymentsQuery({ centerId, status: '' }, { skip: !center }).data
  const fromPayments = payments?.find(p => p.shiftId)?.shiftId ?? 0
  const id = remembered(centerId) || fromPayments
  const shift = useGetShiftQuery({ centerId, id }, { skip: !center || !id }).data
  return shift?.status === 'open' ? shift : null
}
