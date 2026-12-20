/* Страница центра (PLT-CTR-010): один центр — GET /centers/{id}.
   Пока сервер не отдаёт центр по id (маршрута нет, ответ 404 «Маршрут не найден»), центр ищется в реестре GET /centers
   страницами по 100 — тот же CenterDto. Когда метод появится, запасной путь просто перестанет срабатывать; удалить его вместе с этим комментарием
   (docs/backend-requests.md, п. 1). */
import { baseApi } from '@/api/baseApi'
import type { ApiError } from '@/api/errors'
import type { CenterDto } from '@/features/centers/api/types'
import type { CentersList } from '../../api/types'

const LIST_PAGE = 100

export const centerApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getCenter: build.query<CenterDto, number>({
      async queryFn(id, _api, _extra, fetchWithBQ) {
        const one = await fetchWithBQ(`/centers/${id}`)
        if (!one.error) return { data: one.data as CenterDto }
        const err = one.error as ApiError
        if (err.status !== 404 && err.status !== 405) return { error: err }
        for (let page = 1; ; page++) {
          const res = await fetchWithBQ({ url: '/centers', params: { page, pageSize: LIST_PAGE } })
          if (res.error) return { error: res.error as ApiError }
          const list = res.data as CentersList
          const found = list.items.find(c => c.id === id)
          if (found) return { data: found }
          if (page * LIST_PAGE >= list.total) return { error: { code: 'NOT_FOUND', message: 'Центр не найден', fields: {}, status: 404 } satisfies ApiError }
        }
      },
      providesTags: (_r, _e, id) => [{ type: 'Center', id }],
    }),
  }),
})

export const { useGetCenterQuery } = centerApi
