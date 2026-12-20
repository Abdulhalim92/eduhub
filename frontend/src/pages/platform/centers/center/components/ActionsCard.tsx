/* Действия с центром карточками: те же окна, что в меню строк других реестров (useCenterActions).
   Недоступное заблокированному центру (BR-012) показывается приглушённым с пояснением. */
import { ArrowLeftRight, Ban, CircleCheck, CirclePlus, MessageSquarePlus, SlidersHorizontal, Users, type LucideIcon } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import type { CenterDto } from '@/features/centers/api/types'
import type { useCenterActions } from '@/features/centers/use-center-actions'
import { cn } from '@/lib/utils'

type Actions = ReturnType<typeof useCenterActions>

export function ActionsCard({ c, actions }: { c: CenterDto; actions: Actions }) {
  const { t } = useTranslation()
  const blocked = c.status === 'blocked'
  const run = (key: 'topUp' | 'sms' | 'planChange' | 'modules' | 'people' | 'status') => () => actions.item[key](c)?.onSelect()
  const cards: { icon: LucideIcon; title: string; hint: string; onClick: () => void; disabled?: boolean; danger?: boolean }[] = [
    { icon: CirclePlus, title: t('centerPage.actions.topUp'), hint: t('centerPage.actions.topUpHint'), onClick: run('topUp') },
    { icon: MessageSquarePlus, title: t('centerPage.actions.sms'), hint: blocked ? t('centerPage.actions.blockedHint') : t('centerPage.actions.smsHint'), onClick: run('sms'), disabled: blocked },
    { icon: ArrowLeftRight, title: t('centerPage.actions.plan'), hint: blocked ? t('centerPage.actions.blockedHint') : t('centerPage.actions.planHint', { plan: c.plan }), onClick: run('planChange'), disabled: blocked },
    { icon: SlidersHorizontal, title: t('centerPage.actions.modules'), hint: t('centerPage.actions.modulesHint'), onClick: run('modules') },
    { icon: Users, title: t('centerPage.actions.people'), hint: t('centerPage.actions.peopleHint'), onClick: run('people') },
    blocked
      ? { icon: CircleCheck, title: t('centerPage.actions.unblock'), hint: t('centerPage.actions.unblockHint'), onClick: run('status') }
      : { icon: Ban, title: t('centerPage.actions.block'), hint: t('centerPage.actions.blockHint'), onClick: run('status'), danger: true },
  ]
  return (
    <Panel className="p-5 sm:p-6">
      <h2 className="text-sm font-bold text-heading">{t('centerPage.actions.title')}</h2>
      <div className="mt-4 grid grid-cols-1 gap-3 sm:grid-cols-2 xl:grid-cols-3">
        {cards.map(a => (
          <button
            key={a.title}
            type="button"
            onClick={a.onClick}
            disabled={a.disabled}
            className={cn(
              'flex items-center gap-3 rounded-xl border p-3.5 text-left transition disabled:cursor-not-allowed disabled:opacity-50',
              a.danger ? 'border-rose-200 hover:bg-rose-50' : 'border-slate-200 hover:border-brand/40 hover:bg-slate-50',
            )}
          >
            <span className={cn('grid size-9 shrink-0 place-items-center rounded-lg', a.danger ? 'bg-rose-50 text-rose-600' : 'bg-brand-subtle text-brand')} aria-hidden>
              <a.icon className="size-4" />
            </span>
            <span className="min-w-0">
              <span className={cn('block text-xs font-semibold', a.danger ? 'text-rose-700' : 'text-heading')}>{a.title}</span>
              <span className="block text-[11px] text-slate-500">{a.hint}</span>
            </span>
          </button>
        ))}
      </div>
    </Panel>
  )
}
