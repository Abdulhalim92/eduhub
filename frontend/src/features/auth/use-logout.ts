/* Выход: очистить сессию и кеш RTK Query (данные прежнего пользователя не должны остаться в памяти), затем на страницу входа.
   Отзыва refresh-токена на сервере пока нет (docs/backend-requests.md, 1.7): токен перестаёт храниться в браузере. */
import { useDispatch } from 'react-redux'
import { useNavigate } from 'react-router'
import { baseApi } from '@/api/baseApi'
import type { AppDispatch } from '@/app/store'
import { clearSession } from '@/lib/session'

export function useLogout() {
  const dispatch = useDispatch<AppDispatch>()
  const navigate = useNavigate()
  return () => {
    clearSession()
    dispatch(baseApi.util.resetApiState())
    navigate('/login', { replace: true })
  }
}
