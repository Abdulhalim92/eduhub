/* Ячейки «Риска оттока»: одно и то же содержимое в таблице и в карточке. Оценку и уровень риска считает сервер (riskScore, riskLevel). */
import { useTranslation } from 'react-i18next'
import { ProgressBar } from '@/components/ProgressBar'
import { StatusBadge, type BadgeTone } from '@/components/StatusBadge'
import type { CenterDto, RiskLevel } from '@/features/centers/api/types'
import { expiryLabel } from '@/features/centers/expiry-label'
import { useLoginLabel } from '@/features/centers/use-login-label'
import { cn } from '@/lib/utils'

const RISK_TONE: Record<RiskLevel, { badge: BadgeTone; bar: string; text: string }> = {
  high: { badge: 'rose', bar: 'bg-rose-500', text: 'text-rose-600' },
  medium: { badge: 'amber', bar: 'bg-amber-500', text: 'text-amber-600' },
  low: { badge: 'slate', bar: 'bg-slate-400', text: 'text-slate-500' },
}

export function Reasons({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  const r: string[] = [t('churn.reasons.days', { count: c.loginDays })]
  if (c.lessons7d === 0) r.push(t('churn.reasons.noLessons'))
  else if (c.lessons7d < 5) r.push(t('churn.reasons.fewLessons'))
  if (c.isExpiring && c.expiresIn !== null) r.push(t('churn.reasons.expiring', { when: expiryLabel(t, c.expiresIn) }))
  return <div className="mt-1 text-[11px] text-amber-700">{r.join(' · ')}</div>
}

export function CenterInfo({ c }: { c: CenterDto }) {
  return (
    <>
      <div className="font-semibold text-heading">{c.name}</div>
      <div className="text-[11px] text-slate-400">
        {c.owner} · <span className="whitespace-nowrap">{c.phone}</span>
      </div>
      <Reasons c={c} />
    </>
  )
}

export function LastLogin({ c }: { c: CenterDto }) {
  const label = useLoginLabel()
  return <span className="inline-flex rounded-full bg-amber-50 px-2.5 py-1 text-[11px] font-medium whitespace-nowrap text-amber-700">{label(c)}</span>
}

export function RiskInfo({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  if (!c.riskLevel) return <span className="text-slate-400">—</span>
  const tone = RISK_TONE[c.riskLevel]
  return (
    <div className="w-36">
      <div className="flex items-center justify-between gap-2">
        <StatusBadge tone={tone.badge}>{t(`churn.levels.${c.riskLevel}`)}</StatusBadge>
        <span className={cn('text-[11px] font-semibold tabular-nums', tone.text)}>{t('churn.score', { score: c.riskScore ?? 0 })}</span>
      </div>
      <ProgressBar pct={c.riskScore ?? 0} barClassName={tone.bar} />
    </div>
  )
}

export function ManagerSelect({
  c,
  managers,
  disabled,
  onChange,
}: {
  c: CenterDto
  managers: string[]
  disabled: boolean
  onChange: (manager: string | null) => void
}) {
  const { t } = useTranslation()
  return (
    <div className="flex flex-col items-start gap-1.5">
      <select
        value={c.manager ?? ''}
        disabled={disabled}
        aria-label={t('churn.managerFor', { name: c.name })}
        onChange={e => onChange(e.target.value || null)}
        className={cn(
          'w-full max-w-48 cursor-pointer rounded-xl border bg-white px-3 py-2 text-xs font-medium text-slate-700 focus:border-brand focus:outline-none disabled:opacity-60',
          c.manager ? 'border-slate-200' : 'border-rose-300',
        )}
      >
        <option value="">{t('churn.noManager')}</option>
        {managers.map(m => (
          <option key={m} value={m}>
            {m}
          </option>
        ))}
        {/* менеджер, которого уже нет в справочнике, — показать, а не подменять */}
        {c.manager && !managers.includes(c.manager) && <option value={c.manager}>{c.manager}</option>}
      </select>
      {c.contacted && <StatusBadge tone="emerald">{t('churn.contactedToday')}</StatusBadge>}
    </div>
  )
}
