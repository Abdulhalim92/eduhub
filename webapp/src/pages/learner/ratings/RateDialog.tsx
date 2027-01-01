/* Оценка занятия, курса или центра (LRN-PRN-040, BR-051): 1–5 звёзд и комментарий до 1000 знаков. Оценка ставится один раз
   и потом не меняется — об этом сказано в диалоге. Повтор сервер отклоняет «Вы уже оценили» (409): показываем тост, список
   оценок обновляется (тег), диалог закрывается. Ошибки полей (stars, comment) — под полями. */
import { Star } from 'lucide-react'
import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { cn } from '@/lib/utils'
import { COMMENT_MAX, type RateAction, type RateTarget } from './types'

export function RateDialog({ target, action, onClose }: { target: RateTarget; action: RateAction; onClose: () => void }) {
  const { t } = useTranslation()
  const [stars, setStars] = useState(0)
  const [comment, setComment] = useState('')
  const [errors, setErrors] = useState<{ stars?: string; comment?: string }>({})

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    const next: typeof errors = {}
    if (stars < 1) next.stars = t('ratings.pickStars')
    if ([...comment.trim()].length > COMMENT_MAX) next.comment = t('ratings.commentLong', { max: COMMENT_MAX })
    setErrors(next)
    if (next.stars || next.comment) return
    try {
      await action.rate({ objectKind: target.kind, objectId: target.id, stars, comment: comment.trim() })
      toast.success(t('ratings.sent'))
      onClose()
    } catch (err) {
      if (isApiError(err) && err.code === 'VALIDATION' && (err.fields.stars || err.fields.comment)) {
        setErrors({ stars: err.fields.stars, comment: err.fields.comment })
        return
      }
      toast.error(errorMessage(err, t('ratings.error')))
      if (isApiError(err) && err.code === 'CONFLICT') onClose()
    }
  }

  return (
    <FormDialog open busy={action.busy} onClose={onClose} title={t(`ratings.title.${target.kind}`)} text={target.title}>
      <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
        <Field label={t('ratings.stars')} required error={errors.stars}>
          <div role="radiogroup" aria-label={t('ratings.stars')} className="flex gap-1">
            {[1, 2, 3, 4, 5].map(n => (
              <button
                key={n}
                type="button"
                role="radio"
                aria-checked={stars === n}
                aria-label={t('ratings.value', { n })}
                onClick={() => setStars(n)}
                className="flex size-11 items-center justify-center rounded-xl transition hover:bg-slate-50"
              >
                <Star className={cn('size-7', n <= stars ? 'fill-amber-400 text-amber-400' : 'text-slate-300')} aria-hidden />
              </button>
            ))}
          </div>
        </Field>
        <Field label={t('ratings.comment')} htmlFor="rate-comment" optional error={errors.comment} hint={t('ratings.commentHint', { n: [...comment].length, max: COMMENT_MAX })}>
          <textarea
            {...fieldAria('rate-comment', errors.comment, true)}
            value={comment}
            onChange={e => setComment(e.target.value)}
            rows={3}
            maxLength={COMMENT_MAX}
            className={cn(inputClass(errors.comment), 'resize-y')}
          />
        </Field>
        <p className="rounded-xl bg-slate-50 px-3 py-2 text-[11px] text-slate-600">{t('ratings.once')}</p>
        <FormFooter busy={action.busy} onCancel={onClose} submit={t('ratings.submit')} busyLabel={t('ratings.sending')} />
      </form>
    </FormDialog>
  )
}
