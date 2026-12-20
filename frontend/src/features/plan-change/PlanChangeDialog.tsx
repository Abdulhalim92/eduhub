/* «Смена тарифа центра» (PLT-TRF-020/030) — прототип: components/plan-change.js.
   Тариф не меняется напрямую (BR-001): выставляется счёт, тариф сменится после оплаты. Исключения: бесплатный тариф — сразу;
   «списать с баланса» — сразу с оплатой; «сменить сейчас, оплата позже» — решение SuperAdmin с подтверждением.
   Пока счёт открыт (BR-007), вместо выбора тарифа — действия с этим счётом. Тариф меньше использования центра выбрать можно:
   сверх лимита приостанавливается по BR-044, это нужно подтвердить (BR-008); правила проверяет сервер.
   Тарифы, лимиты на новом тарифе, баланс после списания, открытый счёт и история смен — GET /centers/{id}/plan-change;
   текущее использование лимитов, цена тарифа и баланс — из CenterDto экрана. */
import { useState } from 'react'
import { useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import type { InvoiceDto } from '@/features/billing/api/types'
import type { CenterDto } from '@/features/centers/api/types'
import type { PlanChangeInfo, PlanOption } from './api/types'
import { skipToken } from '@reduxjs/toolkit/query'
import { usePayOnlineMutation } from '@/features/billing/api/billingApi'
import { useGetPlanChangeQuery, useRequestPlanChangeMutation } from './api/planChangeApi'
import { ChoiceCard } from '@/global/components/ChoiceCard'
import { Field } from '@/global/components/Field'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { Button } from '@/components/ui/button'
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog'
import { CancelInvoiceDialog } from '@/features/billing/CancelInvoiceDialog'
import { paidMessage } from '@/features/billing/paid-message'
import { PaymentConfirmDialog } from '@/features/billing/PaymentConfirmDialog'
import { PayFromBalanceConfirm } from '@/features/finance/PayFromBalanceConfirm'
import { PlanHistory } from './PlanHistory'
import { UsageRow } from './UsageRow'
import { formatDateTime, formatDay, formatMoney } from '@/lib/format'
import { applyServerErrors } from '@/lib/server-errors'
import { cn } from '@/lib/utils'

const sectionTitle = 'text-[11px] font-bold tracking-wider text-slate-400 uppercase'

/** Предвыбор из «Центры у лимита»: тариф и причина подставлены, их можно поправить. */
export type PlanChangePreset = { planId: string; reason: string }

export function PlanChangeDialog({ center, preset, onClose }: { center: CenterDto | null; preset?: PlanChangePreset | null; onClose: () => void }) {
  const { t } = useTranslation()
  const centerId = center?.id ?? null
  const info = useGetPlanChangeQuery(centerId ?? skipToken)
  const data = info.data && info.data.center.id === centerId ? info.data : undefined
  const [requestPlanChange, { isLoading: requesting }] = useRequestPlanChangeMutation()
  // диалоги поверх: подтверждение оплаты, списание с баланса, отмена счёта
  const [confirmId, setConfirmId] = useState<string | null>(null)
  const [payInvoice, setPayInvoice] = useState<InvoiceDto | null>(null)
  const [cancelInvoice, setCancelInvoice] = useState<InvoiceDto | null>(null)
  const c = data?.center ?? center

  return (
    <>
      <Dialog open={centerId !== null} onOpenChange={open => !open && !requesting && onClose()}>
        <DialogContent className="max-h-[92dvh] overflow-y-auto [--dialog-p:--spacing(6)] sm:max-w-2xl">
          <DialogHeader>
            <DialogTitle className="text-base font-extrabold text-heading">{t('planChange.title', { name: c?.name ?? '…' })}</DialogTitle>
            <DialogDescription>{c ? t('planChange.meta', { city: c.city, owner: c.owner, phone: c.phone }) : ' '}</DialogDescription>
          </DialogHeader>
          {info.error && !data ? (
            <QueryError error={info.error} onRetry={() => info.refetch()} />
          ) : !data || !center ? (
            <div className="h-64 animate-pulse rounded-xl bg-slate-100" />
          ) : (
            <div className="flex flex-col gap-5">
              <CurrentPlan c={center} plan={data.center.plan} />
              {data.pending ? (
                <PendingInvoice
                  inv={data.pending}
                  onConfirm={() => setConfirmId(data.pending!.id)}
                  onPayFromBalance={() => setPayInvoice(data.pending)}
                  onCancel={() => setCancelInvoice(data.pending)}
                  onPaid={onClose}
                />
              ) : (
                // key: после смены тарифа (или отмены счёта) форма начинается заново
                <PlanForm
                  key={`${data.center.plan}-${data.options.length}`}
                  info={data}
                  center={center}
                  preset={preset}
                  requestPlanChange={requestPlanChange} requesting={requesting}
                  onDone={onClose}
                  onRefresh={() => info.refetch()}
                />
              )}
              <PlanHistory items={data.history} />
            </div>
          )}
        </DialogContent>
      </Dialog>
      <PaymentConfirmDialog invoiceId={confirmId} onClose={() => setConfirmId(null)} onPaid={onClose} />
      <PayFromBalanceConfirm invoice={payInvoice} onClose={() => setPayInvoice(null)} onPaid={onClose} />
      <CancelInvoiceDialog invoice={cancelInvoice} onClose={() => setCancelInvoice(null)} />
    </>
  )
}

/** plan — название тарифа из свежего ответа сервера; остальное — из CenterDto экрана. */
function CurrentPlan({ c, plan }: { c: CenterDto; plan: string }) {
  const { t } = useTranslation()
  return (
    <section aria-label={t('planChange.now')} className="flex flex-col gap-2.5">
      <div className="flex items-center justify-between gap-3">
        <div className={sectionTitle}>{t('planChange.now')}</div>
        <StatusBadge tone="slate">
          {t('planChange.currentPlan', {
            plan,
            price: plan === c.plan && c.monthlyPrice ? t('planChange.perMonth', { price: formatMoney(c.monthlyPrice) }) : t('planChange.free'),
          })}
        </StatusBadge>
      </div>
      {c.usage.map(u => (
        <UsageRow key={u.key} u={u} />
      ))}
    </section>
  )
}

/** Тариф-кандидат: цена и разница словами, превышения лимитов (если есть), можно ли оплатить с баланса. */
function OptionCard({ o, checked, onSelect }: { o: PlanOption; checked: boolean; onSelect: () => void }) {
  const { t } = useTranslation()
  return (
    <ChoiceCard
      checked={checked}
      onSelect={onSelect}
      title={o.name}
      aside={
        <span className="text-xs font-extrabold whitespace-nowrap text-heading">
          {o.price ? t('planChange.perMonth', { price: formatMoney(o.price) }) : t('planChange.freeCap')}
        </span>
      }
    >
      <span className="flex flex-wrap items-center gap-x-2 gap-y-1">
        {o.recommended && <StatusBadge tone="emerald">{t('planChange.recommended')}</StatusBadge>}
        {o.delta !== 0 && (
          <span className={cn('font-medium', o.delta < 0 ? 'text-slate-600' : 'text-slate-700')}>
            {t(o.delta < 0 ? 'planChange.cheaper' : 'planChange.pricier', { value: formatMoney(Math.abs(o.delta)) })}
          </span>
        )}
      </span>
      {!o.fits && o.exceeded?.length ? <span className="mt-1 block text-amber-700">{t('planChange.overLimit', { list: o.exceeded.join('; ') })}</span> : null}
      {o.price > 0 && (
        <span className={cn('mt-1 block', o.payable ? 'text-emerald-700' : 'text-slate-500')}>
          {o.payable ? `✓ ${t('planChange.payableHint')}` : t('planChange.notPayableHint')}
        </span>
      )}
    </ChoiceCard>
  )
}

/** Что приостановится на тарифе меньше использования центра (BR-044): порядок, что сохраняется, подтверждение. */
function SuspensionNote({ o, accepted, onAccept }: { o: PlanOption; accepted: boolean; onAccept: (v: boolean) => void }) {
  const { t } = useTranslation()
  const over = (o.after ?? []).filter(u => u.used > u.limit)
  return (
    <section aria-label={t('planChange.suspend.title', { plan: o.name })} className="flex flex-col gap-2.5 rounded-xl border border-amber-200 bg-amber-50 p-3.5 text-xs text-amber-950">
      <div className="font-bold">{t('planChange.suspend.title', { plan: o.name })}</div>
      <ul className="flex list-disc flex-col gap-1.5 pl-4 leading-relaxed">
        {over.map(u => (
          <li key={u.key}>{t(`planChange.suspend.${u.key}`, { used: u.used, limit: u.limit })}</li>
        ))}
        <li>{t('planChange.suspend.students')}</li>
        <li>{t('planChange.suspend.restore')}</li>
      </ul>
      <label className="flex cursor-pointer items-start gap-2.5 border-t border-amber-200 pt-2.5">
        <input type="checkbox" checked={accepted} onChange={e => onAccept(e.target.checked)} className="mt-0.5 size-4 accent-brand" />
        <span>{t('planChange.suspend.confirm')}</span>
      </label>
    </section>
  )
}

type PayMode = 'invoice' | 'balance' | 'defer'
type Form = { plan: string; reason: string; payMode: PayMode; deferConfirmed: boolean; acceptSuspension: boolean; payment: string }

type PlanFormProps = {
  info: PlanChangeInfo
  /** Центр с экрана: баланс и «доступно» для подсказки об оплате с баланса. */
  center: CenterDto
  preset?: PlanChangePreset | null
  requestPlanChange: ReturnType<typeof useRequestPlanChangeMutation>[0]
  requesting: boolean
  onDone: () => void
  onRefresh: () => void
}

function PlanForm({ info, center: c, preset, requestPlanChange, requesting, onDone, onRefresh }: PlanFormProps) {
  const { t } = useTranslation()
  const { options } = info
  const initial = options.find(o => o.id === preset?.planId) ?? options.find(o => o.recommended && o.fits) ?? options.find(o => o.fits)
  const { register, handleSubmit, control, setValue, setError, clearErrors, formState } = useForm<Form>({
    defaultValues: { plan: initial?.id ?? '', reason: preset?.reason ?? '', payMode: 'invoice', deferConfirmed: false, acceptSuspension: false, payment: '' },
  })
  const errors = formState.errors
  const [planId, payMode, deferConfirmed, acceptSuspension] = useWatch({ control, name: ['plan', 'payMode', 'deferConfirmed', 'acceptSuspension'] })
  const sel = options.find(o => o.id === planId)
  const needsAccept = !!sel && !sel.fits

  const pickPlan = (o: PlanOption) => {
    setValue('plan', o.id)
    setValue('acceptSuspension', false)
    clearErrors()
    // бесплатный тариф оплачивать не нужно; «с баланса» — только если хватает
    if (o.price === 0 || (payMode === 'balance' && !o.payable)) {
      setValue('payMode', 'invoice')
      setValue('deferConfirmed', false)
    }
  }
  const pickMode = (m: PayMode) => {
    setValue('payMode', m)
    if (m !== 'defer') setValue('deferConfirmed', false)
    clearErrors('payment')
  }

  const onSubmit = handleSubmit(async v => {
    if (!sel) return
    const paid = sel.price > 0
    try {
      const r = await requestPlanChange({
        centerId: c.id,
        payload: {
          planId: sel.id,
          reason: v.reason,
          payFromBalance: paid && v.payMode === 'balance',
          deferPayment: paid && v.payMode === 'defer',
          deferConfirmed: v.deferConfirmed,
          acceptSuspension: !sel.fits && v.acceptSuspension,
        },
      }).unwrap()
      const amount = r.invoice ? formatMoney(r.invoice.amount) : ''
      if (r.mode === 'invoice') {
        // остаёмся в окне: теперь видны счёт и действия оплаты
        toast.success(t('planChange.done.invoice', { id: r.invoice?.id ?? '', amount }))
        return
      }
      if (r.mode === 'deferred')
        toast.success(t('planChange.done.deferred', { name: r.center.name, plan: r.center.plan, id: r.invoice?.id ?? '', date: r.invoice?.dueAt ? formatDay(r.invoice.dueAt) : '' }))
      else toast.success(t(r.mode === 'paid' ? 'planChange.done.paid' : 'planChange.done.applied', { name: r.center.name, plan: r.center.plan, amount }))
      onDone()
    } catch (e) {
      if (applyServerErrors(e, setError, ['plan', 'reason', 'payment'])) return
      toast.error(errorMessage(e, t('common.saveError')))
      if (isApiError(e) && e.code === 'CONFLICT') onRefresh() // например, счёт уже выставлен из другой вкладки
    }
  })

  const summary = !sel
    ? null
    : sel.price === 0
      ? t('planChange.summary.free', { plan: sel.name })
      : payMode === 'defer'
        ? t('planChange.summary.defer', { price: formatMoney(sel.price) })
        : payMode === 'balance'
          ? t('planChange.summary.balance', { price: formatMoney(sel.price) }) +
            (sel.balanceAfter !== undefined ? ` ${t('planChange.summary.balanceAfter', { after: formatMoney(sel.balanceAfter) })}` : '')
          : t(sel.delta < 0 ? 'planChange.summary.invoiceDown' : 'planChange.summary.invoice', { price: formatMoney(sel.price) })

  const submitLabel = !sel
    ? t('planChange.submit.choose')
    : sel.price === 0
      ? t('planChange.submit.free', { plan: sel.name })
      : t(`planChange.submit.${payMode}`, { price: formatMoney(sel.price) })

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-5">
      <fieldset className="flex flex-col gap-2">
        <legend className={cn(sectionTitle, 'mb-2')}>{t('planChange.newPlan')}</legend>
        {!options.length ? (
          <p className="text-xs text-slate-500">{t('planChange.noOptions')}</p>
        ) : (
          <div role="radiogroup" aria-label={t('planChange.newPlan')} className="flex flex-col gap-2">
            {options.map(o => (
              <OptionCard key={o.id} o={o} checked={o.id === planId} onSelect={() => pickPlan(o)} />
            ))}
          </div>
        )}
        {errors.plan && <span role="alert" className="text-[11px] text-rose-600">{errors.plan.message}</span>}
      </fieldset>

      {sel && needsAccept && (
        <SuspensionNote
          o={sel}
          accepted={acceptSuspension}
          onAccept={v => {
            setValue('acceptSuspension', v)
            clearErrors('plan')
          }}
        />
      )}

      {/* как лягут лимиты центра на выбранном тарифе — до выставления счёта */}
      {sel?.after?.length ? (
        <section aria-label={t('planChange.after', { plan: sel.name })} className="flex flex-col gap-2.5">
          <div className={sectionTitle}>{t('planChange.after', { plan: sel.name })}</div>
          {sel.after.map(u => (
            <UsageRow key={u.key} u={u} />
          ))}
        </section>
      ) : null}

      <Field label={t('planChange.reason')} htmlFor="pc-reason" required hint={t('planChange.reasonHint')} error={errors.reason?.message}>
        <textarea
          rows={2}
          placeholder={t('planChange.reasonPlaceholder')}
          className={inputClass(errors.reason)}
          {...fieldAria('pc-reason', errors.reason?.message, true)}
          {...register('reason', { onChange: () => clearErrors('reason') })}
        />
      </Field>

      {sel && sel.price > 0 && (
        <fieldset className="flex flex-col gap-2">
          <legend className="mb-2 text-[11px] font-semibold text-slate-600">{t('planChange.howToPay')}</legend>
          <div role="radiogroup" aria-label={t('planChange.howToPay')} className="flex flex-col gap-2">
            <ChoiceCard checked={payMode === 'invoice'} onSelect={() => pickMode('invoice')} title={t('planChange.modes.invoice')}>
              {t('planChange.modes.invoiceText')}
            </ChoiceCard>
            <ChoiceCard checked={payMode === 'balance'} disabled={!sel.payable} onSelect={() => pickMode('balance')} title={t('planChange.modes.balance')}>
              {sel.payable ? (
                t('planChange.modes.balanceOk', { balance: formatMoney(c.balance), available: formatMoney(c.available) })
              ) : (
                <span className="text-rose-600">{t('planChange.modes.balanceShort', { available: formatMoney(c.available), price: formatMoney(sel.price) })}</span>
              )}
            </ChoiceCard>
            <ChoiceCard checked={payMode === 'defer'} onSelect={() => pickMode('defer')} title={t('planChange.modes.defer')}>
              {t('planChange.modes.deferText')}
            </ChoiceCard>
          </div>
          {payMode === 'defer' && (
            <label className="flex cursor-pointer items-start gap-2.5 rounded-xl border border-amber-200 bg-amber-50 p-3 text-xs text-slate-700">
              <input
                type="checkbox"
                checked={deferConfirmed}
                onChange={e => {
                  setValue('deferConfirmed', e.target.checked)
                  clearErrors('payment')
                }}
                className="mt-0.5 size-4 accent-brand"
              />
              <span>{t('planChange.modes.deferConfirm')}</span>
            </label>
          )}
          {errors.payment && <span role="alert" className="text-[11px] text-rose-600">{errors.payment.message}</span>}
        </fieldset>
      )}

      {summary && <p className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px] leading-relaxed text-slate-600">{summary}</p>}

      <DialogFooter>
        <Button type="button" variant="outline" size="lg" onClick={onDone} disabled={requesting}>
          {t('common.cancel')}
        </Button>
        <Button type="submit" size="lg" disabled={!sel || requesting || (needsAccept && !acceptSuspension)}>
          {requesting ? t('planChange.submit.busy') : submitLabel}
        </Button>
      </DialogFooter>
    </form>
  )
}

