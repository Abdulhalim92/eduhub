// Общий post-response (Tests) скрипт коллекции «Линия — Backend API».
// 1) Базовые проверки: время ответа, JSON у непустых ответов.
// 2) Ошибки — в едином формате {code, message, fields} (backend/pkg/apierr).
// 3) Захват токенов из ответов входа и обновления: token/refreshToken, selectToken, memberships.
// 4) Захват идентификатора созданного объекта в lastCreatedId.

const env = pm.environment;
const code = pm.response.code;
const path = pm.request.url.getPath();
const ct = (pm.response.headers.get('Content-Type') || '').toLowerCase();

let body = null;
let isJSON = false;
if (pm.response.text()) {
    try {
        body = pm.response.json(); // JSON null — допустимый ответ (например, «открытой смены нет»)
        isJSON = true;
    } catch (e) {
        body = null;
    }
}

// --- 1. базовые проверки ---
pm.test('Ответ быстрее 3 секунд', () => pm.expect(pm.response.responseTime).to.be.below(3000));
if (code !== 204 && pm.response.text() && !ct.includes('application/octet-stream') && !ct.includes('application/pdf') && !path.endsWith('/download')) {
    pm.test('Ответ в формате JSON', () => pm.expect(isJSON).to.equal(true));
}

// --- 2. формат ошибок ---
if (code >= 400 && body) {
    pm.test(`Ошибка ${code} в формате {code, message, fields}`, () => {
        pm.expect(body).to.have.property('code').that.is.a('string');
        pm.expect(body).to.have.property('message').that.is.a('string');
        if (body.fields !== undefined) {
            pm.expect(body.fields).to.be.an('object');
        }
    });
    console.warn(`${pm.request.method} ${path} → ${code} ${body.code}: ${body.message}`, body.fields || '');
}

// --- 3. токены ---
// Веб-вход, вход сотрудника, refresh и выбор членства отдают токены в корне ответа;
// подтверждение SMS-кода при одном членстве — внутри {session: {...}} (identity.VerifyResult).
const session = body && body.session && body.session.token ? body.session : body;
if (code === 200 && body) {
    if (session && session.token) {
        env.set('accessToken', session.token);
        if (session.refreshToken) {
            env.set('refreshToken', session.refreshToken);
        }
        env.unset('selectToken');
        pm.test('Токены сохранены', () => pm.expect(env.get('accessToken')).to.be.a('string'));
    }
    if (body.selectToken) {
        env.set('selectToken', body.selectToken);
        if (Array.isArray(body.memberships) && body.memberships.length) {
            env.set('tenantId', body.memberships[0].tenantId);
            env.set('role', body.memberships[0].role);
            console.log('Членства:', body.memberships.map(m => `${m.tenantName || m.tenantId}: ${m.role}`).join('; '));
        }
        pm.test('Получен токен выбора членства', () => pm.expect(env.get('selectToken')).to.be.a('string'));
    }
    if (session && session.mustChange === true) {
        console.warn('Нужно сменить временный пароль: POST /auth/password или /auth/staff/password');
    }
    const center = session && (session.centerId || session.tenantId);
    if (center && path.startsWith('/auth/')) {
        env.set('centerId', center);
    }
}

// --- 4. идентификатор созданного объекта ---
if ((code === 200 || code === 201) && pm.request.method === 'POST' && body && !Array.isArray(body) &&
    (typeof body.id === 'number' || typeof body.id === 'string')) {
    env.set('lastCreatedId', body.id);
}
