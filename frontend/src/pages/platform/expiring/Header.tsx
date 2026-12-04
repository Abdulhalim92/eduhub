/* «Напомнить всем» — тем центрам окна, кому напоминание ещё не отправлено. */
import { Bell } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { useRemindCentersMutation } from './api/expiringApi'
import { useExpiringList, type ExpiringFilters } from './use-expiring-filters'

export function Header({ filters }: { filters: ExpiringFilters }) {
  const { t } = useTranslation()
  const data = useExpiringList(filters).query.data
  const [remindCenters, { isLoading: reminding }] = useRemindCentersMutation()

  const remindAll = () => {
    const ids = (data?.items ?? []).filter(c => !c.reminded).map(c => c.id)
    if (!ids.length) return void toast(t('expiring.remindAllNone'))
    remindCenters(ids)
      .unwrap()
      .then(count => toast.success(t('expiring.remindAllDone', { count })), e => toast.error(errorMessage(e, t('common.saveError'))))
  }

  return (
    <Button size="lg" onClick={remindAll} disabled={!data || reminding}>
      <Bell aria-hidden />
      {t('expiring.remindAll')}
    </Button>
  )
}
