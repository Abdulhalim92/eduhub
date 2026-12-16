/* Создание и изменение тарифа (PLT-TRF-010). Название у существующего тарифа не меняется (закреплено за центрами),
   цена бесплатного тарифа — всегда 0. Ошибки сервера — под полями: лимит ниже использования называет центр (критерий 1). */
import { useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Field } from '@/global/components/Field'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { Button } from '@/components/ui/button'
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog'
import { applyServerErrors } from '@/lib/server-errors'
import { cn } from '@/lib/utils'
import { useCreatePlanMutation, useUpdatePlanMutation } from '@/pages/platform/plans/api/plansApi'
import type { Plan, PlanModules } from '@/pages/platform/plans/api/types'
import { PLAN_MODULES } from '@/pages/platform/plans/plan-modules'

type Form = { name: string; price: string; staff: string; storageGb: string; branches: string; modules: PlanModules }
const ERROR_ORDER = ['name', 'price', 'staff', 'storageGb', 'branches'] as const

/** Число из поля формы: пустое — null (сервер ответит «Целое число от 1» под полем). */
const num = (s: string) => (s.trim() === '' ? null : Number(s))

const formOf = (p: Plan | null): Form =>
  p
    ? {
        name: p.name,
        price: String(p.price),
        staff: String(p.limits.staff),
        storageGb: String(p.limits.storageGb),
        branches: String(p.limits.branches),
        modules: { ...p.modules },
      }
    : { name: '', price: '', staff: '', storageGb: '', branches: '', modules: { payroll: false, inventory: false, crm: false, geo: true } }

export function PlanEditorDialog({ editing, onClose }: { editing: Plan | 'new' | null; onClose: () => void }) {
  const { t } = useTranslation()
  const [createPlan, { isLoading: creating }] = useCreatePlanMutation()
  const [updatePlan, { isLoading: updating }] = useUpdatePlanMutation()
  const saving = creating || updating
  const plan = editing === 'new' ? null : editing

  return (
    <Dialog open={editing !== null} onOpenChange={open => !open && !saving && onClose()}>
      <DialogContent className="max-h-[92dvh] overflow-y-auto [--dialog-p:--spacing(6)] sm:max-w-2xl">
        {editing !== null && (
          <>
            <DialogHeader>
              <DialogTitle className="text-base font-extrabold text-heading">
                {plan ? t('plans.editor.editTitle', { name: plan.name }) : t('plans.editor.newTitle')}
              </DialogTitle>
              <DialogDescription className="sr-only">{t('plans.subtitle')}</DialogDescription>
            </DialogHeader>
            {/* key: другой тариф — форма начинается заново */}
            <PlanForm
              key={plan?.id ?? 'new'}
              plan={plan}
              saving={saving}
              onCancel={onClose}
              onSave={async v => {
                const body = {
                  price: plan?.isFree ? 0 : num(v.price),
                  limits: { staff: num(v.staff), storageGb: num(v.storageGb), branches: num(v.branches) },
                  modules: v.modules,
                }
                const saved = plan ? await updatePlan({ id: plan.id, ...body }).unwrap() : await createPlan({ name: v.name.trim(), ...body }).unwrap()
                toast.success(plan ? t('plans.editor.saved', { name: saved.name }) : t('plans.editor.created', { name: saved.name }))
                onClose()
              }}
            />
          </>
        )}
      </DialogContent>
    </Dialog>
  )
}

type FormProps = { plan: Plan | null; saving: boolean; onCancel: () => void; onSave: (v: Form) => Promise<void> }

function PlanForm({ plan, saving, onCancel, onSave }: FormProps) {
  const { t } = useTranslation()
  const { register, handleSubmit, setValue, control, setError, clearErrors, formState } = useForm<Form>({ defaultValues: formOf(plan) })
  const errors = formState.errors
  const modules = useWatch({ control, name: 'modules' })

  const onSubmit = handleSubmit(async v => {
    try {
      await onSave(v)
    } catch (e) {
      if (!applyServerErrors(e, setError, [...ERROR_ORDER])) toast.error(errorMessage(e, t('common.saveError')))
    }
  })

  const numberField = (key: 'price' | 'staff' | 'storageGb' | 'branches', label: string, opts: { disabled?: boolean; hint?: string } = {}) => (
    <Field label={label} htmlFor={`plan-${key}`} required={!opts.disabled} hint={opts.hint} error={errors[key]?.message}>
      <input
        type="number"
        min={key === 'price' ? 0 : 1}
        step={1}
        inputMode="numeric"
        disabled={opts.disabled}
        className={cn(inputClass(errors[key]), 'tabular-nums disabled:bg-slate-50 disabled:text-slate-400')}
        {...fieldAria(`plan-${key}`, errors[key]?.message, !!opts.hint)}
        {...register(key, { onChange: () => clearErrors(key) })}
      />
    </Field>
  )

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-5">
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        <Field
          label={t('plans.editor.name')}
          htmlFor="plan-name"
          required={!plan}
          hint={plan ? t('plans.editor.nameLocked') : undefined}
          error={errors.name?.message}
        >
          <input
            disabled={!!plan}
            placeholder={t('plans.editor.namePlaceholder')}
            className={cn(inputClass(errors.name), 'disabled:bg-slate-50 disabled:text-slate-400')}
            {...fieldAria('plan-name', errors.name?.message, !!plan)}
            {...register('name', { onChange: () => clearErrors('name') })}
          />
        </Field>
        {numberField('price', t('plans.editor.price'), plan?.isFree ? { disabled: true, hint: t('plans.editor.priceFree') } : {})}
      </div>

      <fieldset className="flex flex-col gap-2">
        <legend className="sr-only">{t('plans.editor.limitsHint')}</legend>
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-3">
          {numberField('staff', t('plans.editor.staff'))}
          {numberField('storageGb', t('plans.editor.storageGb'))}
          {numberField('branches', t('plans.editor.branches'))}
        </div>
        <p className="text-[11px] text-slate-400">{t('plans.editor.limitsHint')}</p>
      </fieldset>

      <div role="group" aria-label={t('plans.editor.modules')} className="flex flex-col gap-2">
        <span className="text-[11px] font-semibold text-slate-600">{t('plans.editor.modules')}</span>
        <div className="flex flex-wrap gap-2">
          {PLAN_MODULES.map(k => (
            <button
              key={k}
              type="button"
              aria-pressed={modules[k]}
              onClick={() => setValue('modules', { ...modules, [k]: !modules[k] })}
              className={cn(
                'rounded-xl border px-3 py-2 text-xs font-semibold transition',
                modules[k] ? 'border-brand bg-brand text-white' : 'border-slate-200 bg-white text-slate-500 hover:bg-slate-50',
              )}
            >
              {modules[k] ? '✓ ' : ''}
              {t(`plans.modules.${k}`)}
            </button>
          ))}
        </div>
      </div>

      <DialogFooter>
        <Button type="button" variant="outline" size="lg" onClick={onCancel} disabled={saving}>
          {t('common.cancel')}
        </Button>
        <Button type="submit" size="lg" disabled={saving}>
          {saving ? t('plans.editor.saving') : t('plans.editor.save')}
        </Button>
      </DialogFooter>
    </form>
  )
}
