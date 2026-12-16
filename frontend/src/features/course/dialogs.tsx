/* Диалоги программы курса: модуль и урок, материал, удаление, данные курса. Проверки — на сервере: ошибки под полями,
   диалог остаётся открытым (PLT-MKT-030, критерий 3). Общие для платформы и кабинета центра. */
import { useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import {
  AlertDialog,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from '@/components/ui/alert-dialog'
import { Button } from '@/components/ui/button'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { cn } from '@/lib/utils'
import type { Course, MaterialType } from './api/types'
import { FormSelect } from '@/global/components/Select'

const MATERIAL_TYPES: MaterialType[] = ['plan', 'video', 'pdf', 'slides', 'test']

/** Каркас диалога и отправка формы — общие (components/FormDialog, lib/submit-form). */
const Shell = FormDialog
const Footer = FormFooter
/** Выполнить запрос; ошибки полей — под полями, остальные — тостом. true — успех. */
const run = async (save: () => Promise<unknown>, onFieldErrors: (e: unknown) => boolean, fallback: string) => (await submitForm(save, onFieldErrors, fallback)) !== undefined

/** Название модуля или урока (добавление и переименование). */
export function NameDialog({
  open,
  title,
  label,
  initial = '',
  busy,
  onClose,
  onSave,
}: {
  open: boolean
  title: string
  label: string
  initial?: string
  busy: boolean
  onClose: () => void
  onSave: (title: string) => Promise<unknown>
}) {
  const { t } = useTranslation()
  return (
    <Shell open={open} busy={busy} onClose={onClose} title={title}>
      {open && <NameForm key={title + initial} label={label} initial={initial} busy={busy} onClose={onClose} onSave={onSave} submit={t('course.save')} />}
    </Shell>
  )
}

function NameForm({ label, initial, busy, onClose, onSave, submit }: { label: string; initial: string; busy: boolean; onClose: () => void; onSave: (title: string) => Promise<unknown>; submit: string }) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { title: initial } })
  const error = formState.errors.title?.message
  const onSubmit = handleSubmit(async v => {
    if (await run(() => onSave(v.title.trim()), e => applyServerErrors(e, setError, ['title']), t('common.saveError'))) onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={label} htmlFor="course-name" required error={error}>
        <input autoFocus className={inputClass(error)} {...fieldAria('course-name', error)} {...register('title', { onChange: () => clearErrors('title') })} />
      </Field>
      <Footer busy={busy} onCancel={onClose} submit={submit} />
    </form>
  )
}

/** Материал урока: тип, название; у теста — число вопросов. Загрузка файлов пока имитируется (хранятся тип, название, размер). */
export function MaterialDialog({ open, busy, onClose, onSave }: { open: boolean; busy: boolean; onClose: () => void; onSave: (v: { type: string; name: string; questions: number | null }) => Promise<unknown> }) {
  const { t } = useTranslation()
  return (
    <Shell open={open} busy={busy} onClose={onClose} title={t('course.program.addMaterial')} text={t('course.program.materialText')}>
      {open && <MaterialForm busy={busy} onClose={onClose} onSave={onSave} />}
    </Shell>
  )
}

function MaterialForm({ busy, onClose, onSave }: { busy: boolean; onClose: () => void; onSave: (v: { type: string; name: string; questions: number | null }) => Promise<unknown> }) {
  const { t } = useTranslation()
  const { register, handleSubmit, control, setError, clearErrors, formState } = useForm({ defaultValues: { type: 'plan', name: '', questions: '10' } })
  const errors = formState.errors
  const type = useWatch({ control, name: 'type' })
  const onSubmit = handleSubmit(async v => {
    const ok = await run(
      () => onSave({ type: v.type, name: v.name.trim(), questions: v.type === 'test' ? Number(v.questions) : null }),
      e => applyServerErrors(e, setError, ['type', 'name', 'questions']),
      t('common.saveError'),
    )
    if (ok) onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('course.program.materialType')} htmlFor="material-type" required error={errors.type?.message}>
        <FormSelect control={control} name="type" {...fieldAria('material-type', errors.type?.message)} onValueChange={() => clearErrors('type')}>
          {MATERIAL_TYPES.map(m => (
            <option key={m} value={m}>
              {t(`course.materials.${m}`)}
            </option>
          ))}
        </FormSelect>
      </Field>
      <Field label={t('course.program.materialName')} htmlFor="material-name" required error={errors.name?.message}>
        <input className={inputClass(errors.name)} {...fieldAria('material-name', errors.name?.message)} {...register('name', { onChange: () => clearErrors('name') })} />
      </Field>
      {type === 'test' && (
        <Field label={t('course.program.questions')} htmlFor="material-questions" required error={errors.questions?.message}>
          <input
            type="number"
            min={1}
            inputMode="numeric"
            className={cn(inputClass(errors.questions), 'tabular-nums')}
            {...fieldAria('material-questions', errors.questions?.message)}
            {...register('questions', { onChange: () => clearErrors('questions') })}
          />
        </Field>
      )}
      <Footer busy={busy} onCancel={onClose} submit={t('course.program.addMaterial')} />
    </form>
  )
}

