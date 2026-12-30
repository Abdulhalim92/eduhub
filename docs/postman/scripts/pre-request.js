// Общий pre-request скрипт коллекции «Линия — Backend API».
// 1) Служебные переменные дат и периода (сегодня, текущий месяц по Asia/Dushanbe, UTC+5).
// 2) Новый Idempotency-Key на каждую мутацию; чтобы проверить повтор, задайте keepIdempotencyKey = true.
// 3) X-Request-Id для поиска запроса в логах сервера.
// 4) Автообновление общего access-токена: если он истекает в ближайшие 30 секунд и есть refreshToken,
//    перед запросом вызывается POST /auth/refresh (кроме маршрутов /auth/*).
// 5) Токен роли запроса (token<Роль> в авторизации): если его нет или он истекает — обновление по
//    refresh<Роль>, иначе вход по паролю для SuperAdmin, владельца центра и преподавателя. Ученик, родитель,
//    администратор филиала и кассир входят по SMS в папке 00 (один раз, дальше — обновление по refresh).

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

// --- 5. токен роли запроса ---
const ROLE_REFRESH = {
    tokenSuperadmin: 'refreshSuperadmin', tokenOwner: 'refreshOwner', tokenTeacher: 'refreshTeacher',
    tokenStudent: 'refreshStudent', tokenParent: 'refreshParent', tokenAdmin: 'refreshAdmin', tokenCashier: 'refreshCashier',
};
const ROLE_LOGIN = {
    tokenSuperadmin: { path: '/auth/login', loginVar: 'adminLogin' },
    tokenOwner: { path: '/auth/login', loginVar: 'centerLogin' },
    tokenTeacher: { path: '/auth/staff/login', loginVar: 'teacherLogin' },
};
const roleMatch = req.auth ? JSON.stringify(req.auth.toJSON()).match(/\{\{(token[A-Z]\w*)\}\}/) : null;

function saveRoleToken(tokenVar, body) {
    const s = body && body.session && body.session.token ? body.session : body;
    if (!s || !s.token) {
        return false;
    }
    env.set(tokenVar, s.token);
    if (s.refreshToken) {
        env.set(ROLE_REFRESH[tokenVar], s.refreshToken);
    }
    return true;
}

function loginRole(tokenVar) {
    const how = ROLE_LOGIN[tokenVar];
    if (!how) {
        console.warn(`Нет действующего ${tokenVar}: войдите по SMS в папке «00 · Подготовка: вход» (шаги 1–2 для роли).`);
        return;
    }
    pm.sendRequest({
        url: env.get('baseUrl') + how.path, method: 'POST',
        header: { 'Content-Type': 'application/json' },
        body: { mode: 'raw', raw: JSON.stringify({ login: env.get(how.loginVar), password: env.get('demoPassword') }) },
    }, (err, res) => {
        if (err || res.code !== 200 || !saveRoleToken(tokenVar, res.json())) {
            console.warn(`Автовход ${tokenVar} не удался:`, err || res.code);
        }
    });
}

if (roleMatch) {
    const tokenVar = roleMatch[1];
    const current = env.get(tokenVar);
    if (!current || jwtExp(current) - Math.floor(Date.now() / 1000) < 30) {
        const roleRefresh = env.get(ROLE_REFRESH[tokenVar]);
        if (roleRefresh) {
            pm.sendRequest({
                url: env.get('baseUrl') + '/auth/refresh', method: 'POST',
                header: { 'Content-Type': 'application/json' },
                body: { mode: 'raw', raw: JSON.stringify({ refreshToken: roleRefresh }) },
            }, (err, res) => {
                if (err || res.code !== 200 || !saveRoleToken(tokenVar, res.json())) {
                    env.unset(ROLE_REFRESH[tokenVar]);
                    loginRole(tokenVar);
                }
            });
        } else {
            loginRole(tokenVar);
        }
    }
}
