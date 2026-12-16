/* Изменение пакета (PLT-SMS-010): цена и описание, причина обязательна; новая цена — для новых продаж (BR-020). Проверки — на сервере. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Field } from '@/global/components/Field'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { Button } from '@/components/ui/button'
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog'
import type { SmsPackage } from '@/features/sms/api/types'
import { formatNumber } from '@/lib/format'
import { applyServerErrors } from '@/lib/server-errors'
import { cn } from '@/lib/utils'
import { useUpdateSmsPackageMutation } from '../api/smsBillingApi'

type Form = { price: string; description: string; reason: string }

export function PackageEditDialog({ pkg, onClose }: { pkg: SmsPackage | null; onClose: () => void }) {
  const { t } = useTranslation()
  const [updatePackage, { isLoading: saving }] = useUpdateSmsPackageMutation()
  return (
    <Dialog open={!!pkg} onOpenChange={open => !open && !saving && onClose()}>
      <DialogContent className="max-h-[92dvh] overflow-y-auto [--dialog-p:--spacing(6)] sm:max-w-lg">
        {pkg && (
          <>
            <DialogHeader>
              <DialogTitle className="text-base font-extrabold text-heading">{t('smsBilling.editTitle', { value: formatNumber(pkg.sms) })}</DialogTitle>
              <DialogDescription>{t('smsBilling.editText')}</DialogDescription>
            </DialogHeader>
            <EditForm key={pkg.id} pkg={pkg} saving={saving} onCancel={onClose} updatePackage={updatePackage} />
          </>
        )}
      </DialogContent>
    </Dialog>
  )
}

type FormProps = {
  pkg: SmsPackage
  saving: boolean
  onCancel: () => void
  updatePackage: ReturnType<typeof useUpdateSmsPackageMutation>[0]
}

function EditForm({ pkg, saving, onCancel, updatePackage }: FormProps) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm<Form>({
    defaultValues: { price: String(pkg.price), description: pkg.description, reason: '' },
  })
  const errors = formState.errors

  const onSubmit = handleSubmit(async v => {
    try {
      await updatePackage({ id: pkg.id, price: v.price.trim() === '' ? null : Number(v.price), description: v.description, reason: v.reason }).unwrap()
      toast.success(t('smsBilling.saved', { value: formatNumber(pkg.sms) }))
      onCancel()
    } catch (e) {
      if (!applyServerErrors(e, setError, ['price', 'description', 'reason'])) toast.error(errorMessage(e, t('common.saveError')))
    }
  })

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('smsBilling.price')} htmlFor="pkg-price" required hint={t('smsBilling.priceHint')} error={errors.price?.message}>
        <input
          type="number"
          min={1}
          inputMode="numeric"
          className={cn(inputClass(errors.price), 'tabular-nums')}
          {...fieldAria('pkg-price', errors.price?.message, true)}
          {...register('price', { onChange: () => clearErrors('price') })}
        />
      </Field>
      <Field label={t('smsBilling.description')} htmlFor="pkg-description" required error={errors.description?.message}>
        <input className={inputClass(errors.description)} {...fieldAria('pkg-description', errors.description?.message)} {...register('description', { onChange: () => clearErrors('description') })} />
      </Field>
      <Field label={t('smsBilling.reason')} htmlFor="pkg-reason" required error={errors.reason?.message}>
        <textarea
          rows={2}
          placeholder={t('smsBilling.reasonPlaceholder')}
          className={inputClass(errors.reason)}
          {...fieldAria('pkg-reason', errors.reason?.message)}
          {...register('reason', { onChange: () => clearErrors('reason') })}
        />
      </Field>
      <DialogFooter>
        <Button type="button" variant="outline" size="lg" onClick={onCancel} disabled={saving}>
          {t('common.cancel')}
        </Button>
        <Button type="submit" size="lg" disabled={saving}>
          {saving ? t('smsBilling.saving') : t('smsBilling.save')}
        </Button>
      </DialogFooter>
    </form>
  )
}
