/* Настройки Ant Design: русская локаль (dayjs и antd) и тема из токенов проекта (цвет бренда — из CSS-переменной
   --color-brand, а не литералом). Оборачивает каждый компонент на antd, а не всё приложение: antd грузится только
   с экранами, где он нужен, и не попадает в начальный бандл. */
import { ConfigProvider } from 'antd'
import ruRU from 'antd/locale/ru_RU'
import dayjs from 'dayjs'
import 'dayjs/locale/ru'
import type { ReactNode } from 'react'

dayjs.locale('ru')

const cssVar = (name: string) => getComputedStyle(document.documentElement).getPropertyValue(name).trim() || undefined

export function AntdProvider({ children }: { children: ReactNode }) {
  return (
    <ConfigProvider
      locale={ruRU}
      theme={{
        // высота как у Select проекта: 34 px в фильтрах (middle), 38 px в формах (large)
        token: { colorPrimary: cssVar('--color-brand'), borderRadius: 12, fontSize: 12, fontFamily: 'inherit', controlHeight: 34, controlHeightLG: 38 },
        // крупный размер (поля в диалогах) — той же высоты, что input проекта, но с тем же шрифтом 12 px
        components: { DatePicker: { inputFontSizeLG: 12 } },
      }}
    >
      {children}
    </ConfigProvider>
  )
}
