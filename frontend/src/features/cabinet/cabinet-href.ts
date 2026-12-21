/* Ссылка внутри кабинета с сохранением «?center=…&support=1» (useCabinet().search) и своими параметрами. */
export function cabinetHref(search: string, path: string, query = ''): string {
  if (!query) return path + search
  return path + (search ? `${search}&${query}` : `?${query}`)
}
