/* Ежемесячная оценка занятий (LRN-PRN-040): 1–5 звёзд и комментарий. Сервер принимает одну оценку за месяц (повтор — CONFLICT);
   списка отправленных оценок у ученика нет, поэтому отправку за месяц помним на устройстве и карточку больше не показываем. */
import { Star } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { Panel } from '@/global/components/Panel'
import { isoDay, today } from '@/lib/dates'
import { getSession } from '@/lib/session'
import { cn } from '@/lib/utils'
import { useSendNpsMutation } from '../../api/studentApi'

const MAX_COMMENT = 500

const storageKey = () => {
  const s = getSession()
  return `liniya.nps.${s?.centerId ?? 0}.${s?.studentId ?? s?.login ?? ''}.${isoDay(today()).slice(0, 7)}`
}

const wasSent = () => {
  try {
    return localStorage.getItem(storageKey()) === '1'
  } catch {
    return false
  }
}

const markSent = () => {
  try {
    localStorage.setItem(storageKey(), '1')
  } catch {
    /* без хранилища карточка покажется снова, сервер ответит CONFLICT */
  }
}

export function NpsCard() {
  const { t } = useTranslation()
  const [hidden, setHidden] = useState(wasSent)
  const [stars, setStars] = useState(0)
  const [comment, setComment] = useState('')
  const [starsError, setStarsError] = useState('')
  const [send, sending] = useSendNpsMutation()

  if (hidden) return null

  const submit = async (e: React.FormEvent) => {
    e.preventDefault()
    if (stars < 1) {
      setStarsError(t('student.nps.pickStars'))
      return
    }
    try {
      await send({ kind: 'monthly', stars, comment: comment.trim() }).unwrap()
      markSent()
      setHidden(true)
      toast.success(t('student.nps.thanks'))
    } catch (err) {
      if (isApiError(err) && err.code === 'CONFLICT') {
        // оценка за месяц уже есть (например, с другого устройства)
        markSent()
        setHidden(true)
        toast.info(err.message)
        return
      }
      if (isApiError(err) && err.fields.stars) setStarsError(err.fields.stars)
      else toast.error(errorMessage(err, t('common.saveError')))
    }
  }

  return (
    <Panel className="p-5">
      <h2 className="text-sm font-bold text-heading">{t('student.nps.title')}</h2>
      <p className="mt-1 text-xs text-slate-500">{t('student.nps.text')}</p>
      <form onSubmit={submit} className="mt-4 flex flex-col gap-4" noValidate>
        <div>
          <div role="radiogroup" aria-label={t('student.nps.stars')} aria-describedby={starsError ? 'nps-stars-error' : undefined} className="flex gap-1">
            {[1, 2, 3, 4, 5].map(n => (
              <button
                key={n}
                type="button"
                role="radio"
                aria-checked={stars === n}
                aria-label={t('student.nps.star', { n })}
                onClick={() => {
                  setStars(n)
                  setStarsError('')
                }}
                className="flex size-11 items-center justify-center rounded-xl transition hover:bg-amber-50"
              >
                <Star className={cn('size-7', n <= stars ? 'fill-amber-400 text-amber-400' : 'text-slate-300')} aria-hidden />
              </button>
            ))}
          </div>
          {starsError && (
            <p id="nps-stars-error" role="alert" className="mt-1 text-[11px] text-rose-600">
              {starsError}
            </p>
          )}
        </div>
        <Field label={t('student.nps.comment')} htmlFor="nps-comment" optional>
          <textarea
            {...fieldAria('nps-comment')}
            value={comment}
            maxLength={MAX_COMMENT}
            rows={2}
            placeholder={t('student.nps.commentPlaceholder')}
            onChange={e => setComment(e.target.value)}
            className={cn(inputClass(), 'resize-none text-sm')}
          />
        </Field>
        <Button type="submit" size="lg" className="w-full sm:w-auto sm:self-start" disabled={sending.isLoading}>
          {sending.isLoading ? t('common.saving') : t('student.nps.submit')}
        </Button>
      </form>
    </Panel>
  )
}