type PendingProps = { inv: InvoiceDto; onConfirm: () => void; onPayFromBalance: () => void; onCancel: () => void; onPaid: () => void }

function PendingInvoice({ inv, onConfirm, onPayFromBalance, onCancel, onPaid }: PendingProps) {
  const { t } = useTranslation()
  const [payOnline, { isLoading: payingOnline }] = usePayOnlineMutation()
  const canPay = !!inv.fromBalance?.possible

  const demoOnline = async () => {
    try {
      const paid = await payOnline(inv.id).unwrap()
      toast.success(paidMessage(t, paid))
      onPaid()
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  return (
    <section aria-label={t('planChange.pending.title', { id: inv.id })} className="flex flex-col gap-3 rounded-xl border border-amber-200 bg-amber-50 p-4">
      <div className="flex items-start justify-between gap-3">
        <div>
          <div className="text-xs font-bold text-amber-900">
            {t('planChange.pending.title', { id: inv.id })}
            {inv.deferred && ` · ${t('planChange.pending.deferredMark')}`}
          </div>
          <div className="mt-0.5 text-[11px] text-amber-800">{t('planChange.pending.issued', { purpose: inv.purpose, date: formatDateTime(inv.issuedAt) })}</div>
          {inv.reason && <div className="mt-0.5 text-[11px] text-amber-800/80">{t('planChange.pending.reason', { reason: inv.reason })}</div>}
        </div>
        <div className="text-base font-extrabold whitespace-nowrap text-amber-900 tabular-nums">{formatMoney(inv.amount)}</div>
      </div>
      <p className="text-[11px] leading-relaxed text-amber-900">
        {inv.deferred && inv.plan ? t('planChange.pending.textDeferred', { plan: inv.plan.fromName }) : t('planChange.pending.text')}
      </p>
      <div className="flex flex-wrap gap-2">
        <Button onClick={onConfirm}>{t('planChange.pending.confirm')}</Button>
        <Button variant="outline" onClick={onPayFromBalance} disabled={!canPay}>
          {t('planChange.pending.payFromBalance')}
        </Button>
        <Button variant="outline" className="border-dashed" onClick={demoOnline} disabled={payingOnline}>
          {t('planChange.pending.demoOnline')}
        </Button>
        <Button variant="outline" className="text-rose-600 hover:bg-rose-50 hover:text-rose-700" onClick={onCancel}>
          {inv.deferred ? t('planChange.pending.cancelDeferred') : t('planChange.pending.cancel')}
        </Button>
      </div>
      {!canPay && <p className="text-[11px] text-amber-800">{t('planChange.pending.cannotPay')}</p>}
    </section>
  )
}
