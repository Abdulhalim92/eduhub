/* Оценка сдачи (BR-047, BR-057): онлайн-сдача — оценка по шкале центра (5 — кнопками, 100 — числом) после сдачи;
   отметка преподавателя — «Сдал» / «Не сдал». Комментарий увидят ученик и родитель. Файлы сдачи открываются временной
   ссылкой сервера в новой вкладке. Шкала неизвестна (задание без занятия) — поле числом, границы проверяет сервер. */
import { ExternalLink, Paperclip } from 'lucide-react'
import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { ChoiceCard } from '@/global/components/ChoiceCard'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { StatusBadge } from '@/global/components/StatusBadge'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { useDates } from '@/lib/dates'
import { submitForm } from '@/lib/submit-form'
import { cn } from '@/lib/utils'
import { useHomeworkFileUrlMutation, useReviewSubmissionMutation } from '../../api/teacherApi'
import type { HomeworkSubmission, TeacherHomework } from '../../api/types'
import { fileKind } from '@/pages/learner/homework/lib'
import { useFileSize } from '@/pages/student/homework/useFileSize'
import { canReview, SUB_TONE } from '../../lib/homework'
import { resultText } from './result'

const SUBMIT = { grade: ['save', 'update'], mark: ['saveMark', 'updateMark'] } as const

type Props = { homework: TeacherHomework; submission: HomeworkSubmission; scale: number | null; onClose: () => void }

