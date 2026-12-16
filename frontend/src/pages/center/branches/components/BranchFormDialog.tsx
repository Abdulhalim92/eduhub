/* Заявка филиала (PLT-MOD-040, PLT-MOD-050): новая, просмотр (на модерации, опубликована, отклонена) или исправление
   возвращённой с комментарием модерации. Точка на карте — «Определить по адресу» (геокодер) или вручную. Проверки — на сервере. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { Button } from '@/components/ui/button'
import { DialogFooter } from '@/components/ui/dialog'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { cn } from '@/lib/utils'
import { useLazyGeocodeQuery, useResubmitBranchMutation, useSubmitBranchMutation } from '../api/branchesApi'
import type { BranchInput, BranchRequest } from '../api/types'
import { BranchStatusBadge } from './cells'
import { FormSelect } from '@/global/components/Select'

type Props = {
  /** null — закрыто; 'new' — новая заявка; заявка — просмотр или исправление. */
  target: BranchRequest | 'new' | null
  centerId: number
  defaults: { city: string; phone: string }
  cities: string[]
  onClose: () => void
}

export function BranchFormDialog({ target, centerId, defaults, cities, onClose }: Props) {
  const { t } = useTranslation()
  const [submit, s] = useSubmitBranchMutation()
  const [resubmit, r] = useResubmitBranchMutation()
  const busy = s.isLoading || r.isLoading
  const request = target && target !== 'new' ? target : null
  return (
    <FormDialog open={!!target} busy={busy} onClose={onClose} title={request ? t('branches.form.requestTitle') : t('branches.form.newTitle')} text={request?.branch}>
      {target && (
        <BranchForm
          key={request?.id ?? 'new'}
          request={request}
          defaults={defaults}
          cities={cities}
          busy={busy}
          onClose={onClose}
          save={v => (request ? resubmit({ centerId, id: request.id, ...v }).unwrap() : submit({ centerId, ...v }).unwrap())}
        />
      )}
    </FormDialog>
  )
}

type Values = { branch: string; city: string; district: string; address: string; phone: string; lat: string; lng: string; ru: string; tj: string; en: string }
/** Ошибки сервера по полям: gps — общая для широты и долготы, descRu — русское описание. */
type ErrorKey = keyof Values | 'gps' | 'descRu'

