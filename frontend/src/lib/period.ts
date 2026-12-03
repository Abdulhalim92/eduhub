/* Период «YYYY-MM»: текущий месяц и подпись «ноябрь 2026». */
export const currentPeriod = () => new Date().toISOString().slice(0, 7)

const fmt = new Intl.DateTimeFormat('ru-RU', { month: 'long', year: 'numeric', timeZone: 'UTC' })
export const periodLabel = (period: string) => (/^\d{4}-\d{2}$/.test(period) ? fmt.format(new Date(`${period}-01T00:00:00Z`)).replace(' г.', '') : period)
