/* Форматирование чисел, денег и дат (ru-RU, валюта — сомони). Тексты с падежами — через i18n (plural), не здесь. */
const nf = new Intl.NumberFormat('ru-RU')
/** Деньги — всегда два знака после запятой: «297,50», «900,00» (BR-027: сомони с точностью до дирама). */
const moneyFmt = new Intl.NumberFormat('ru-RU', { minimumFractionDigits: 2, maximumFractionDigits: 2 })
const dayFmt = new Intl.DateTimeFormat('ru-RU', { day: 'numeric', month: 'long' })

export const formatNumber = (n: number) => nf.format(n)
/** «297,50 сомони», «1 800,00 сомони». */
export const formatMoney = (n: number) => `${moneyFmt.format(n)} сомони`
/** Сумма операции со знаком: «+2 600,00 сомони», «−200,00 сомони» (типографский минус). */
export const formatSignedMoney = (n: number) => `${n > 0 ? '+' : n < 0 ? '−' : ''}${formatMoney(Math.abs(n))}`
/** «5 декабря» */
export const formatDay = (iso: string) => dayFmt.format(new Date(iso))
/** Сегодня в UTC (YYYY-MM-DD): сервер сверяет даты поступления в UTC. */
export const todayUtc = () => new Date().toISOString().slice(0, 10)
const dateTimeFmt = new Intl.DateTimeFormat('ru-RU', { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' })
/** «25.11.2026, 14:05» */
export const formatDateTime = (iso: string) => dateTimeFmt.format(new Date(iso))
/** Дата через N дней от сегодня (N < 0 — в прошлом): «5 декабря». */
export const formatDayFromNow = (days: number) => dayFmt.format(new Date(Date.now() + days * 864e5))
/** Номер Таджикистана в одном виде: «+992 91 221 37 47» (сервер хранит и «+992912213747», и с пробелами). Иной номер — как есть. */
export const formatPhone = (phone: string) => {
  const d = phone.replace(/\D/g, '')
  return d.length === 12 && d.startsWith('992') ? `+992 ${d.slice(3, 5)} ${d.slice(5, 8)} ${d.slice(8, 10)} ${d.slice(10)}` : phone
}
