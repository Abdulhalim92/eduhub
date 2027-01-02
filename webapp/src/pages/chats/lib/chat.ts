/* Чат: слияние выборок сообщений, поиск по диалогам и контактам, проверка текста. Правила (общий центр, лимиты) — на сервере. */
import type { ChatMessage, Contact, Dialog } from '../api/types'

export const MESSAGE_MAX = 4000

/** Слить выборки: без дублей по id, по возрастанию id (порядок сервера). */
export function mergeMessages(a: ChatMessage[], b: ChatMessage[]) {
  const byId = new Map<number, ChatMessage>()
  for (const m of [...a, ...b]) byId.set(m.id, m)
  return [...byId.values()].sort((x, y) => x.id - y.id)
}

/** Диалоги: поиск по имени, сначала с непрочитанными, затем по времени последнего сообщения (новые выше), затем по id. */
export function filterDialogs(items: Dialog[], q: string, unreadOnly: boolean) {
  const needle = q.trim().toLowerCase()
  return items
    .filter(d => (!needle || d.peer.name.toLowerCase().includes(needle)) && (!unreadOnly || d.unread > 0))
    .sort((a, b) => (b.lastMessage?.createdAt ?? '').localeCompare(a.lastMessage?.createdAt ?? '') || b.id - a.id)
}

export const CONTACT_ROLES = ['student', 'parent', 'teacher', 'staff'] as const
export type ContactFilter = 'all' | (typeof CONTACT_ROLES)[number]

const STAFF = new Set(['owner', 'admin', 'cashier'])
const roleGroup = (role: string) => (STAFF.has(role) ? 'staff' : role)

/** Контакты: поиск по имени, фильтр по роли (владелец, администратор, кассир — «сотрудники центра»), по имени и id. */
export function filterContacts(items: Contact[], q: string, role: ContactFilter) {
  const needle = q.trim().toLowerCase()
  return items
    .filter(c => (!needle || c.name.toLowerCase().includes(needle)) && (role === 'all' || (c.roles ?? []).some(r => roleGroup(r.role) === role)))
    .sort((a, b) => a.name.localeCompare(b.name) || a.accountId - b.accountId)
}

/** Роли контакта без повторов: «Ученик · Центр Перспектива». */
export const contactRoles = (c: Contact) => [...new Map((c.roles ?? []).map(r => [`${r.role}-${r.centerId}`, r])).values()]

export const textOk = (text: string) => {
  const n = [...text.trim()].length
  return n >= 1 && n <= MESSAGE_MAX
}

/** Тот же календарный день (часовой пояс устройства, как у остальных дат приложения). */
export const isSameDay = (iso: string, now: Date) => new Date(iso).toDateString() === now.toDateString()

const pad = (n: number) => String(n).padStart(2, '0')
/** «14:05» по часам устройства. */
export const timeOf = (iso: string) => {
  const d = new Date(iso)
  return `${pad(d.getHours())}:${pad(d.getMinutes())}`
}

/** Кому писать «администратору»: администратор активного центра, иначе его владелец; при нескольких — первый по имени.
    null — в контактах такого нет (тогда открывается «Новый чат» с фильтром «Сотрудники центра»). */
export function pickAdmin(items: Contact[], centerId: number): Contact | null {
  for (const role of ['admin', 'owner']) {
    const found = items.filter(c => (c.roles ?? []).some(r => r.role === role && r.centerId === centerId)).sort((a, b) => a.name.localeCompare(b.name) || a.accountId - b.accountId)
    if (found.length) return found[0]
  }
  return null
}
