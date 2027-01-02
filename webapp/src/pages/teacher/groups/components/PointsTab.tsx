/* Баллы группы (LRN-TCH-040): бюджет на период и начисление выбранным ученикам одинакового количества с причиной.
   Запросы идут по одному ученику (lib/points.runBatch); у каждого ученика свой Idempotency-Key, который живёт до успеха:
   повтор после сбоя не начислит дважды. Начисленные ученики снимаются с выбора, итог — «начислено N из M».
   Ниже — история бюджета группы (LRN-TCH-070). */
import { useRef, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { Panel } from '@/global/components/Panel'
import { ProgressBar } from '@/global/components/ProgressBar'
import { QueryError } from '@/global/components/QueryError'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { useGrantPointsMutation, usePointBudgetQuery } from '../../api/teacherApi'
import type { RosterStudent } from '../../api/types'
import { batchProblem, POINTS_MAX, runBatch } from '../../lib/points'
import { PointsHistory } from './PointsHistory'

/** initialStudent — выбран только этот ученик (переход из состава или журнала оценок). */
export function PointsTab({ groupId, students, initialStudent = null }: { groupId: number; students: RosterStudent[]; initialStudent?: number | null }) {
  const { t } = useTranslation()
  const budget = usePointBudgetQuery(groupId)
  const [grant] = useGrantPointsMutation()
  const active = students.filter(s => s.status === 'active')
  const [selected, setSelected] = useState<Set<number>>(() =>
    initialStudent !== null && active.some(s => s.id === initialStudent) ? new Set([initialStudent]) : new Set(active.map(s => s.id)),
  )
  const [amount, setAmount] = useState('10')
  const [reason, setReason] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const keys = useRef(new Map<number, string>())

  if (budget.error && !budget.data) return <Panel><QueryError error={budget.error} onRetry={() => budget.refetch()} /></Panel>
  if (!budget.data) return <div className="h-64 animate-pulse rounded-2xl bg-white/70" aria-busy />

  const b = budget.data
  if (!b.period)
    return (
      <div className="flex flex-col gap-4">
        <Panel className="p-5">
          <p className="text-sm text-slate-600">{t('teacher.points.noBudget')}</p>
        </Panel>
        <PointsHistory groupId={groupId} />
      </div>
    )

  const n = Number(amount)
  const problem = batchProblem(selected.size, n, b.remaining, reason)
  const keyFor = (id: number) => {
    let k = keys.current.get(id)
    if (!k) {
      k = crypto.randomUUID()
      keys.current.set(id, k)
    }
    return k
  }

  const toggle = (id: number) =>
    setSelected(prev => {
      const next = new Set(prev)
      if (next.has(id)) next.delete(id)
      else next.add(id)
      return next
    })

  const submit = async () => {
    if (problem || busy) return
    setBusy(true)
    setError(null)
    const ids = active.filter(s => selected.has(s.id)).map(s => s.id)
    const res = await runBatch(
      ids,
      id => grant({ groupId, idempotencyKey: keyFor(id), studentId: id, amount: n, reason: reason.trim() }).unwrap(),
      r => {
        keys.current.delete(r.studentId)
        setSelected(prev => {
          const next = new Set(prev)
          next.delete(r.studentId)
          return next
        })
      },
    )
    await budget.refetch()
    setBusy(false)
    if (res.error) {
      const msg = errorMessage(res.error, t('common.saveError'))
      setError(res.granted ? t('teacher.points.partial', { granted: res.granted, total: res.total, error: msg }) : msg)
      return
    }
    toast.success(t('teacher.points.done', { granted: res.granted, total: res.total, sum: res.granted * n, remaining: res.remaining ?? 0 }))
    setReason('')
    setSelected(new Set(active.map(s => s.id)))
  }

  const problemText =
    problem === 'overLimit'
      ? t('teacher.points.problem.overLimit', { sum: selected.size * n, remaining: b.remaining })
      : problem && problem !== 'badReason'
        ? t(`teacher.points.problem.${problem}`, { max: POINTS_MAX })
        : null

  return (
    <div className="flex flex-col gap-4">
      <Panel className="p-4 sm:p-5">
        <div className="flex items-baseline justify-between gap-3">
          <h2 className="text-sm font-bold text-heading">{t(`teacher.points.budget.${b.period}`)}</h2>
          <span className="text-xs text-slate-500">{t('teacher.points.spent', { spent: b.spent, amount: b.amount })}</span>
        </div>
        <ProgressBar pct={b.amount ? (b.spent / b.amount) * 100 : 0} className="mt-2" barClassName="bg-brand" />
        <p className="mt-2 text-xs font-semibold text-heading">{t('teacher.points.remaining', { count: b.remaining })}</p>
      </Panel>

      <Panel className="overflow-hidden">
        <div className="flex items-center justify-between gap-2 border-b border-slate-100 px-4 py-3 sm:px-5">
          <h2 className="text-sm font-bold text-heading">{t('teacher.points.whom', { count: selected.size })}</h2>
          <div className="flex gap-3 text-xs font-semibold text-brand">
            <button type="button" onClick={() => setSelected(new Set(active.map(s => s.id)))}>{t('teacher.points.all')}</button>
            <button type="button" onClick={() => setSelected(new Set())}>{t('teacher.points.none')}</button>
          </div>
        </div>
        {active.length === 0 ? (
          <p className="px-5 py-8 text-center text-xs text-slate-400">{t('teacher.lesson.rosterEmpty')}</p>
        ) : (
          <ul className="max-h-80 divide-y divide-slate-100 overflow-y-auto">
            {active.map(s => (
              <li key={s.id}>
                <label className="flex cursor-pointer items-center gap-3 px-4 py-2.5 text-xs sm:px-5">
                  <input type="checkbox" checked={selected.has(s.id)} onChange={() => toggle(s.id)} disabled={busy} className="size-4 accent-brand" />
                  <span className="font-medium text-heading">{s.name}</span>
                </label>
              </li>
            ))}
          </ul>
        )}
      </Panel>

      <Panel className="flex flex-col gap-3 p-4 sm:p-5">
        <Field label={t('teacher.points.amount')} htmlFor="points-amount" required>
          <input
            {...fieldAria('points-amount')}
            type="number"
            inputMode="numeric"
            min={1}
            max={POINTS_MAX}
            value={amount}
            disabled={busy}
            onChange={e => setAmount(e.target.value)}
            className={inputClass(problem === 'badAmount')}
          />
        </Field>
        <Field label={t('teacher.points.reason')} htmlFor="points-reason" required hint={t('teacher.points.reasonHint')}>
          <input
            {...fieldAria('points-reason', undefined, true)}
            value={reason}
            maxLength={200}
            disabled={busy}
            placeholder={t('teacher.points.reasonPlaceholder')}
            onChange={e => setReason(e.target.value)}
            className={inputClass()}
          />
        </Field>
        {problemText && <p className="text-xs text-amber-700">{problemText}</p>}
        {error && (
          <p role="alert" className="text-xs text-rose-600">
            {error}
          </p>
        )}
        <Button size="lg" onClick={submit} disabled={Boolean(problem) || busy}>
          {busy ? t('teacher.points.granting') : t('teacher.points.grant', { sum: Number.isFinite(n) ? selected.size * n : 0 })}
        </Button>
      </Panel>
      <PointsHistory groupId={groupId} />
    </div>
  )
}
