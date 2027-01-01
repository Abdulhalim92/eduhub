/* Звёзды оценки 1–5 только для чтения: закрашено stars из 5, для экранного диктора — текст «Оценка: 4 из 5». */
import { Star } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { cn } from '@/lib/utils'

export function Stars({ stars, className }: { stars: number; className?: string }) {
  const { t } = useTranslation()
  return (
    <span role="img" aria-label={t('ratings.value', { n: stars })} className={cn('inline-flex items-center gap-0.5', className)}>
      {[1, 2, 3, 4, 5].map(n => (
        <Star key={n} className={cn('size-4', n <= stars ? 'fill-amber-400 text-amber-400' : 'text-slate-300')} aria-hidden />
      ))}
    </span>
  )
}
