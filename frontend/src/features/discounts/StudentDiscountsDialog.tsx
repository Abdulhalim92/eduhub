/* Скидки ученика: действующие и отменённые назначения, назначение по правилу с причиной (себе или всей семье — общий родитель),
   отмена назначения. Скидка применится к начислениям отдельной строкой (CTR-FIN-100). */
import { useState } from 'react'
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { StatusBadge } from '@/global/components/StatusBadge'
import { formatDay } from '@/lib/format'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useAssignDiscountMutation, useAssignFamilyDiscountMutation, useGetDiscountRulesQuery, useGetStudentDiscountsQuery, useRevokeDiscountMutation } from './api/discountsApi'
import { ruleUntil, ruleValue } from './rule-value'
import { FormSelect } from '@/global/components/Select'

export type DiscountTarget = { centerId: number; studentId: number; name: string }

export function StudentDiscountsDialog({ target, onClose }: { target: DiscountTarget | null; onClose: () => void }) {
  const { t } = useTranslation()
  return (
    <FormDialog open={!!target} busy={false} onClose={onClose} title={t('discounts.student.title')} text={target?.name}>
      {target && <Body key={target.studentId} target={target} onClose={onClose} />}
    </FormDialog>
  )
}

function Body({ target, onClose }: { target: DiscountTarget; onClose: () => void }) {
  const { t } = useTranslation()
  const { centerId, studentId } = target
  const assignments = useGetStudentDiscountsQuery({ centerId, studentId }).data
  const rules = (useGetDiscountRulesQuery(centerId).data ?? []).filter(r => r.status === 'active')
  const [assign, a] = useAssignDiscountMutation()
  const [assignFamily, af] = useAssignFamilyDiscountMutation()
  const [revoke] = useRevokeDiscountMutation()
  const [family, setFamily] = useState(false)
  const { control, register, handleSubmit, setError, clearErrors, formState, reset } = useForm({ defaultValues: { ruleId: '', reason: '' } })
  const e = formState.errors

  const onSubmit = handleSubmit(async v => {
    const body = { centerId, studentId, ruleId: Number(v.ruleId) || 0, reason: v.reason.trim() }
    const res = await submitForm((): Promise<unknown> => (family ? assignFamily(body).unwrap() : assign(body).unwrap()), err => applyServerErrors(err, setError, ['ruleId', 'reason']), t('common.saveError'))
    if (!res) return
    const fam = res as { assigned?: number[]; family?: number[] }
    toast.success(family ? t('discounts.student.familyDone', { assigned: fam.assigned?.length ?? 0, family: fam.family?.length ?? 0 }) : t('discounts.student.done'))
    reset()
  })
  const doRevoke = async (id: number) => {
    try {
      await revoke({ centerId, assignmentId: id }).unwrap()
      toast.success(t('discounts.student.revoked'))
    } catch (err) {
      toast.error(errorMessage(err, t('common.saveError')))
    }
  }

  return (
    <div className="flex flex-col gap-4">
      <ul className="flex flex-col gap-2" aria-label={t('discounts.student.list')}>
        {assignments?.length === 0 && <li className="text-xs text-slate-400">{t('discounts.student.none')}</li>}
        {assignments?.map(x => (
          <li key={x.id} className="flex items-start justify-between gap-3 rounded-xl border border-slate-200 px-3 py-2 text-xs">
            <div className="min-w-0">
              <div className="font-semibold text-heading">
                {x.rule.name} · {ruleValue(x.rule)}
              </div>
              <div className="text-[11px] text-slate-500">
                {ruleUntil(t, x.rule)} · {t('discounts.student.since', { date: formatDay(x.assigned) })} · {x.reason}
              </div>
            </div>
            {x.status === 'active' ? (
              <button type="button" onClick={() => doRevoke(x.id)} className="shrink-0 text-[11px] font-semibold text-rose-600 hover:underline">
                {t('discounts.student.revoke')}
              </button>
            ) : (
              <StatusBadge tone="slate">{t('discounts.student.revokedBadge')}</StatusBadge>
            )}
          </li>
        ))}
      </ul>
      <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4 border-t border-slate-100 pt-4">
        <Field label={t('discounts.student.rule')} htmlFor="sd-rule" required error={e.ruleId?.message}>
          <FormSelect control={control} name="ruleId" {...fieldAria('sd-rule', e.ruleId?.message)} onValueChange={() => clearErrors('ruleId')}>
            <option value="">{rules.length ? t('discounts.student.chooseRule') : t('discounts.student.noRules')}</option>
            {rules.map(r => (
              <option key={r.id} value={r.id}>
                {r.name} · {ruleValue(r)}
              </option>
            ))}
          </FormSelect>
        </Field>
        <Field label={t('users.reason')} htmlFor="sd-reason" required error={e.reason?.message}>
          <input placeholder={t('discounts.student.reasonPlaceholder')} className={inputClass(e.reason)} {...fieldAria('sd-reason', e.reason?.message)} {...register('reason', { onChange: () => clearErrors('reason') })} />
        </Field>
        <label className="flex items-center gap-2 text-xs text-slate-600">
          <input type="checkbox" checked={family} onChange={ev => setFamily(ev.target.checked)} className="size-4 accent-brand" />
          {t('discounts.student.family')}
        </label>
        <FormFooter busy={a.isLoading || af.isLoading} onCancel={onClose} submit={t('discounts.student.assign')} />
      </form>
    </div>
  )
}