export function ReviewDialog({ homework, submission: s, scale, onClose }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  const size = useFileSize()
  const online = homework.mode === 'online'
  const [grade, setGrade] = useState(s.grade !== null && (!scale || s.gradeScale === scale) ? String(s.grade) : '')
  const [passed, setPassed] = useState<boolean | null>(s.passed)
  const [comment, setComment] = useState(s.comment)
  const [errors, setErrors] = useState<Record<string, string>>({})
  const [review, { isLoading }] = useReviewSubmissionMutation()
  const [fileUrl, fileState] = useHomeworkFileUrlMutation()
  const allowed = canReview(homework.mode, s)

  const openFile = async (fid: number) => {
    // окно открываем сразу по нажатию: иначе браузер заблокирует его как всплывающее после ожидания ответа
    const win = window.open('', '_blank')
    try {
      const { url } = await fileUrl({ hid: homework.id, fid }).unwrap()
      if (win) {
        win.opener = null
        win.location.href = url
      } else window.location.assign(url)
    } catch (e) {
      win?.close()
      toast.error(errorMessage(e, t('teacher.homework.review.fileError')))
    }
  }

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    setErrors({})
    let body: { grade?: number; passed?: boolean; comment: string }
    if (online) {
      const n = Number(grade)
      if (grade === '' || !Number.isInteger(n) || n < 0 || (scale !== null && n > scale)) {
        setErrors({ grade: scale ? t('teacher.homework.review.gradeRange', { scale }) : t('teacher.homework.review.gradeInvalid') })
        return
      }
      body = { grade: n, comment: comment.trim() }
    } else {
      if (passed === null) {
        setErrors({ passed: t('teacher.homework.review.pickPassed') })
        return
      }
      body = { passed, comment: comment.trim() }
    }
    const ok = await submitForm(
      () => review({ hid: homework.id, studentId: s.studentId, ...body }).unwrap(),
      err => {
        if (!isApiError(err) || Object.keys(err.fields).length === 0) return false
        setErrors(Object.fromEntries(Object.keys(err.fields).map(k => [k, err.message])))
        return true
      },
      t('common.saveError'),
    )
    if (ok) {
      toast.success(online ? t('teacher.homework.review.saved') : t('teacher.homework.review.markSaved'))
      onClose()
    }
  }

  return (
    <FormDialog open busy={isLoading} onClose={onClose} title={s.studentName} text={homework.title}>
      <div className="flex flex-col gap-4">
        <div className="flex flex-wrap items-center gap-2 text-[11px] text-slate-500">
          <StatusBadge tone={SUB_TONE[s.status]}>{t(`teacher.homework.status.${s.status}`)}</StatusBadge>
          {s.submittedAt && <span>{t('teacher.homework.review.submittedAt', { date: dates.dateTime(s.submittedAt) })}</span>}
          {s.reviewedAt && resultText(t, s) && <span>{t('teacher.homework.review.current', { result: resultText(t, s) })}</span>}
        </div>
        {online &&
          (s.status === 'not_submitted' ? (
            <p className="rounded-xl bg-slate-50 px-3 py-2 text-sm text-slate-600">{t('teacher.homework.review.notSubmitted')}</p>
          ) : (
            <div className="flex flex-col gap-2">
              {s.text && <p className="rounded-xl bg-slate-50 px-3 py-2 text-sm whitespace-pre-line text-heading">{s.text}</p>}
              {(s.files ?? []).map(f => {
                const name = f.name || t('homework.unnamedFile', { kind: fileKind(f.contentType) })
                return (
                  <Button
                    key={f.id}
                    type="button"
                    variant="outline"
                    className="justify-start"
                    onClick={() => openFile(f.id)}
                    disabled={fileState.isLoading}
                    aria-label={t('homework.openFile', { name })}
                  >
                    <Paperclip className="size-4 shrink-0" aria-hidden />
                    <span className="min-w-0 truncate">{name}</span>
                    <span className="shrink-0 text-xs font-normal text-slate-500">{size(f.sizeBytes)}</span>
                    <ExternalLink className="ml-auto size-3.5 shrink-0 text-slate-400" aria-hidden />
                  </Button>
                )
              })}
            </div>
          ))}
        {allowed && (
          <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
            {online ? (
              scale === 5 ? (
                <div className="flex flex-col gap-1.5">
                  <span className="text-[11px] font-semibold text-slate-600">{t('teacher.homework.review.grade', { scale })}</span>
                  <div role="radiogroup" aria-label={t('teacher.homework.review.grade', { scale })} className="grid grid-cols-6 gap-2">
                    {[0, 1, 2, 3, 4, 5].map(n => (
                      <button
                        key={n}
                        type="button"
                        role="radio"
                        aria-checked={grade === String(n)}
                        onClick={() => setGrade(String(n))}
                        className={cn(
                          'h-11 rounded-xl border text-sm font-bold transition',
                          grade === String(n) ? 'border-brand bg-brand text-white' : 'border-slate-200 text-heading hover:border-brand/50',
                        )}
                      >
                        {n}
                      </button>
                    ))}
                  </div>
                  {errors.grade && <p className="text-xs text-rose-600">{errors.grade}</p>}
                </div>
              ) : (
                <Field label={scale ? t('teacher.homework.review.grade', { scale }) : t('teacher.homework.review.gradeNoScale')} htmlFor="hw-grade" required error={errors.grade}>
                  <input {...fieldAria('hw-grade', errors.grade)} type="number" inputMode="numeric" min={0} max={scale ?? undefined} step={1} value={grade} onChange={e => setGrade(e.target.value)} className={inputClass(errors.grade)} />
                </Field>
              )
            ) : (
              <div className="flex flex-col gap-1.5">
                <div role="radiogroup" aria-label={t('teacher.homework.review.markLabel')} className="grid grid-cols-2 gap-2">
                  <ChoiceCard checked={passed === true} onSelect={() => setPassed(true)} title={t('teacher.homework.passed')} />
                  <ChoiceCard checked={passed === false} onSelect={() => setPassed(false)} title={t('teacher.homework.failed')} />
                </div>
                {errors.passed && <p className="text-xs text-rose-600">{errors.passed}</p>}
              </div>
            )}
            <Field label={t('teacher.homework.review.comment')} htmlFor="hw-comment" optional hint={t('teacher.homework.review.commentHint')} error={errors.comment}>
              <textarea {...fieldAria('hw-comment', errors.comment, true)} value={comment} onChange={e => setComment(e.target.value)} rows={3} maxLength={2000} className={`${inputClass(errors.comment)} h-auto py-2`} />
            </Field>
            <FormFooter busy={isLoading} onCancel={onClose} submit={t(`teacher.homework.review.${SUBMIT[online ? 'grade' : 'mark'][s.reviewedAt ? 1 : 0]}`)} />
          </form>
        )}
      </div>
    </FormDialog>
  )
}
