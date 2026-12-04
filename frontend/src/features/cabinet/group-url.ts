/* Адрес страницы группы с параметрами кабинета (?center=…&support=1). */
export const groupUrl = (id: number, search: string) => `/center/groups/${id}${search}`
