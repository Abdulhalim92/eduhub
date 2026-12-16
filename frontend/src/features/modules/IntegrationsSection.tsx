/* Интеграции центра в панели «Настройка модулей»: SMS, Telegram, push-уведомления, эквайринг — включить или выключить.
   Переключение сохраняется сразу; для заблокированного центра — только просмотр (BR-012). */
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { QueryError } from '@/global/components/QueryError'
import { cn } from '@/lib/utils'
import { INTEGRATION_KINDS, useGetIntegrationsQuery, useSetIntegrationMutation, type IntegrationKind } from './api/integrationsApi'

const sectionTitle = 'text-[11px] font-bold tracking-wider text-slate-400 uppercase'

export function IntegrationsSection({ centerId, readOnly }: { centerId: number; readOnly: boolean }) {
  const { t } = useTranslation()
  const { data, error, refetch } = useGetIntegrationsQuery(centerId)
  const [setIntegration, { isLoading, originalArgs }] = useSetIntegrationMutation()

  const toggle = async (kind: IntegrationKind, enabled: boolean) => {
    try {
      await setIntegration({ centerId, kind, enabled }).unwrap()
      toast.success(t(enabled ? 'modules.integrations.enabled' : 'modules.integrations.disabled', { name: t(`modules.integrations.names.${kind}`) }))
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  return (
    <section aria-labelledby="mod-integrations" className="flex flex-col gap-3 border-t border-slate-100 pt-4">
      <h3 id="mod-integrations" className={sectionTitle}>
        {t('modules.integrations.title')}
      </h3>
      {error && !data ? (
        <QueryError error={error} onRetry={() => refetch()} />
      ) : (
        <ul className="flex flex-col gap-3 text-xs">
          {INTEGRATION_KINDS.map(k => {
            const on = data?.[k] ?? false
            const busy = isLoading && originalArgs?.kind === k
            return (
              <li key={k} className="flex items-center justify-between gap-3">
                <span className="min-w-0">
                  <span className="block font-medium text-slate-800">{t(`modules.integrations.names.${k}`)}</span>
                  <span className="block text-[11px] text-slate-500">{t(`modules.integrations.hints.${k}`)}</span>
                </span>
                {data ? (
                  <button
                    type="button"
                    role="switch"
                    aria-checked={on}
                    aria-label={t(`modules.integrations.names.${k}`)}
                    disabled={readOnly || isLoading}
                    onClick={() => toggle(k, !on)}
                    className={cn(
                      'relative inline-flex h-5 w-9 shrink-0 items-center rounded-full transition disabled:cursor-not-allowed disabled:opacity-50',
                      on ? 'bg-brand' : 'bg-slate-300',
                      busy && 'animate-pulse',
                    )}
                  >
                    <span className={cn('inline-block size-4 rounded-full bg-white shadow transition', on ? 'translate-x-4.5' : 'translate-x-0.5')} />
                  </button>
                ) : (
                  <span className="h-5 w-9 animate-pulse rounded-full bg-slate-100" />
                )}
              </li>
            )
          })}
        </ul>
      )}
      <p className="text-[11px] text-slate-500">{t('modules.integrations.note')}</p>
    </section>
  )
}
