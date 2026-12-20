import { fileURLToPath, URL } from 'node:url'
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'
import { VitePWA } from 'vite-plugin-pwa'

// /api/* уходит на сервер «Линия» (backend/, по умолчанию :8080) — без CORS и с телефона по http://<ip>:5174
const proxy = {
  '/api': {
    target: process.env.API_PROXY_TARGET ?? 'http://127.0.0.1:8080',
    rewrite: (path: string) => path.replace(/^\/api/, ''),
  },
}

export default defineConfig({
  plugins: [
    react(),
    tailwindcss(),
    // PWA: приложение ставится на главный экран телефона (NFR-CLI-020). Кешируется только оболочка (JS, CSS, шрифты);
    // ответы сервера (/api) не кешируются — данные всегда свежие, офлайн-режим для данных не обещаем.
    VitePWA({
      registerType: 'autoUpdate',
      includeAssets: ['favicon.svg', 'apple-touch-icon.png'],
      manifest: {
        name: 'Линия',
        short_name: 'Линия',
        description: 'Расписание, баллы, оплата и учёба в учебном центре',
        lang: 'ru',
        start_url: '/',
        scope: '/',
        display: 'standalone',
        orientation: 'portrait',
        background_color: '#e1eaf3',
        theme_color: '#3c5c73',
        icons: [
          { src: '/pwa-192.png', sizes: '192x192', type: 'image/png' },
          { src: '/pwa-512.png', sizes: '512x512', type: 'image/png' },
          { src: '/pwa-maskable-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
        ],
      },
      workbox: {
        globPatterns: ['**/*.{js,css,html,svg,png,woff2}'],
        navigateFallback: '/index.html',
        navigateFallbackDenylist: [/^\/api\//],
      },
    }),
  ],
  resolve: {
    // '@/…' → 'src/…' (то же правило — в tsconfig.app.json, paths)
    alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) },
  },
  // библиотеки — отдельными файлами: меняются реже кода приложения и остаются в кэше браузера между выпусками
  build: {
    rolldownOptions: {
      output: {
        codeSplitting: {
          groups: [
            { name: 'react', test: /node_modules[\\/](react|react-dom|react-router|scheduler)[\\/]/ },
            { name: 'redux', test: /node_modules[\\/](@reduxjs|react-redux|redux|immer|reselect)[\\/]/ },
            { name: 'radix', test: /node_modules[\\/](radix-ui|@radix-ui|@floating-ui)[\\/]/ },
          ],
        },
      },
    },
  },
  // порт 5174: рядом с кабинетами (frontend/, 5173) — оба можно держать запущенными
  server: { port: 5174, allowedHosts: ['.trycloudflare.com'], proxy },
  preview: { port: 5174, proxy },
})