function BranchForm({ request, defaults, cities, busy, onClose, save }: Omit<Props, 'target' | 'centerId'> & { request: BranchRequest | null; busy: boolean; save: (v: BranchInput) => Promise<BranchRequest> }) {
  const { t } = useTranslation()
  const readOnly = !!request && request.status !== 'returned'
  const [geocode, geo] = useLazyGeocodeQuery()
  const { control, register, handleSubmit, setError, clearErrors, setValue, getValues, formState } = useForm<Values & { gps: string; descRu: string }>({
    defaultValues: request
      ? { branch: request.branch, city: request.city, district: request.district, address: request.address, phone: request.phone, lat: String(request.gps.lat), lng: String(request.gps.lng), ru: request.desc.ru, tj: request.desc.tj, en: request.desc.en }
      : { branch: '', city: defaults.city || cities[0] || '', district: '', address: '', phone: defaults.phone, lat: '', lng: '', ru: '', tj: '', en: '' },
  })
  const e = formState.errors
  const msg = (k: ErrorKey) => e[k]?.message
  const reg = (k: keyof Values, errorKey: ErrorKey = k, hint = false) => ({
    disabled: readOnly,
    className: inputClass(e[errorKey]),
    ...fieldAria(`br-${k}`, msg(errorKey), hint),
    // широта и долгота делят одну ошибку «gps»
    ...(errorKey === 'gps' && { 'aria-describedby': msg('gps') ? 'br-gps-error' : undefined }),
    ...register(k, { onChange: () => clearErrors(errorKey) }),
  })
  const sel = (k: Parameters<typeof reg>[0]) => ({ control, name: k, onValueChange: () => clearErrors(k), ...fieldAria(`br-${k}`, e[k]?.message), disabled: readOnly })
  const num = (v: string) => (v.trim() === '' ? null : Number(v))

  const locate = async () => {
    try {
      const p = await geocode({ city: getValues('city'), address: getValues('address') }).unwrap()
      setValue('lat', String(p.lat))
      setValue('lng', String(p.lng))
      clearErrors('gps')
    } catch (err) {
      if (!applyServerErrors(err, setError, ['address'])) toast.error(t('common.saveError'))
    }
  }

  const onSubmit = handleSubmit(async v => {
    const body: BranchInput = {
      branch: v.branch.trim(),
      city: v.city,
      district: v.district.trim(),
      address: v.address.trim(),
      phone: v.phone.trim(),
      gps: { lat: num(v.lat), lng: num(v.lng) },
      desc: { ru: v.ru.trim(), tj: v.tj.trim(), en: v.en.trim() },
    }
    const res = await submitForm(() => save(body), err => applyServerErrors(err, setError, ['branch', 'city', 'address', 'phone', 'gps', 'descRu']), t('common.saveError'))
    if (!res) return
    toast.success(t('branches.form.sent', { name: res.branch }))
    onClose()
  })

  const note =
    request &&
    {
      returned: ['border-amber-200 bg-amber-50 text-amber-900', t('branches.form.returned', { reason: request.reason })],
      rejected: ['border-rose-200 bg-rose-50 text-rose-800', t('branches.form.rejected', { reason: request.reason })],
      pending: ['border-indigo-200 bg-indigo-50 text-indigo-900', t('branches.form.pending')],
      published: ['border-emerald-200 bg-emerald-50 text-emerald-900', t('branches.form.published')],
    }[request.status]

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      {request && <BranchStatusBadge status={request.status} />}
      {note && (
        <p role="status" className={cn('rounded-xl border p-3 text-[11px] leading-relaxed', note[0])}>
          {note[1]}
        </p>
      )}
      <Field label={t('branches.form.branch')} htmlFor="br-branch" required error={msg('branch')}>
        <input placeholder={t('branches.form.branchPlaceholder')} {...reg('branch')} />
      </Field>
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        <Field label={t('branches.form.city')} htmlFor="br-city" required error={msg('city')}>
          <FormSelect {...sel('city')}>
            {[...new Set([getValues('city'), ...cities])].filter(Boolean).map(c => (
              <option key={c} value={c}>
                {c}
              </option>
            ))}
          </FormSelect>
        </Field>
        <Field label={t('branches.form.district')} htmlFor="br-district" optional>
          <input placeholder={t('branches.form.districtPlaceholder')} {...reg('district')} />
        </Field>
      </div>
      <Field label={t('branches.form.address')} htmlFor="br-address" required error={msg('address')}>
        <input placeholder={t('branches.form.addressPlaceholder')} {...reg('address')} />
      </Field>
      <Field label={t('branches.form.phone')} htmlFor="br-phone" required error={msg('phone')}>
        <input type="tel" placeholder="+992 90 000 00 00" {...reg('phone')} />
      </Field>
      <fieldset className="flex flex-col gap-2">
        <div className="flex items-center justify-between gap-2">
          <legend className="text-[11px] font-semibold text-slate-600">
            {t('branches.form.point')} <span className="text-rose-500">*</span>
          </legend>
          {!readOnly && (
            <Button type="button" variant="outline" size="sm" onClick={locate} disabled={geo.isFetching}>
              {geo.isFetching ? t('branches.form.locating') : t('branches.form.locate')}
            </Button>
          )}
        </div>
        <div className="grid grid-cols-2 gap-3">
          <input type="number" step="0.0001" inputMode="decimal" aria-label={t('branches.form.lat')} placeholder={t('branches.form.latPlaceholder')} {...reg('lat', 'gps')} />
          <input type="number" step="0.0001" inputMode="decimal" aria-label={t('branches.form.lng')} placeholder={t('branches.form.lngPlaceholder')} {...reg('lng', 'gps')} />
        </div>
        <span className="text-[11px] text-slate-400">{t('branches.form.pointHint')}</span>
        {msg('gps') && (
          <span id="br-gps-error" role="alert" className="text-[11px] text-rose-600">
            {msg('gps')}
          </span>
        )}
      </fieldset>
      <Field label={t('branches.form.ru')} htmlFor="br-ru" required hint={t('branches.form.ruHint')} error={msg('descRu')}>
        <textarea rows={3} {...reg('ru', 'descRu', true)} />
      </Field>
      <Field label={t('branches.form.tj')} htmlFor="br-tj" hint={t('branches.form.tjHint')}>
        <textarea rows={3} {...reg('tj', 'tj', true)} />
      </Field>
      <Field label={t('branches.form.en')} htmlFor="br-en" optional>
        <textarea rows={2} {...reg('en')} />
      </Field>
      {readOnly ? (
        <DialogFooter>
          <Button type="button" variant="outline" size="lg" onClick={onClose}>
            {t('branches.form.close')}
          </Button>
        </DialogFooter>
      ) : (
        <FormFooter busy={busy} onCancel={onClose} busyLabel={t('branches.form.sending')} submit={request ? t('branches.form.resend') : t('branches.form.send')} />
      )}
    </form>
  )
}
