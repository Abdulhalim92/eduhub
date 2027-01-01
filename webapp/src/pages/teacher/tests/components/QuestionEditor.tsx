/* Редактор одного вопроса: тип (один вариант, несколько, короткий ответ), текст, варианты с отметкой верных или эталоны ответа. */
import { ArrowDown, ArrowUp, Plus, Trash2, X } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { Segmented } from '@/global/components/Segmented'
import { inputClass } from '@/global/components/form-styles'
import type { QuestionType } from '../../api/types'
import { changeType, type DraftQuestion, questionProblem, removeOption, toggleCorrect } from '../../lib/testDraft'

export const MAX_OPTIONS = 6

type Props = {
  q: DraftQuestion
  index: number
  count: number
  showProblems: boolean
  onChange: (q: DraftQuestion) => void
  onRemove: () => void
  onMove: (dir: -1 | 1) => void
}

export function QuestionEditor({ q, index, count, showProblems, onChange, onRemove, onMove }: Props) {
  const { t } = useTranslation()
  const problem = showProblems ? questionProblem(q) : null
  const id = `q-${q.key}`
  const iconBtn = 'rounded-lg p-1.5 text-slate-500 hover:bg-slate-100 disabled:opacity-30'

  return (
    <Panel className="flex flex-col gap-3 p-4 sm:p-5" aria-labelledby={`${id}-title`}>
      <div className="flex items-center justify-between gap-2">
        <h3 id={`${id}-title`} className="text-sm font-bold text-heading">
          {t('teacher.tests.question', { n: index + 1 })}
        </h3>
        <div className="flex items-center gap-1">
          <button type="button" className={iconBtn} disabled={index === 0} onClick={() => onMove(-1)} aria-label={t('teacher.tests.moveUp')}>
            <ArrowUp className="size-4" aria-hidden />
          </button>
          <button type="button" className={iconBtn} disabled={index === count - 1} onClick={() => onMove(1)} aria-label={t('teacher.tests.moveDown')}>
            <ArrowDown className="size-4" aria-hidden />
          </button>
          <button type="button" className={iconBtn} disabled={count === 1} onClick={onRemove} aria-label={t('teacher.tests.removeQuestion')}>
            <Trash2 className="size-4" aria-hidden />
          </button>
        </div>
      </div>
      <Segmented<QuestionType>
        label={t('teacher.tests.type')}
        value={q.type}
        options={(['single', 'multi', 'short'] as const).map(v => ({ value: v, label: t(`teacher.tests.typesShort.${v}`) }))}
        onChange={v => onChange(changeType(q, v))}
      />
      <textarea
        aria-label={t('teacher.tests.questionText')}
        aria-invalid={problem === 'text' || undefined}
        value={q.text}
        rows={2}
        maxLength={500}
        placeholder={t('teacher.tests.questionText')}
        onChange={e => onChange({ ...q, text: e.target.value })}
        className={inputClass(problem === 'text')}
      />
      {q.type === 'short' ? (
        <label className="flex flex-col gap-1.5 text-[11px] font-semibold text-slate-600">
          {t('teacher.tests.answers')}
          <input
            value={q.answers}
            maxLength={300}
            aria-invalid={problem === 'answers' || undefined}
            placeholder={t('teacher.tests.answersPlaceholder')}
            onChange={e => onChange({ ...q, answers: e.target.value })}
            className={inputClass(problem === 'answers')}
          />
          <span className="font-normal text-slate-400">{t('teacher.tests.answersHint')}</span>
        </label>
      ) : (
        <fieldset className="flex flex-col gap-2">
          <legend className="mb-1.5 text-[11px] font-semibold text-slate-600">
            {t(q.type === 'single' ? 'teacher.tests.markOne' : 'teacher.tests.markMany')}
          </legend>
          {q.options.map((o, i) => (
            <div key={i} className="flex items-center gap-2">
              <input
                type={q.type === 'single' ? 'radio' : 'checkbox'}
                name={`${id}-correct`}
                checked={q.correct.includes(i)}
                onChange={() => onChange(toggleCorrect(q, i))}
                aria-label={t('teacher.tests.correctOption', { n: i + 1 })}
                className="size-4 shrink-0 accent-brand"
              />
              <input
                value={o}
                maxLength={200}
                aria-label={t('teacher.tests.option', { n: i + 1 })}
                placeholder={t('teacher.tests.option', { n: i + 1 })}
                onChange={e => onChange({ ...q, options: q.options.map((x, j) => (j === i ? e.target.value : x)) })}
                className={inputClass(problem === 'options' && !o.trim())}
              />
              <button
                type="button"
                className={iconBtn}
                disabled={q.options.length <= 2}
                onClick={() => onChange(removeOption(q, i))}
                aria-label={t('teacher.tests.removeOption', { n: i + 1 })}
              >
                <X className="size-4" aria-hidden />
              </button>
            </div>
          ))}
          {q.options.length < MAX_OPTIONS && (
            <button
              type="button"
              onClick={() => onChange({ ...q, options: [...q.options, ''] })}
              className="inline-flex items-center gap-1 self-start text-xs font-semibold text-brand hover:underline"
            >
              <Plus className="size-3.5" aria-hidden />
              {t('teacher.tests.addOption')}
            </button>
          )}
        </fieldset>
      )}
      {problem && (
        <p role="alert" className="text-xs text-rose-600">
          {t(`teacher.tests.problem.${problem}`)}
        </p>
      )}
    </Panel>
  )
}
