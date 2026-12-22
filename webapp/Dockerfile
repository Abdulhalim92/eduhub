FROM node:22-alpine AS builder

WORKDIR /app

# Зависимости кешируются отдельно от кода
COPY package.json package-lock.json ./
RUN npm ci

COPY . .
# Адрес API в браузере: по умолчанию относительный /api (проксирует nginx)
ARG VITE_API_URL=/api
# Адрес кабинетов платформы и центра (frontend/) для ссылки «Открыть кабинет центра»
ARG VITE_CABINET_URL=http://localhost:8081
ENV VITE_API_URL=$VITE_API_URL \
    VITE_CABINET_URL=$VITE_CABINET_URL
RUN npm run build

FROM nginx:1.27-alpine

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder /app/dist /usr/share/nginx/html

EXPOSE 80
