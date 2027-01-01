// An Antigravity account as ay-gateway reports it at /v1/antigravity/usage. A
// state the gateway knows comes with a 200. The windows have the form of
// Codex's: rate_limit is the pool all Gemini models share, additional_rate_limits
// has the other pools. Each pool can lack a window, and all of it can be missing.
function read(response) {
    const object = x => x && typeof x === 'object' && !Array.isArray(x);
    const number = x => typeof x === 'number' && Number.isFinite(x);
    const data = response.json;
    if (!object(data)) return {error: {parseFailed: 'ay-gateway answered no object'}};
    const retry = number(data.until) && data.until > 0 ? {retryAt: data.until} : {};
    switch (data.state) {
        case 'plan_ended': return {error: {planEnded: retry}};
        case 'needs_verification':
            return {error: {needsVerification: Object.assign(typeof data.verify_url === 'string' ? {url: data.verify_url} : {}, retry)}};
        case 'needs_sign_in': return {error: {sessionExpired: 'Sign in to this account again in ay-gateway.'}};
    }

    const quotas = [];
    const add = (window, fields, seconds) => {
        if (!object(window) || !number(window.used_percent)) return;
        const quota = Object.assign({percentRemaining: 100 - window.used_percent,
            windowSeconds: number(window.limit_window_seconds) && window.limit_window_seconds > 0 ? window.limit_window_seconds : seconds}, fields);
        if (number(window.reset_at) && window.reset_at > 0) quota.resetsAt = window.reset_at;
        quotas.push(quota);
    };
    const week = 7 * 86400;
    const own = object(data.rate_limit) ? data.rate_limit : {};
    add(own.primary_window, {type: 'session'}, 18000);
    add(own.secondary_window, {type: 'weekly'}, week);
    for (const pool of Array.isArray(data.additional_rate_limits) ? data.additional_rate_limits : []) {
        if (!object(pool) || !object(pool.rate_limit)) continue;
        const id = String(pool.metered_feature || ''), given = String(pool.limit_name || id).replace(/ models$/i, '');
        // the names these pools have when ay-bar reads the app itself
        const name = id === '3p' ? 'Claude' : /argon/i.test(id + given) ? 'Argon' : given;
        if (!name) continue;
        add(pool.rate_limit.primary_window, {type: 'model', name: name + ' 5h'}, 18000);
        add(pool.rate_limit.secondary_window, {type: 'model', name: name === 'Argon' ? 'Argon Weekly' : name + ' 7d'}, week);
    }
    // used up, and nobody said how much of what
    if (!quotas.length && data.state === 'limit_reached') {
        quotas.push(Object.assign({type: 'session', percentRemaining: 0}, number(data.until) && data.until > 0 ? {resetsAt: data.until} : {}));
    }
    const result = {quotas};
    if (typeof data.plan_type === 'string' && data.plan_type.trim()) result.plan = data.plan_type.trim();
    return result;
}
