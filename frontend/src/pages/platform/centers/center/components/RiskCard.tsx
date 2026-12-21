/* Риск оттока центра: оценка 0–100 и уровень (считает сервер), ответственный менеджер и что уже сделано по удержанию. */
import { Bell, FileText, Phone, User, type LucideIcon } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import type { CenterDto, RiskLevel } from '@/features/centers/api/types'
import { cn } from '@/lib/utils'

const LEVEL_TONE: Record<RiskLevel, BadgeTone> = { high: 'rose', medium: 'amber', low: 'emerald' }
const LEVEL_TEXT: Record<RiskLevel, string> = { high: 'text-rose-600', medium: 'text-amber-600', low: 'text-emerald-600' }
const LEVEL_BAR: Record<RiskLevel, string> = { high: 'from-amber-400 to-rose-500', medium: 'from-emerald-400 to-amber-500', low: 'from-emerald-400 to-emerald-500' }

export function RiskCard({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  const level = c.riskLevel
  return (
    <Panel className="p-5 sm:p-6">
      <div className="flex items-center justify-between gap-3">
        <h2 className="text-sm font-bold text-heading">{t('centerPage.risk.title')}</h2>
        {level && <StatusBadge tone={LEVEL_TONE[level]}>{t(`centerPage.risk.level.${level}`)}</StatusBadge>}
      </div>
      {c.riskScore !== null && level ? (
        <>
          <div className="mt-3 flex items-baseline gap-1.5">
            <span className={cn('text-3xl font-extrabold tabular-nums', LEVEL_TEXT[level])}>{c.riskScore}</span>
            <span className="text-xs text-slate-400">/ 100</span>
          </div>
          <div className="mt-2 h-2 overflow-hidden rounded-full bg-slate-200" aria-hidden>
            <div className={cn('h-full rounded-full bg-linear-to-r', LEVEL_BAR[level])} style={{ width: `${Math.max(0, Math.min(100, c.riskScore))}%` }} />
          </div>
        </>
      ) : (
        <p className="mt-3 text-xs text-slate-500">{t('centerPage.risk.none')}</p>
      )}
      <dl className="mt-4 divide-y divide-slate-100 text-xs">
        <Row icon={User} label={t('centerPage.risk.manager')} value={c.manager ?? t('centerPage.risk.noManager')} warn={!c.manager} />
        <Row icon={Phone} label={t('centerPage.risk.contact')} value={c.contacted ? t('centerPage.risk.contacted') : t('centerPage.risk.notContacted')} warn={!c.contacted && c.isChurn} />
        <Row icon={Bell} label={t('centerPage.risk.reminder')} value={c.reminded ? t('centerPage.risk.reminded') : t('centerPage.risk.notReminded')} />
        <Row icon={FileText} label={t('centerPage.risk.invoice')} value={c.invoice ?? t('centerPage.risk.noInvoice')} />
      </dl>
    </Panel>
  )
}

function Row({ icon: Icon, label, value, warn }: { icon: LucideIcon; label: string; value: string; warn?: boolean }) {
  return (
    <div className="flex items-center gap-2.5 py-2.5">
      <Icon className="size-3.5 shrink-0 text-slate-400" aria-hidden />
      <dt className="flex-1 text-slate-500">{label}</dt>
      <dd className={cn('font-semibold', warn ? 'text-amber-700' : 'text-heading')}>{value}</dd>
    </div>
  )
}
