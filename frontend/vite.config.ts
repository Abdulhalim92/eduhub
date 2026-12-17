import { fileURLToPath, URL } from 'node:url'
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

// https://vite.dev/config/
export default defineConfig({
  plugins: [react(), tailwindcss()],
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
  // /api/* уходит на сервер «Линия» (backend/, по умолчанию :8080) — без CORS и с телефона по http://<ip>:5173
  server: {
    // публичная ссылка на dev-сервер для тестирования: cloudflared tunnel --url http://localhost:5173
    allowedHosts: ['.trycloudflare.com'],
    proxy: {
      '/api': {
        target: process.env.API_PROXY_TARGET ?? 'http://127.0.0.1:8080',
        rewrite: path => path.replace(/^\/api/, ''),
      },
    },
  },
})
