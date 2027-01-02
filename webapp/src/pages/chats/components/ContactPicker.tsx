/* Новый чат: собеседники с общим центром (BR-049) — поиск по имени, фильтр по роли, по 10. Выбор открывает диалог
   (существующий или новый — решает сервер). Телефонов в списке нет. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { FilterChip, SearchInput } from '@/global/components/filters'
import { FormDialog } from '@/global/components/FormDialog'
import { Pager } from '@/global/components/Pager'
import { QueryError } from '@/global/components/QueryError'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { paginate } from '@/global/hooks/use-url-filters'
import { PAGE_SIZE } from '@/lib/pager'
import { submitForm } from '@/lib/submit-form'
import { useContactsQuery, useOpenDialogMutation } from '../api/chatApi'
import { CONTACT_ROLES, contactRoles, filterContacts, type ContactFilter } from '../lib/chat'
import { Avatar } from './Avatar'

const FILTERS: ContactFilter[] = ['all', ...CONTACT_ROLES]

/** initialRole — фильтр при открытии (из «Написать администратору» — «Сотрудники центра»). */
export function ContactPicker({ base, onClose, initialRole = 'all' }: { base: string; onClose: () => void; initialRole?: ContactFilter }) {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const q = useContactsQuery()
  const [query, setQuery] = useState('')
  const [role, setRole] = useState<ContactFilter>(initialRole)
  const [page, setPage] = useState(1)
  const [open, { isLoading, originalArgs }] = useOpenDialogMutation()
  const view = paginate(filterContacts(q.data ?? [], query, role), page, PAGE_SIZE)
  const filtered = query !== '' || role !== 'all'

  const pick = async (accountId: number) => {
    const d = await submitForm(() => open(accountId).unwrap(), () => false, t('common.saveError'))
    if (d) {
      onClose()
      // собеседник передаётся с переходом: пустой диалог сервер в списке /me/chats не отдаёт
      navigate(`${base}/${d.id}`, { state: { peer: d.peer } })
    }
  }

  return (
    <FormDialog open busy={isLoading} onClose={onClose} title={t('chats.new')} text={t('chats.newHint')}>
      <div className="flex flex-col gap-3">
        <SearchInput
          value={query}
          onChange={v => {
            setQuery(v)
            setPage(1)
          }}
          label={t('chats.searchContacts')}
          placeholder={t('chats.searchContacts')}
        />
        <div role="group" aria-label={t('chats.roleFilter')} className="flex flex-wrap gap-2">
          {FILTERS.map(f => (
            <FilterChip
              key={f}
              active={role === f}
              onClick={() => {
                setRole(f)
                setPage(1)
              }}
            >
              {t(`chats.roles.${f}`)}
            </FilterChip>
          ))}
        </div>
        <div className="-mx-1 overflow-hidden rounded-xl border border-slate-100">
          {q.error && !q.data ? (
            <QueryError error={q.error} onRetry={() => q.refetch()} />
          ) : !q.data ? (
            <ListSkeleton />
          ) : view.total === 0 ? (
            <ListEmpty
              text={filtered ? t('chats.contactsNotFound') : t('chats.noContacts')}
              onReset={
                filtered
                  ? () => {
                      setQuery('')
                      setRole('all')
                    }
                  : undefined
              }
            />
          ) : (
            <>
              <ul className="divide-y divide-slate-100">
                {view.items.map(c => (
                  <li key={c.accountId}>
                    <button
                      type="button"
                      disabled={isLoading}
                      onClick={() => pick(c.accountId)}
                      className="flex w-full items-center gap-3 px-3 py-2.5 text-left transition hover:bg-slate-50 disabled:opacity-60"
                    >
                      <Avatar name={c.name} url={c.avatarUrl} className="size-9" />
                      <div className="min-w-0 flex-1">
                        <div className="truncate text-sm font-semibold text-heading">{c.name}</div>
                        <div className="truncate text-[11px] text-slate-500">
                          {contactRoles(c)
                            .map(r => `${t(`chats.role.${r.role}`, { defaultValue: r.role })} · ${r.centerName}`)
                            .join(', ')}
                        </div>
                      </div>
                      {isLoading && originalArgs === c.accountId && <span className="text-[11px] text-slate-500">{t('chats.opening')}</span>}
                    </button>
                  </li>
                ))}
              </ul>
              <Pager page={view.page} total={view.total} onPage={setPage} />
            </>
          )}
        </div>
      </div>
    </FormDialog>
  )
}
