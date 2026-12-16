/* «Журнал аудита» (PLT-AUD-010, PLT-AUD-020): критичные действия на платформе. Записи нельзя изменить или удалить (BR-010). */
import { ShieldCheck } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { Button } from '@/components/ui/button'
import { formatNumber } from '@/lib/format'
import { useVerifyAuditMutation } from './api/auditApi'
import { Filters } from './Filters'
import { Table } from './Table'
import { useAuditFilters } from './use-audit-filters'

export function Audit() {
  const { t } = useTranslation()
  const filters = useAuditFilters()
  const [verify, { isLoading }] = useVerifyAuditMutation()
  const check = async () => {
    try {
      const r = await verify().unwrap()
      if (r.ok) toast.success(t('audit.verifyOk', { value: formatNumber(r.checked) }))
      else toast.error(t('audit.verifyBroken', { id: r.brokenId ?? '—', value: formatNumber(r.checked) }), { duration: 15000 })
    } catch (e) {
      toast.error(errorMessage(e, t('common.loadError')))
    }
  }
  return (
    <Page
      title={t('audit.title')}
      subtitle={t('audit.subtitle')}
      actions={
        <Button variant="outline" size="lg" onClick={check} disabled={isLoading}>
          <ShieldCheck aria-hidden />
          {isLoading ? t('audit.verifying') : t('audit.verify')}
        </Button>
      }
    >
      <Panel className="flex min-h-96 flex-col overflow-hidden">
        <Filters filters={filters} />
        <Table filters={filters} />
      </Panel>
    </Page>
  )
}
