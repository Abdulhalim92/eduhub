/* Диалоги каталога: новый курс (черновик), цена с причиной, снятие с публикации с причиной (BR-011). Проверки — на сервере. */
import type { ReactNode } from 'react'
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Field } from '@/global/components/Field'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { Button } from '@/components/ui/button'
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog'
import { formatMoney } from '@/lib/format'
import { applyServerErrors } from '@/lib/server-errors'
import { cn } from '@/lib/utils'
import { useCreateCourseMutation, useSetCoursePriceMutation, useUnpublishCourseMutation } from '../api/marketplaceApi'
import type { Course } from '../api/types'
import { FormSelect } from '@/global/components/Select'

const num = (s: string) => (s.trim() === '' ? null : Number(s))

function Shell({ open, busy, onClose, title, text, children }: { open: boolean; busy: boolean; onClose: () => void; title: string; text: string; children: ReactNode }) {
  return (
    <Dialog open={open} onOpenChange={o => !o && !busy && onClose()}>
      <DialogContent className="max-h-[92dvh] overflow-y-auto [--dialog-p:--spacing(6)] sm:max-w-lg">
        <DialogHeader>
          <DialogTitle className="text-base font-extrabold text-heading">{title}</DialogTitle>
          <DialogDescription>{text}</DialogDescription>
        </DialogHeader>
        {children}
      </DialogContent>
    </Dialog>
  )
}

function Footer({ busy, onCancel, submit, submitting }: { busy: boolean; onCancel: () => void; submit: string; submitting: string }) {
  const { t } = useTranslation()
  return (
    <DialogFooter>
      <Button type="button" variant="outline" size="lg" onClick={onCancel} disabled={busy}>
        {t('common.cancel')}
      </Button>
      <Button type="submit" size="lg" disabled={busy}>
        {busy ? submitting : submit}
      </Button>
    </DialogFooter>
  )
}

/** Новый курс — черновик; наполняется на странице курса (PLT-MKT-040). Направления — курсов каталога (не центров). */
export function CreateCourseDialog({
  open,
  directions,
  onClose,
  onCreated,
}: {
  open: boolean
  directions: string[]
  onClose: () => void
  onCreated: (c: Course) => void
}) {
  const { t } = useTranslation()
  const [createCourse, { isLoading: busy }] = useCreateCourseMutation()
  const { control, register, handleSubmit, setError, clearErrors, formState, reset } = useForm({ defaultValues: { title: '', direction: '', price: '' } })
  const errors = formState.errors
  const close = () => {
    reset()
    onClose()
  }
  const onSubmit = handleSubmit(async v => {
    try {
      const c = await createCourse({ title: v.title.trim(), direction: v.direction, price: num(v.price) }).unwrap()
      toast.success(t('marketplace.created', { title: c.title }))
      reset()
      onCreated(c)
    } catch (e) {
      if (!applyServerErrors(e, setError, ['title', 'direction', 'price'])) toast.error(errorMessage(e, t('common.saveError')))
    }
  })
  return (
    <Shell open={open} busy={busy} onClose={close} title={t('marketplace.createTitle')} text={t('marketplace.createText')}>
      <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
        <Field label={t('marketplace.fields.title')} htmlFor="course-title" required error={errors.title?.message}>
          <input className={inputClass(errors.title)} {...fieldAria('course-title', errors.title?.message)} {...register('title', { onChange: () => clearErrors('title') })} />
        </Field>
        <Field label={t('marketplace.fields.direction')} htmlFor="course-direction" required error={errors.direction?.message}>
          <FormSelect control={control} name="direction" {...fieldAria('course-direction', errors.direction?.message)} onValueChange={() => clearErrors('direction')}>
            <option value="">{t('marketplace.fields.directionPlaceholder')}</option>
            {directions.map(d => (
              <option key={d} value={d}>
                {d}
              </option>
            ))}
          </FormSelect>
        </Field>
        <Field label={t('marketplace.fields.price')} htmlFor="course-price" required error={errors.price?.message}>
          <input
            type="number"
            min={1}
            inputMode="numeric"
            className={cn(inputClass(errors.price), 'tabular-nums')}
            {...fieldAria('course-price', errors.price?.message)}
            {...register('price', { onChange: () => clearErrors('price') })}
          />
        </Field>
        <Footer busy={busy} onCancel={close} submit={t('marketplace.create')} submitting={t('marketplace.saving')} />
      </form>
    </Shell>
  )
}

