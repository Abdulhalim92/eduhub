/* Период «YYYY-MM»: проверка, текущий месяц и подпись «ноябрь 2026». */
export const isPeriod = (v: string) => /^\d{4}-(0[1-9]|1[0-2])$/.test(v)

export const currentPeriod = () => new Date().toISOString().slice(0, 7)

const fmt = new Intl.DateTimeFormat('ru-RU', { month: 'long', year: 'numeric', timeZone: 'UTC' })
export const periodLabel = (period: string) => (isPeriod(period) ? fmt.format(new Date(`${period}-01T00:00:00Z`)).replace(' г.', '') : period)
