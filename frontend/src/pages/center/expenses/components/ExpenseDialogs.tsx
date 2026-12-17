/* Диалоги расходов: новый расход, новый регулярный расход, сторно с причиной (запись не удаляется, BR-010). */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { formatMoney, todayUtc } from '@/lib/format'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useAddExpenseMutation, useCreateRecurringMutation, useReverseExpenseMutation } from '../api/expensesApi'
import type { Expense } from '../api/types'
import { FormSelect } from '@/global/components/Select'

export type ExpenseDialog = { kind: 'add' } | { kind: 'recurring' } | { kind: 'reverse'; expense: Expense }

export function ExpenseDialogs({ dialog, centerId, categories, onClose }: { dialog: ExpenseDialog | null; centerId: number; categories: string[]; onClose: () => void }) {
  const { t } = useTranslation()
  const title = dialog ? t(`expenses.dialogs.${dialog.kind}`) : ''
  const text = dialog?.kind === 'reverse' ? `${t(`expenses.categories.${dialog.expense.category}`, { defaultValue: dialog.expense.category })} · ${formatMoney(dialog.expense.amount)}` : undefined
  return (
    <FormDialog open={!!dialog} busy={false} onClose={onClose} title={title} text={text}>
      {dialog?.kind === 'add' && <ExpenseForm centerId={centerId} categories={categories} recurring={false} onClose={onClose} />}
      {dialog?.kind === 'recurring' && <ExpenseForm centerId={centerId} categories={categories} recurring onClose={onClose} />}
      {dialog?.kind === 'reverse' && <ReverseForm key={dialog.expense.id} centerId={centerId} expense={dialog.expense} onClose={onClose} />}
    </FormDialog>
  )
}

function ExpenseForm({ centerId, categories, recurring, onClose }: { centerId: number; categories: string[]; recurring: boolean; onClose: () => void }) {
  const { t } = useTranslation()
  const [add, a] = useAddExpenseMutation()
  const [create, c] = useCreateRecurringMutation()
  const { control, register, handleSubmit, setError, clearErrors, formState } = useForm({
    defaultValues: { category: categories[0] ?? '', amount: '', note: '', spentOn: todayUtc() },
  })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const base = { centerId, category: v.category, amount: v.amount === '' ? 0 : Number(v.amount), note: v.note.trim() }
    const res = await submitForm(
      (): Promise<unknown> => (recurring ? create(base).unwrap() : add({ ...base, spentOn: v.spentOn }).unwrap()),
      err => applyServerErrors(err, setError, ['category', 'amount', 'note', 'spentOn']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(recurring ? t('expenses.recurringCreated') : t('expenses.added', { amount: formatMoney(base.amount) }))
    onClose()
  })
  const reg = (k: 'category' | 'amount' | 'note' | 'spentOn') => ({ className: inputClass(e[k]), ...fieldAria(`ex-${k}`, e[k]?.message), ...register(k, { onChange: () => clearErrors(k) }) })
  const sel = (k: Parameters<typeof reg>[0]) => ({ control, name: k, onValueChange: () => clearErrors(k), ...fieldAria(`ex-${k}`, e[k]?.message) })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <div className="grid grid-cols-2 gap-4">
        <Field label={t('expenses.fields.category')} htmlFor="ex-category" required error={e.category?.message}>
          <FormSelect {...sel('category')}>
            {categories.map(k => (
              <option key={k} value={k}>
                {t(`expenses.categories.${k}`, { defaultValue: k })}
              </option>
            ))}
          </FormSelect>
        </Field>
        <Field label={t('expenses.fields.amount')} htmlFor="ex-amount" required error={e.amount?.message}>
          <input type="number" inputMode="numeric" {...reg('amount')} />
        </Field>
      </div>
      {!recurring && (
        <Field label={t('expenses.fields.spentOn')} htmlFor="ex-spentOn" required error={e.spentOn?.message}>
          <input type="date" {...reg('spentOn')} />
        </Field>
      )}
      <Field label={t('expenses.fields.note')} htmlFor="ex-note" optional error={e.note?.message}>
        <input {...reg('note')} />
      </Field>
      <FormFooter busy={a.isLoading || c.isLoading} onCancel={onClose} submit={recurring ? t('expenses.dialogs.recurringSubmit') : t('expenses.dialogs.addSubmit')} />
    </form>
  )
}

function ReverseForm({ centerId, expense, onClose }: { centerId: number; expense: Expense; onClose: () => void }) {
  const { t } = useTranslation()
  const [reverse, { isLoading }] = useReverseExpenseMutation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { reason: '' } })
  const error = formState.errors.reason?.message
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(() => reverse({ centerId, id: expense.id, reason: v.reason.trim() }).unwrap(), err => applyServerErrors(err, setError, ['reason']), t('common.saveError'))
    if (!res) return
    toast.success(t('expenses.reversed'))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-amber-200 bg-amber-50 p-3 text-[11px] leading-relaxed text-amber-900">{t('expenses.dialogs.reverseNote')}</p>
      <Field label={t('users.reason')} htmlFor="rev-reason" required error={error}>
        <textarea rows={2} autoFocus className={inputClass(error)} {...fieldAria('rev-reason', error)} {...register('reason', { onChange: () => clearErrors('reason') })} />
      </Field>
      <FormFooter busy={isLoading} onCancel={onClose} danger submit={t('expenses.dialogs.reverseSubmit')} />
    </form>
  )
}
