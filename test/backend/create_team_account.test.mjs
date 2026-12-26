// Offline behavioral regression tests for the actual Edge Function handler.
// No requests are made to Supabase. Requires Node 24+.
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import test from 'node:test';
import { webcrypto } from 'node:crypto';

const source = readFileSync(new URL('../../supabase/functions/create-team-account/index.ts', import.meta.url), 'utf8');
const js = stripTypeScriptTypes(source.replace(/^import .*?;\s*$/m, ''), { mode: 'strip' });
const actor = '5d0992a0-c77a-4712-84ae-22c00cd88b81';
const target = '89de259e-17ca-4394-b815-261f288d50b0';
const team = '1ae9d63c-0d75-43a2-80f3-8cf8adc37e70';
const request = { team_id: team, username: 'Test_User', display_name: 'Test User', permission: 'viewer', actor: 'spoofed' };

function harness(options = {}) {
  const calls = [];
  let handle;
  const scoped = {
    auth: { getUser: async () => ({ data: { user: options.badSession ? null : { id: actor } }, error: options.badSession ? {} : null }) },
    rpc: async (name, params) => { calls.push(['authz', name, params]); return { data: !options.forbidden, error: null }; },
    from: () => ({ select: () => ({ eq: () => ({ maybeSingle: async () => ({ data: options.missingTeam ? null : { id: team }, error: null }) }) }) }),
  };
  const admin = {
    auth: { admin: {
      createUser: async (value) => { calls.push(['create', value]); return options.duplicate
        ? { data: { user: null }, error: { code: 'email_exists' } }
        : { data: { user: { id: target } }, error: null }; },
      deleteUser: async (id) => { calls.push(['delete', id]); return { error: null }; },
    } },
    rpc: async (name, value) => { calls.push(['finalize', name, value]); return { error: options.finalizeFailure ? {} : null }; },
  };
  vm.runInNewContext(js, {
    Request, Response, Headers, crypto: webcrypto, console,
    Deno: { env: { get: (name) => ({ SUPABASE_URL: 'https://example.invalid', SUPABASE_ANON_KEY: 'anon', SUPABASE_SERVICE_ROLE_KEY: 'service' })[name] }, serve: (fn) => { handle = fn; } },
    createClient: (_, key) => key === 'service' ? admin : scoped,
  });
  return {
    calls,
    invoke: async (body = request, auth = true) => {
      const response = await handle(new Request('https://example.invalid', {
        method: 'POST', headers: { 'Content-Type': 'application/json', ...(auth ? { Authorization: 'Bearer session' } : {}) },
        body: JSON.stringify(body),
      }));
      return { status: response.status, body: await response.json(), headers: response.headers };
    },
  };
}

test('unauthenticated callers cannot create accounts', async () => {
  const h = harness();
  assert.equal((await h.invoke(request, false)).status, 401);
  assert.equal(h.calls.length, 0);
});
test('expired session cannot create accounts', async () => {
  const h = harness({ badSession: true });
  assert.equal((await h.invoke()).status, 401);
  assert.equal(h.calls.length, 0);
});
test('viewer/editor or admin of a different team cannot create accounts', async () => {
  const h = harness({ forbidden: true });
  assert.equal((await h.invoke()).status, 403);
  assert.equal(h.calls.some(([action]) => action === 'create'), false);
});
test('owner flag cannot be requested through permission field', async () => {
  const h = harness();
  assert.equal((await h.invoke({ ...request, permission: 'owner' })).status, 400);
  assert.equal(h.calls.length, 0);
});
test('unknown team cannot receive account', async () => {
  const h = harness({ missingTeam: true });
  assert.equal((await h.invoke()).status, 403);
  assert.equal(h.calls.some(([action]) => action === 'create'), false);
});
test('duplicate username does not delete or modify existing account', async () => {
  const h = harness({ duplicate: true });
  assert.equal((await h.invoke()).status, 409);
  assert.equal(h.calls.some(([action]) => action === 'finalize' || action === 'delete'), false);
});
test('failed finalization cleans up the newly created account without disclosing the password', async () => {
  const h = harness({ finalizeFailure: true });
  const result = await h.invoke();
  assert.equal(result.status, 409);
  assert.equal('initial_password' in result.body, false);
  assert.equal(h.calls.find(([action]) => action === 'delete')[1], target);
});
test('valid admin creates an approved team member using authenticated actor and one-time generated password', async () => {
  const h = harness();
  const result = await h.invoke();
  assert.equal(result.status, 201);
  assert.equal(result.body.username, 'test_user');
  assert.ok(result.body.initial_password.length >= 40);
  assert.equal(result.headers.get('cache-control'), 'no-store');
  const creation = h.calls.find(([action]) => action === 'create')[1];
  assert.equal(creation.app_metadata.cuemap_provision.actor, actor);
  assert.equal(creation.app_metadata.cuemap_provision.team_id, team);
  assert.equal(creation.email, 'test_user@accounts.cuemap.invalid');
  assert.equal(creation.password, result.body.initial_password);
  const finalize = h.calls.find(([action]) => action === 'finalize')[2];
  assert.equal(finalize.p_actor, actor);
  assert.equal(finalize.p_target, target);
  assert.equal(finalize.p_team, team);
  assert.equal(finalize.p_permission, 'viewer');
});
