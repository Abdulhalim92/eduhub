/// <reference types="vite/client" />

interface ImportMetaEnv {
  /** Адрес api; по умолчанию /api (прокси Vite в разработке). */
  readonly VITE_API_URL?: string
}