/** Цена курса: новая — для новых покупок; та же цена или без причины — отказ (PLT-MKT-050). */
export function PriceDialog({ course, onClose }: { course: Course | null; onClose: () => void }) {
  const { t } = useTranslation()
  const [setPrice, { isLoading: busy }] = useSetCoursePriceMutation()
  return (
    <Shell
      open={!!course}
      busy={busy}
      onClose={onClose}
      title={t('marketplace.priceTitle', { title: course?.title ?? '' })}
      text={course ? t('marketplace.priceText', { value: formatMoney(course.price) }) : ''}
    >
      {course && <PriceForm key={course.id} course={course} busy={busy} onCancel={onClose} setPrice={setPrice} />}
    </Shell>
  )
}

function PriceForm({ course, busy, onCancel, setPrice }: { course: Course; busy: boolean; onCancel: () => void; setPrice: ReturnType<typeof useSetCoursePriceMutation>[0] }) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { price: String(course.price), reason: '' } })
  const errors = formState.errors
  const onSubmit = handleSubmit(async v => {
    try {
      await setPrice({ id: course.id, price: num(v.price), reason: v.reason }).unwrap()
      toast.success(t('marketplace.priceSaved', { title: course.title }))
      onCancel()
    } catch (e) {
      if (!applyServerErrors(e, setError, ['price', 'reason'])) toast.error(errorMessage(e, t('common.saveError')))
    }
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('marketplace.fields.price')} htmlFor="price-value" required error={errors.price?.message}>
        <input type="number" min={1} inputMode="numeric" className={cn(inputClass(errors.price), 'tabular-nums')} {...fieldAria('price-value', errors.price?.message)} {...register('price', { onChange: () => clearErrors('price') })} />
      </Field>
      <Field label={t('marketplace.fields.reason')} htmlFor="price-reason" required error={errors.reason?.message}>
        <textarea rows={2} className={inputClass(errors.reason)} {...fieldAria('price-reason', errors.reason?.message)} {...register('reason', { onChange: () => clearErrors('reason') })} />
      </Field>
      <Footer busy={busy} onCancel={onCancel} submit={t('marketplace.savePrice')} submitting={t('marketplace.saving')} />
    </form>
  )
}

/** Снятие с публикации: курс исчезает из каталога центров, купившие сохраняют доступ (PLT-MKT-050). */
export function UnpublishDialog({ course, onClose }: { course: Course | null; onClose: () => void }) {
  const { t } = useTranslation()
  const [unpublish, { isLoading: busy }] = useUnpublishCourseMutation()
  return (
    <Shell open={!!course} busy={busy} onClose={onClose} title={t('marketplace.unpublishTitle', { title: course?.title ?? '' })} text={t('marketplace.unpublishText')}>
      {course && <UnpublishForm key={course.id} course={course} busy={busy} onCancel={onClose} unpublish={unpublish} />}
    </Shell>
  )
}

function UnpublishForm({ course, busy, onCancel, unpublish }: { course: Course; busy: boolean; onCancel: () => void; unpublish: ReturnType<typeof useUnpublishCourseMutation>[0] }) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { reason: '' } })
  const errors = formState.errors
  const onSubmit = handleSubmit(async v => {
    try {
      await unpublish({ id: course.id, reason: v.reason }).unwrap()
      toast.success(t('marketplace.unpublished', { title: course.title }))
      onCancel()
    } catch (e) {
      if (!applyServerErrors(e, setError, ['reason'])) toast.error(errorMessage(e, t('common.saveError')))
    }
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('marketplace.fields.reason')} htmlFor="unpublish-reason" required error={errors.reason?.message}>
        <textarea rows={2} className={inputClass(errors.reason)} {...fieldAria('unpublish-reason', errors.reason?.message)} {...register('reason', { onChange: () => clearErrors('reason') })} />
      </Field>
      <Footer busy={busy} onCancel={onCancel} submit={t('marketplace.unpublish')} submitting={t('marketplace.saving')} />
    </form>
  )
}
