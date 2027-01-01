/* Окна правки программы курса: название модуля или урока, новый материал, подтверждение удаления. Каждое действие —
   один запрос editProgram; ошибки полей — под полем, прочие — тостом. */
import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { isApiError } from '@/api/errors'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { Select } from '@/global/components/Select'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { submitForm } from '@/lib/submit-form'
import { useEditProgramMutation } from '../../api/teacherApi'
import type { MaterialType } from '../../api/types'
import { MATERIAL_TYPES, materialProblems, nameOk, type MaterialDraft } from '../../lib/courses'

type Edit = { method: 'POST' | 'PATCH' | 'DELETE'; path: string; body?: object }

/** Отправка правки: true — успех; ошибки полей отдаются в setErrors. */
function useProgramEdit(courseId: number) {
  const { t } = useTranslation()
  const [edit, { isLoading }] = useEditProgramMutation()
  const run = (e: Edit, setErrors?: (f: Record<string, string>) => void) =>
    submitForm(
      () => edit({ id: courseId, ...e }).unwrap(),
      err => {
        if (!setErrors || !isApiError(err) || Object.keys(err.fields).length === 0) return false
        setErrors(Object.fromEntries(Object.keys(err.fields).map(k => [k, err.fields[k] || err.message])))
        return true
      },
      t('common.saveError'),
    )
  return { run, busy: isLoading }
}

type NameProps = { courseId: number; title: string; label: string; initial?: string; max: number; edit: (name: string) => Edit; done: string; onClose: () => void }

/** Название модуля или урока: добавление и переименование. */
export function NameDialog({ courseId, title, label, initial = '', max, edit, done, onClose }: NameProps) {
  const { t } = useTranslation()
  const [name, setName] = useState(initial)
  const [errors, setErrors] = useState<Record<string, string>>({})
  const { run, busy } = useProgramEdit(courseId)
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    if (!nameOk(name, max)) return setErrors({ title: t('teacher.courses.program.nameRange', { max }) })
    if (await run(edit(name.trim()), setErrors)) {
      toast.success(done)
      onClose()
    }
  }
  return (
    <FormDialog open busy={busy} onClose={onClose} title={title}>
      <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
        <Field label={label} htmlFor="program-name" required error={errors.title}>
          <input
            {...fieldAria('program-name', errors.title)}
            value={name}
            onChange={e => {
              setName(e.target.value)
              setErrors({})
            }}
            maxLength={max}
            autoFocus
            className={inputClass(errors.title)}
          />
        </Field>
        <FormFooter busy={busy} onCancel={onClose} submit={t('teacher.courses.program.save')} />
      </form>
    </FormDialog>
  )
}

/** Новый материал урока: тип и название; у теста — число вопросов. Файл не загружается: у материала только структура. */
export function MaterialDialog({ courseId, lessonId, onClose }: { courseId: number; lessonId: number; onClose: () => void }) {
  const { t } = useTranslation()
  const [draft, setDraft] = useState<MaterialDraft>({ type: 'plan', name: '', questions: '10' })
  const [errors, setErrors] = useState<Record<string, string>>({})
  const { run, busy } = useProgramEdit(courseId)
  const set = (patch: Partial<MaterialDraft>) => {
    setDraft(d => ({ ...d, ...patch }))
    setErrors(e => Object.fromEntries(Object.entries(e).filter(([k]) => !(k in patch))))
  }
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    const p = materialProblems(draft)
    const local: Record<string, string> = {}
    if (p.name) local.name = t('teacher.courses.program.nameRange', { max: 100 })
    if (p.questions) local.questions = t('teacher.courses.program.questionsRange')
    setErrors(local)
    if (Object.keys(local).length > 0) return
    const body = { lessonId, type: draft.type, name: draft.name.trim(), ...(draft.type === 'test' ? { questions: Number(draft.questions) } : {}) }
    if (await run({ method: 'POST', path: 'materials', body }, setErrors)) {
      toast.success(t('teacher.courses.program.materialAdded'))
      onClose()
    }
  }
  return (
    <FormDialog open busy={busy} onClose={onClose} title={t('teacher.courses.program.addMaterial')} text={t('teacher.courses.program.structureOnly')}>
      <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
        <Field label={t('teacher.courses.program.type')} htmlFor="material-type" required error={errors.type}>
          <Select id="material-type" value={draft.type} onChange={v => set({ type: v as MaterialType })} size="md">
            {MATERIAL_TYPES.map(m => (
              <option key={m} value={m}>
                {t(`teacher.courses.materialType.${m}`)}
              </option>
            ))}
          </Select>
        </Field>
        <Field label={t('teacher.courses.program.materialName')} htmlFor="material-name" required error={errors.name}>
          <input {...fieldAria('material-name', errors.name)} value={draft.name} onChange={e => set({ name: e.target.value })} maxLength={100} className={inputClass(errors.name)} />
        </Field>
        {draft.type === 'test' && (
          <Field label={t('teacher.courses.program.questions')} htmlFor="material-questions" required error={errors.questions}>
            <input
              {...fieldAria('material-questions', errors.questions)}
              type="number"
              inputMode="numeric"
              min={1}
              max={100}
              value={draft.questions}
              onChange={e => set({ questions: e.target.value })}
              className={inputClass(errors.questions)}
            />
          </Field>
        )}
        <FormFooter busy={busy} onCancel={onClose} submit={t('teacher.courses.program.add')} />
      </form>
    </FormDialog>
  )
}

type ConfirmProps = { courseId: number; title: string; text: string; edit: Edit; done: string; onClose: () => void }

/** Подтверждение удаления модуля, урока или материала. */
export function RemoveDialog({ courseId, title, text, edit, done, onClose }: ConfirmProps) {
  const { t } = useTranslation()
  const { run, busy } = useProgramEdit(courseId)
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    if (await run(edit)) {
      toast.success(done)
      onClose()
    }
  }
  return (
    <FormDialog open busy={busy} onClose={onClose} title={title} text={text}>
      <form onSubmit={submit}>
        <FormFooter busy={busy} onCancel={onClose} submit={t('teacher.courses.program.remove')} danger />
      </form>
    </FormDialog>
  )
}
