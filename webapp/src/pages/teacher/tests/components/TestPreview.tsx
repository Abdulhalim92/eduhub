/* «Как увидит ученик»: вопросы теста без отметки верных ответов, выбор варианта или ввод ответа и проверка на месте, без
   отправки на сервер (попытка ученика одна, BR-048, — предпросмотр её не тратит). Проверка повторяет правила сервера:
   lib/testCheck. */
import { Check, X } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import { inputClass } from '@/global/components/form-styles'
import { cn } from '@/lib/utils'
import type { Question } from '../../api/types'
import { isRight, type Answer } from '../../lib/testCheck'

export function TestPreview({ questions }: { questions: Question[] }) {
  const { t } = useTranslation()
  const [answers, setAnswers] = useState<Answer[]>(() => questions.map(() => undefined))
  const [checked, setChecked] = useState(false)
  const set = (i: number, a: Answer) => {
    setChecked(false)
    setAnswers(prev => prev.map((x, j) => (j === i ? a : x)))
  }
  const right = answers.filter((a, i) => isRight(questions[i], a)).length

  return (
    <div className="flex flex-col gap-3">
      <p className="text-xs text-slate-500">{t('teacher.tests.preview.hint')}</p>
      <ol className="flex flex-col gap-3">
        {questions.map((q, i) => (
          <li key={i}>
            <Panel className={cn('p-4 sm:p-5', checked && (isRight(q, answers[i]) ? 'border-emerald-300' : 'border-rose-300'))}>
              <div className="flex items-start justify-between gap-2">
                <h3 className="text-sm font-semibold text-heading">
                  {i + 1}. {q.text}
                </h3>
                {checked &&
                  (isRight(q, answers[i]) ? (
                    <Check className="size-5 shrink-0 text-emerald-600" aria-label={t('teacher.tests.preview.right')} />
                  ) : (
                    <X className="size-5 shrink-0 text-rose-600" aria-label={t('teacher.tests.preview.wrong')} />
                  ))}
              </div>
              {q.type === 'multi' && <p className="mt-1 text-[11px] text-slate-500">{t('teacher.tests.preview.multi')}</p>}
              {q.type === 'short' ? (
                <input
                  className={cn(inputClass(), 'mt-3')}
                  aria-label={t('teacher.tests.preview.answer', { n: i + 1 })}
                  value={typeof answers[i] === 'string' ? (answers[i] as string) : ''}
                  onChange={e => set(i, e.target.value)}
                />
              ) : (
                <fieldset className="mt-3 flex flex-col gap-1.5">
                  <legend className="sr-only">{q.text}</legend>
                  {(q.options ?? []).map((o, k) => {
                    const multi = q.type === 'multi'
                    const cur = answers[i]
                    const on = multi ? Array.isArray(cur) && cur.includes(k) : cur === k
                    return (
                      <label key={k} className={cn('flex cursor-pointer items-center gap-2.5 rounded-lg border px-3 py-2 text-sm', on ? 'border-brand bg-brand-subtle' : 'border-slate-200')}>
                        <input
                          type={multi ? 'checkbox' : 'radio'}
                          name={`preview-${i}`}
                          checked={on}
                          onChange={() => {
                            if (!multi) return set(i, k)
                            const arr = Array.isArray(cur) ? cur : []
                            set(i, arr.includes(k) ? arr.filter(x => x !== k) : [...arr, k])
                          }}
                          className="size-4 accent-brand"
                        />
                        {o}
                      </label>
                    )
                  })}
                </fieldset>
              )}
            </Panel>
          </li>
        ))}
      </ol>
      <Panel className="flex flex-wrap items-center justify-between gap-3 p-4">
        <span className="text-sm font-semibold text-heading" aria-live="polite">
          {checked ? t('teacher.tests.preview.score', { right, total: questions.length, pct: questions.length ? Math.round((right / questions.length) * 100) : 0 }) : t('teacher.tests.preview.notChecked')}
        </span>
        <div className="flex gap-2">
          <Button
            variant="outline"
            onClick={() => {
              setAnswers(questions.map(() => undefined))
              setChecked(false)
            }}
          >
            {t('teacher.tests.preview.reset')}
          </Button>
          <Button onClick={() => setChecked(true)}>{t('teacher.tests.preview.check')}</Button>
        </div>
      </Panel>
    </div>
  )
}
