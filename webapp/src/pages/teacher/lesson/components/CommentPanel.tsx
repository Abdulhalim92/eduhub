/* Комментарий к ученику в журнале (LRN-TCH-020, BR-063): теги «Что получилось» и «Что мешало», свой текст до 500 знаков.
   Подсказки объясняют последствия сохранения: родитель получит уведомление, новое замечание — сигнал центру.
   Решение об отправке принимает сервер; клиент лишь ограничивает длину и показывает счётчик. */
import { useTranslation } from 'react-i18next'
import { inputClass } from '@/global/components/form-styles'
import { cn } from '@/lib/utils'
import { COMMENT_MAX, commentLength, parseTags, TAGS, toggleTag } from '../../lib/journal'

type Props = {
  id: string
  tags: string
  comment: string
  onChange: (patch: { tags?: string; comment?: string }) => void
}

export function CommentPanel({ id, tags, comment, onChange }: Props) {
  const { t } = useTranslation()
  const selected = parseTags(tags)
  const length = commentLength(comment)
  const tooLong = length > COMMENT_MAX
  const hasRemark = TAGS.some(tag => tag.warning && selected.includes(tag.value))
  const hasComment = selected.length > 0 || comment.trim() !== ''

  const group = (warning: boolean) => (
    <div className="flex flex-wrap gap-1.5">
      {TAGS.filter(tag => tag.warning === warning).map(tag => {
        const on = selected.includes(tag.value)
        return (
          <button
            key={tag.value}
            type="button"
            aria-pressed={on}
            onClick={() => onChange({ tags: toggleTag(tags, tag.value) })}
            className={cn(
              'min-h-8 rounded-full border px-3 text-[11px] font-medium transition',
              on ? (warning ? 'border-rose-300 bg-rose-100 text-rose-700' : 'border-emerald-300 bg-emerald-100 text-emerald-800') : 'border-slate-200 bg-white text-slate-600 hover:bg-slate-50',
            )}
          >
            {t(`teacher.tags.${tag.key}`)}
          </button>
        )
      })}
    </div>
  )

  return (
    <div className="mt-2 flex flex-col gap-3 rounded-xl border border-slate-200 bg-slate-50/60 p-3">
      <div className="flex flex-col gap-1.5">
        <span className="text-[11px] font-semibold text-emerald-700">{t('teacher.lesson.commentWorked')}</span>
        {group(false)}
      </div>
      <div className="flex flex-col gap-1.5">
        <span className="text-[11px] font-semibold text-rose-700">{t('teacher.lesson.commentHindered')}</span>
        {group(true)}
      </div>
      <label className="flex flex-col gap-1 text-[11px] font-semibold text-slate-600" htmlFor={`${id}-comment`}>
        {t('teacher.lesson.commentText')}
        <textarea
          id={`${id}-comment`}
          rows={3}
          value={comment}
          aria-invalid={tooLong || undefined}
          aria-describedby={`${id}-comment-count`}
          placeholder={t('teacher.lesson.commentPlaceholder')}
          onChange={e => onChange({ comment: e.target.value })}
          className={cn(inputClass(tooLong), 'min-h-20 resize-y py-2 font-normal')}
        />
        <span id={`${id}-comment-count`} className={cn('self-end font-normal tabular-nums', tooLong ? 'text-rose-600' : 'text-slate-400')}>
          {t('teacher.lesson.commentCount', { count: length, max: COMMENT_MAX })}
        </span>
      </label>
      {hasComment && (
        <div className="flex flex-col gap-1 text-[11px] text-slate-500">
          <span>{t('teacher.lesson.commentParentHint')}</span>
          {hasRemark && <span className="text-rose-700">{t('teacher.lesson.commentRemarkHint')}</span>}
        </div>
      )}
    </div>
  )
}
