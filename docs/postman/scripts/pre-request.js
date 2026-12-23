// Общий pre-request скрипт коллекции «Линия — Backend API».
// 1) Служебные переменные дат и периода (сегодня, текущий месяц по Asia/Dushanbe, UTC+5).
// 2) Новый Idempotency-Key на каждую мутацию; чтобы проверить повтор, задайте keepIdempotencyKey = true.
// 3) X-Request-Id для поиска запроса в логах сервера.
// 4) Автообновление access-токена: если он истекает в ближайшие 30 секунд и есть refreshToken,
//    перед запросом вызывается POST /auth/refresh (кроме маршрутов /auth/*).

const env = pm.environment;
const req = pm.request;

// --- 1. даты ---
const dushanbe = new Date(Date.now() + 5 * 60 * 60 * 1000);
const pad = n => String(n).padStart(2, '0');
const today = `${dushanbe.getUTCFullYear()}-${pad(dushanbe.getUTCMonth() + 1)}-${pad(dushanbe.getUTCDate())}`;
pm.variables.set('today', today);
pm.variables.set('todayIso', new Date().toISOString());
if (!env.get('period')) {
    pm.variables.set('period', today.slice(0, 7));
}

// --- 2. Idempotency-Key ---
const isMutation = ['POST', 'PUT', 'PATCH', 'DELETE'].includes(req.method);
if (isMutation && env.get('keepIdempotencyKey') !== 'true') {
    env.set('idempotencyKey', pm.variables.replaceIn('{{$guid}}'));
}

// --- 3. X-Request-Id ---
req.headers.upsert({ key: 'X-Request-Id', value: pm.variables.replaceIn('{{$guid}}') });

// --- 4. автообновление токена ---
function jwtExp(token) {
    try {
        const payload = JSON.parse(atob(token.split('.')[1].replace(/-/g, '+').replace(/_/g, '/')));
        return payload.exp || 0;
    } catch (e) {
        return 0;
    }
}

const path = req.url.getPath();
const access = env.get('accessToken');
const refresh = env.get('refreshToken');
const usesCollectionAuth = !req.auth || req.auth.type === 'bearer' &&
    JSON.stringify(req.auth.toJSON()).includes('accessToken');

if (!path.startsWith('/auth/') && usesCollectionAuth && access && refresh &&
    jwtExp(access) - Math.floor(Date.now() / 1000) < 30) {
    pm.sendRequest({
        url: env.get('baseUrl') + '/auth/refresh',
        method: 'POST',
        header: { 'Content-Type': 'application/json' },
        body: { mode: 'raw', raw: JSON.stringify({ refreshToken: refresh }) },
    }, (err, res) => {
        if (err || res.code !== 200) {
            console.warn('Не удалось обновить токен:', err || res.code, '— войдите заново (папка 00).');
            return;
        }
        const body = res.json();
        env.set('accessToken', body.token);
        env.set('refreshToken', body.refreshToken);
        console.log('access-токен обновлён автоматически');
    });
}