/** Действие с обязательной причиной: отзыв доступа, передача бесплатно, отказ по заявке. */
/** Подтверждение удаления (модуль удаляет свои уроки и материалы). */
export function ConfirmDelete({ open, title, text, busy, onClose, onConfirm }: { open: boolean; title: string; text: string; busy: boolean; onClose: () => void; onConfirm: () => void }) {
  const { t } = useTranslation()
  return (
    <AlertDialog open={open} onOpenChange={o => !o && !busy && onClose()}>
      <AlertDialogContent className="[--dialog-p:--spacing(6)]">
        <AlertDialogHeader>
          <AlertDialogTitle>{title}</AlertDialogTitle>
          <AlertDialogDescription>{text}</AlertDialogDescription>
        </AlertDialogHeader>
        <AlertDialogFooter>
          <AlertDialogCancel disabled={busy}>{t('common.cancel')}</AlertDialogCancel>
          <Button variant="destructive" onClick={onConfirm} disabled={busy}>
            {t('course.delete')}
          </Button>
        </AlertDialogFooter>
      </AlertDialogContent>
    </AlertDialog>
  )
}

/** Данные курса: название уникально, направление, описание до 600 символов (PLT-MKT-020, критерий 2). */
export function EditCourseDialog({
  course,
  directions,
  open,
  busy,
  onClose,
  onSave,
}: {
  course: Course
  directions: string[]
  open: boolean
  busy: boolean
  onClose: () => void
  onSave: (v: { title: string; direction: string; description: string }) => Promise<unknown>
}) {
  const { t } = useTranslation()
  return (
    <Shell open={open} busy={busy} onClose={onClose} title={t('course.edit.title')}>
      {open && <EditForm course={course} directions={directions} busy={busy} onClose={onClose} onSave={onSave} />}
    </Shell>
  )
}

function EditForm({ course, directions, busy, onClose, onSave }: { course: Course; directions: string[]; busy: boolean; onClose: () => void; onSave: (v: { title: string; direction: string; description: string }) => Promise<unknown> }) {
  const { t } = useTranslation()
  const { control, register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { title: course.title, direction: course.direction, description: course.description } })
  const errors = formState.errors
  const onSubmit = handleSubmit(async v => {
    const ok = await run(() => onSave({ title: v.title.trim(), direction: v.direction, description: v.description.trim() }), e => applyServerErrors(e, setError, ['title', 'direction', 'description']), t('common.saveError'))
    if (ok) onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('marketplace.fields.title')} htmlFor="edit-title" required error={errors.title?.message}>
        <input className={inputClass(errors.title)} {...fieldAria('edit-title', errors.title?.message)} {...register('title', { onChange: () => clearErrors('title') })} />
      </Field>
      <Field label={t('marketplace.fields.direction')} htmlFor="edit-direction" required error={errors.direction?.message}>
        <FormSelect control={control} name="direction" {...fieldAria('edit-direction', errors.direction?.message)} onValueChange={() => clearErrors('direction')}>
          {[...new Set([course.direction, ...directions])].map(d => (
            <option key={d} value={d}>
              {d}
            </option>
          ))}
        </FormSelect>
      </Field>
      <Field label={t('course.edit.description')} htmlFor="edit-description" hint={t('course.edit.descriptionHint')} error={errors.description?.message}>
        <textarea rows={5} className={inputClass(errors.description)} {...fieldAria('edit-description', errors.description?.message, true)} {...register('description', { onChange: () => clearErrors('description') })} />
      </Field>
      <Footer busy={busy} onCancel={onClose} submit={t('course.save')} />
    </form>
  )
}
