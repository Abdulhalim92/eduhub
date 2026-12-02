/* Действия с центром, общие для реестра, истекающих подписок, риска оттока (и следующих экранов платформы):
   пункты меню строки, кнопка «Войти» и все окна, которые они открывают. Экран берёт нужные пункты и ставит {ui} в разметку.
   Пункты, недоступные заблокированному центру (BR-012), возвращают null — экран их отфильтровывает. */
import { ArrowLeftRight, Ban, CircleCheck, CirclePlus, LogIn, MessageSquarePlus, SlidersHorizontal, Users, Wallet } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import type { CenterDto } from '@/features/centers/api/types'
import type { RowAction } from '@/components/RowActions'
import { Button } from '@/components/ui/button'
import { AdminAccessDialog } from '@/features/access/AdminAccessDialog'
import { CenterStatusDialog } from '@/features/centers/CenterStatusDialog'
import { PaymentConfirmDialog } from '@/features/billing/PaymentConfirmDialog'
import { useFinanceUi } from '@/features/finance/use-finance-ui'
import { ModulesSheet } from '@/features/modules/ModulesSheet'
import { PlanChangeDialog, type PlanChangePreset } from '@/features/plan-change/PlanChangeDialog'
import { SmsAccrueDialog } from '@/features/sms/SmsAccrueDialog'
import { useEnterSupportNav } from '@/features/support/use-enter-support'
import { formatMoney, formatNumber } from '@/lib/format'

export function useCenterActions() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const finance = useFinanceUi()
  const support = useEnterSupportNav()
  const [smsCenter, setSmsCenter] = useState<CenterDto | null>(null)
  const [plan, setPlan] = useState<{ id: number; preset?: PlanChangePreset } | null>(null)
  const [modulesCenter, setModulesCenter] = useState<CenterDto | null>(null)
  const [accessCenter, setAccessCenter] = useState<CenterDto | null>(null)
  const [payInvoiceId, setPayInvoiceId] = useState<string | null>(null)
  const [statusCenter, setStatusCenter] = useState<CenterDto | null>(null)
  const blocked = (c: CenterDto) => c.status === 'blocked'

  /** Пункты меню строки; null — пункт не показывается (центр заблокирован). */
  const item = {
    finance: (c: CenterDto): RowAction => ({
      label: t('finance.menu.finance'),
      hint: t('finance.menu.financeHint', { balance: formatMoney(c.balance), limit: formatMoney(c.overdraftLimit) }),
      icon: Wallet,
      onSelect: () => finance.openFinance(c.id),
    }),
    topUp: (c: CenterDto): RowAction => ({ label: t('finance.menu.topUp'), hint: t('finance.menu.topUpHint'), icon: CirclePlus, onSelect: () => finance.openTopUp(c) }),
    sms: (c: CenterDto): RowAction | null =>
      blocked(c)
        ? null
        : {
            label: t('smsAccrue.menu'),
            hint: c.smsBalance ? t('smsAccrue.menuHint', { value: t('common.count.pcs', { value: formatNumber(c.smsBalance) }) }) : t('smsAccrue.menuHintNone'),
            icon: MessageSquarePlus,
            onSelect: () => setSmsCenter(c),
          },
    planChange: (c: CenterDto): RowAction | null =>
      blocked(c) ? null : { label: t('planChange.menu'), hint: t('planChange.menuHint', { plan: c.plan }), icon: ArrowLeftRight, onSelect: () => setPlan({ id: c.id }) },
    modules: (c: CenterDto): RowAction => ({ label: t('modules.menu'), hint: t('modules.menuHint'), icon: SlidersHorizontal, onSelect: () => setModulesCenter(c) }),
    /** Состав центра: группы, ученики, сотрудники (PLT-CTR-060). */
    people: (c: CenterDto): RowAction => ({ label: t('people.menu'), hint: t('people.menuHint'), icon: Users, onSelect: () => navigate(`/platform/centers/${c.id}/people`) }),
    /** Заблокировать / разблокировать (с причиной, BR-012). */
    status: (c: CenterDto): RowAction =>
      blocked(c)
        ? { label: t('centerStatus.unblockMenu'), hint: t('centerStatus.unblockHint'), icon: CircleCheck, onSelect: () => setStatusCenter(c) }
        : { label: t('centerStatus.blockMenu'), hint: t('centerStatus.blockHint'), icon: Ban, onSelect: () => setStatusCenter(c) },
    enter: (c: CenterDto): RowAction | null =>
      blocked(c) ? null : { label: t('support.enterFull'), hint: t('support.enterMenuHint'), icon: LogIn, onSelect: () => support.enter(c) },
  }

  /** Главная кнопка «Войти» (режим поддержки); у заблокированного центра её нет. */
  const enterButton = (c: CenterDto) =>
    blocked(c) ? null : (
      <Button size="sm" onClick={() => support.enter(c)} aria-label={t('support.enterHint', { name: c.name })} title={t('support.enterHint', { name: c.name })}>
        {t('support.enter')}
      </Button>
    )

  const ui = (
    <>
      {finance.ui}
      {support.ui}
      <SmsAccrueDialog center={smsCenter} onClose={() => setSmsCenter(null)} />
      <PlanChangeDialog centerId={plan?.id ?? null} preset={plan?.preset} onClose={() => setPlan(null)} />
      <ModulesSheet
        center={modulesCenter}
        onClose={() => setModulesCenter(null)}
        onEnter={c => support.enter(c)}
        onAdminAccess={c => {
          setModulesCenter(null)
          setAccessCenter(c)
        }}
        onChangePlan={c => {
          setModulesCenter(null)
          setPlan({ id: c.id })
        }}
      />
      <AdminAccessDialog center={accessCenter} onClose={() => setAccessCenter(null)} />
      <PaymentConfirmDialog invoiceId={payInvoiceId} onClose={() => setPayInvoiceId(null)} />
      <CenterStatusDialog center={statusCenter} onClose={() => setStatusCenter(null)} />
    </>
  )

  return {
    item,
    enterButton,
    confirmPayment: setPayInvoiceId,
    openPlanChange: (centerId: number, preset?: PlanChangePreset) => setPlan({ id: centerId, preset }),
    enter: (c: CenterDto) => support.enter(c),
    openModules: setModulesCenter,
    ui,
  }
}

/** Убрать недоступные (null) пункты. */
export const compact = (items: (RowAction | null)[]): RowAction[] => items.filter((a): a is RowAction => a !== null)
