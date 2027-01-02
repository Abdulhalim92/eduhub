/* Начисления и ручные записи за несколько месяцев: у сервера выписка начислений только помесячная
   (GET /me/teacher/salary/accruals?period=), поэтому запросы идут параллельно, по одному на месяц (не больше 12), через
   кеш RTK Query. Смена периода отменяет прежний набор: устаревший ответ не перезапишет новый. */
import { useEffect, useState } from 'react'
import { useDispatch } from 'react-redux'
import type { AppDispatch } from '@/app/store'
import { teacherApi } from '../../api/teacherApi'
import type { SalaryAccrual, SalaryEntry } from '../../api/types'

type State = { key: string; accruals?: SalaryAccrual[]; entries?: SalaryEntry[]; error?: unknown }

export function usePeriodAccruals(months: string[]) {
  const dispatch = useDispatch<AppDispatch>()
  const key = months.join(',')
  const [nonce, setNonce] = useState(0)
  const [state, setState] = useState<State>({ key: '' })

  useEffect(() => {
    if (!key) return
    let alive = true
    const subs = key.split(',').map(p => dispatch(teacherApi.endpoints.salaryAccruals.initiate(p)))
    Promise.all(subs.map(s => s.unwrap()))
      .then(rs => {
        if (alive) setState({ key, accruals: rs.flatMap(r => r.accruals ?? []), entries: rs.flatMap(r => r.entries ?? []) })
      })
      .catch(error => {
        if (alive) setState({ key, error })
      })
    return () => {
      alive = false
      subs.forEach(s => s.unsubscribe())
    }
  }, [dispatch, key, nonce])

  const cur = state.key === key ? state : { key }
  return { ...cur, loading: !cur.accruals && !cur.error, retry: () => setNonce(n => n + 1) }
}
