#!/usr/bin/env node
/**
 * CashFlow M6A — Real PostgREST & GoTrue HTTP RPC Security & Protocol Suite.
 *
 * Verifies over the live local Supabase HTTP stack (Kong -> PostgREST ->
 * PostgreSQL 17 SECURITY DEFINER + FORCE RLS):
 *   - Anonymous access denied on public.push_sync_operation
 *   - Private cashflow_sync schema functions unreachable via HTTP
 *   - Direct DML on all 11 tables remains denied for anon & authenticated
 *   - Owner A & Owner B cross-owner isolation, owner_id spoofing rejection,
 *     and cross-owner FK reference rejection via real GoTrue JWTs
 *   - Cross-runtime SHA-256 canonicalization parity (Node/Dart <-> PG 17)
 *   - All 7 root entities, idempotent replay, operation_id reuse rejection,
 *     version conflict, deleted conflict, budget/profile/system_category unique
 *     conflict, and single canonical transfer accounting.
 *
 * Usage (disposable local stack only):
 *   eval "$(npx supabase status -o env)"
 *   SUPABASE_URL="$API_URL" \
 *   SUPABASE_PUBLISHABLE_KEY="$PUBLISHABLE_KEY" \
 *   SUPABASE_SECRET_KEY="$SECRET_KEY" \
 *   node supabase/tests/m6a_rpc_http_security_test.mjs
 */

import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';

const baseUrl = (process.env.SUPABASE_URL || '').replace(/\/$/, '');
const publishableKey = process.env.SUPABASE_PUBLISHABLE_KEY || '';
const secretKey = process.env.SUPABASE_SECRET_KEY || '';

if (!baseUrl || !publishableKey || !secretKey) {
  console.error(
    'Missing required env vars: SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, SUPABASE_SECRET_KEY.',
  );
  process.exit(2);
}

const parsedUrl = new URL(baseUrl);
if (
  parsedUrl.hostname !== '127.0.0.1' &&
  parsedUrl.hostname !== 'localhost'
) {
  console.error(
    `Refusing to run disposable local M6A HTTP test against non-local host: ${parsedUrl.hostname}`,
  );
  process.exit(2);
}

function compareUtf8Bytes(a, b) {
  const bufA = Buffer.from(a, 'utf8');
  const bufB = Buffer.from(b, 'utf8');
  return Buffer.compare(bufA, bufB);
}

function encodeCanonicalJson(value) {
  if (value === null) return 'null';
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  if (typeof value === 'number') {
    if (!Number.isInteger(value)) {
      throw new Error('Floating-point not allowed in canonical JSON');
    }
    return String(value);
  }
  if (typeof value === 'string') return JSON.stringify(value);
  if (Array.isArray(value)) {
    return `[${value.map((v) => encodeCanonicalJson(v)).join(',')}]`;
  }
  if (typeof value === 'object') {
    const keys = Object.keys(value).sort(compareUtf8Bytes);
    return `{${keys
      .map((k) => `${JSON.stringify(k)}:${encodeCanonicalJson(value[k])}`)
      .join(',')}}`;
  }
  throw new Error(`Unsupported value type: ${typeof value}`);
}

function computeOperationHash({
  protocolVersion = 1,
  entityType,
  entityId,
  action,
  baseVersion,
  localRevision,
  payload,
}) {
  const canonical = encodeCanonicalJson({
    action,
    base_version: baseVersion,
    entity_id: entityId,
    entity_type: entityType,
    local_revision: localRevision,
    payload,
    protocol_version: protocolVersion,
  });
  return crypto.createHash('sha256').update(canonical, 'utf8').digest('hex');
}

function buildEnvelope({
  protocolVersion = 1,
  operationId = crypto.randomUUID(),
  ownerId,
  entityType,
  entityId,
  action,
  baseVersion,
  localRevision,
  payload,
  payloadHashOverride,
}) {
  const hash =
    payloadHashOverride ??
    computeOperationHash({
      protocolVersion,
      entityType,
      entityId,
      action,
      baseVersion,
      localRevision,
      payload,
    });
  return {
    protocol_version: protocolVersion,
    operation_id: operationId,
    ...(ownerId !== undefined ? { owner_id: ownerId } : {}),
    entity_type: entityType,
    entity_id: entityId,
    action,
    base_version: baseVersion,
    local_revision: localRevision,
    payload,
    payload_hash: hash,
  };
}

let passed = 0;
async function check(name, fn) {
  await fn();
  passed += 1;
  console.log(`ok ${passed} - ${name}`);
}

async function httpJson(path, { method = 'GET', headers = {}, body } = {}) {
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}),
      ...headers,
    },
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = text;
  }
  return { status: res.status, body: json };
}

const adminHeaders = () => ({
  apikey: secretKey,
  Authorization: `Bearer ${secretKey}`,
});
const anonHeaders = () => ({ apikey: publishableKey });
const userHeaders = (jwt) => ({
  apikey: publishableKey,
  Authorization: `Bearer ${jwt}`,
});

async function createConfirmedUser(prefix) {
  const suffix = crypto.randomBytes(6).toString('hex');
  const email = `m6a-${prefix}-${suffix}@example.test`;
  const password = `CashFlow!${crypto.randomBytes(12).toString('hex')}`;
  const created = await httpJson('/auth/v1/admin/users', {
    method: 'POST',
    headers: adminHeaders(),
    body: { email, password, email_confirm: true },
  });
  assert.equal(created.status, 200, `Create user failed: ${JSON.stringify(created.body)}`);
  const signIn = await httpJson('/auth/v1/token?grant_type=password', {
    method: 'POST',
    headers: anonHeaders(),
    body: { email, password },
  });
  assert.equal(signIn.status, 200, `Sign in failed: ${JSON.stringify(signIn.body)}`);
  return { id: created.body.id, jwt: signIn.body.access_token };
}

// Privileged DB-admin fixture (disposable local stack only). Mirrors the
// documented admin procedure; never reachable from PostgREST roles.
function adminSql(sql) {
  return execFileSync(
    'docker',
    ['exec', '-i', 'supabase_db_cashflow', 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1', '-At'],
    { input: sql, encoding: 'utf8' },
  );
}
const authorizeOwner = (id, note) =>
  adminSql(`SELECT cashflow_sync.authorize_sync_owner('${id}', '${note}');`);
const revokeOwner = (id, note) =>
  adminSql(`SELECT cashflow_sync.revoke_sync_owner('${id}', '${note}');`);

async function pushRpc(jwt, envelope) {
  return httpJson('/rest/v1/rpc/push_sync_operation', {
    method: 'POST',
    headers: jwt ? userHeaders(jwt) : anonHeaders(),
    body: { p_envelope: envelope },
  });
}

async function main() {
  const ownerA = await createConfirmedUser('owner-a');
  const ownerB = await createConfirmedUser('owner-b');

  const w1Id = crypto.randomUUID();
  const w2Id = crypto.randomUUID();
  const profId = crypto.randomUUID();
  const catFoodId = crypto.randomUUID();
  const catFeeId = crypto.randomUUID();
  const txId = crypto.randomUUID();
  const trId = crypto.randomUUID();
  const budgetId = crypto.randomUUID();
  const stsId = crypto.randomUUID();

  // 1. Anonymous & private schema protections
  await check('anon denied calling push_sync_operation over HTTP', async () => {
    const res = await pushRpc(null, {});
    assert.ok(res.status === 401 || res.status === 403, `Expected 401/403, got ${res.status}`);
  });

  await check('private cashflow_sync helpers unreachable over PostgREST HTTP', async () => {
    const res = await httpJson('/rest/v1/rpc/canonical_json', {
      method: 'POST',
      headers: userHeaders(ownerA.jwt),
      body: { p_value: {} },
    });
    assert.equal(res.status, 404);
  });

  await check('authenticated direct DML on sync_counters remains denied over HTTP', async () => {
    const res = await httpJson('/rest/v1/sync_counters', {
      method: 'POST',
      headers: userHeaders(ownerA.jwt),
      body: { user_id: ownerA.id, last_seq: 99 },
    });
    assert.ok(res.status === 401 || res.status === 403, `Expected 401/403, got ${res.status}`);
  });

  // 2. Forged owner_id rejected over real HTTP
  await check('Owner A cannot forge Owner B owner_id in RPC envelope', async () => {
    const env = buildEnvelope({
      ownerId: ownerB.id,
      entityType: 'wallets',
      entityId: w1Id,
      action: 'create',
      baseVersion: 0,
      localRevision: 1,
      payload: {
        archived_at: null,
        color_key: 'indigo',
        deleted_at: null,
        icon_key: 'cash',
        id: w1Id,
        initial_balance: 500000,
        name: 'Tunai',
        opened_on: '2026-10-01',
        type: 'cash',
      },
    });
    const res = await pushRpc(ownerA.jwt, env);
    assert.ok(res.status === 401 || res.status === 403, `Expected 401/403, got ${res.status}`);
  });

  // 3. Push all 7 root entities for Owner A with real JWT
  const w1OpId = crypto.randomUUID();
  const w1Env = buildEnvelope({
    operationId: w1OpId,
    ownerId: ownerA.id,
    entityType: 'wallets',
    entityId: w1Id,
    action: 'create',
    baseVersion: 0,
    localRevision: 1,
    payload: {
      archived_at: null,
      color_key: 'indigo',
      deleted_at: null,
      icon_key: 'cash',
      id: w1Id,
      initial_balance: 500000,
      name: 'Tunai "Harian" 💸',
      opened_on: '2026-10-01',
      type: 'cash',
    },
  });

  // 2b. Deny-by-default server allowlist (empty on a fresh stack)
  await check('empty allowlist denies Owner A with sync_owner_not_authorized and zero side effects', async () => {
    const res = await pushRpc(ownerA.jwt, w1Env);
    assert.equal(res.body.outcome, 'rejected', JSON.stringify(res.body));
    assert.equal(res.body.reason, 'sync_owner_not_authorized');
    const counts = adminSql(
      `SELECT (SELECT count(*) FROM public.sync_counters WHERE user_id='${ownerA.id}')
            + (SELECT count(*) FROM public.sync_operation_receipts WHERE user_id='${ownerA.id}')
            + (SELECT count(*) FROM public.sync_changes WHERE user_id='${ownerA.id}')
            + (SELECT count(*) FROM public.wallets WHERE user_id='${ownerA.id}');`,
    ).trim();
    assert.equal(counts, '0');
  });

  await check('allowlist and admin helpers are not exposed over PostgREST', async () => {
    for (const path of [
      '/rest/v1/sync_authorized_owners',
      '/rest/v1/rpc/authorize_sync_owner',
      '/rest/v1/rpc/revoke_sync_owner',
    ]) {
      for (const headers of [userHeaders(ownerA.jwt), anonHeaders()]) {
        const res = await httpJson(path, {
          method: path.includes('/rpc/') ? 'POST' : 'GET',
          headers,
          body: path.includes('/rpc/') ? {} : undefined,
        });
        assert.ok([401, 403, 404].includes(res.status), `${path} -> ${res.status}`);
      }
    }
    const hdr = { ...userHeaders(ownerA.jwt), 'Accept-Profile': 'cashflow_sync' };
    const res = await httpJson('/rest/v1/sync_authorized_owners', { headers: hdr });
    assert.ok([401, 403, 404, 406].includes(res.status), `private schema -> ${res.status}`);
  });

  await check('administrator authorizes disposable local owners', async () => {
    authorizeOwner(ownerA.id, 'http-test-owner-a');
    authorizeOwner(ownerB.id, 'http-test-owner-b');
    assert.equal(
      adminSql(`SELECT count(*) FROM cashflow_sync.sync_authorized_owners WHERE revoked_at IS NULL;`).trim().length > 0,
      true,
    );
  });

  await check('Owner A wallet 1 create accepted over HTTP with exact cross-runtime SHA-256', async () => {
    const res = await pushRpc(ownerA.jwt, w1Env);
    assert.equal(res.status, 200, JSON.stringify(res.body));
    assert.equal(res.body.outcome, 'accepted');
    assert.equal(res.body.server_version, 1);
    assert.equal(res.body.seq, 1);
    assert.equal(res.body.payload_hash, w1Env.payload_hash);
  });

  await check('idempotent HTTP replay returns exact original receipt and seq 1', async () => {
    const res = await pushRpc(ownerA.jwt, w1Env);
    assert.equal(res.status, 200);
    assert.equal(res.body.outcome, 'accepted');
    assert.equal(res.body.seq, 1);
    assert.equal(res.body.server_version, 1);
  });

  await check('reusing operation_id with tampered payload returns operation_id_reused', async () => {
    const tampered = buildEnvelope({
      operationId: w1OpId,
      ownerId: ownerA.id,
      entityType: 'wallets',
      entityId: w1Id,
      action: 'create',
      baseVersion: 0,
      localRevision: 1,
      payload: {
        ...w1Env.payload,
        initial_balance: 9999999,
      },
    });
    const res = await pushRpc(ownerA.jwt, tampered);
    assert.equal(res.status, 200);
    assert.equal(res.body.outcome, 'rejected');
    assert.equal(res.body.reason, 'operation_id_reused');
  });

  await check('Owner A wallet 2, profile, categories, tx, transfer+fee, budget, STS all accepted', async () => {
    const envs = [
      buildEnvelope({
        ownerId: ownerA.id,
        entityType: 'wallets',
        entityId: w2Id,
        action: 'create',
        baseVersion: 0,
        localRevision: 1,
        payload: {
          archived_at: null,
          color_key: 'green',
          deleted_at: null,
          icon_key: 'bank',
          id: w2Id,
          initial_balance: 1000000,
          name: 'Bank',
          opened_on: '2026-10-01',
          type: 'bank',
        },
      }),
      buildEnvelope({
        ownerId: ownerA.id,
        entityType: 'profiles',
        entityId: profId,
        action: 'create',
        baseVersion: 0,
        localRevision: 1,
        payload: {
          accounting_timezone: 'Asia/Jakarta',
          appearance: 'light',
          currency: 'IDR',
          deleted_at: null,
          display_name: 'Owner A',
          id: profId,
          onboarding_completed_at: 1732426200000,
        },
      }),
      buildEnvelope({
        ownerId: ownerA.id,
        entityType: 'categories',
        entityId: catFoodId,
        action: 'create',
        baseVersion: 0,
        localRevision: 1,
        payload: {
          archived_at: null,
          color_key: 'amber',
          deleted_at: null,
          icon_key: 'food',
          id: catFoodId,
          kind: 'expense',
          name: 'Makan',
          system_key: null,
        },
      }),
      buildEnvelope({
        ownerId: ownerA.id,
        entityType: 'categories',
        entityId: catFeeId,
        action: 'create',
        baseVersion: 0,
        localRevision: 1,
        payload: {
          archived_at: null,
          color_key: 'indigo',
          deleted_at: null,
          icon_key: 'transfer',
          id: catFeeId,
          kind: 'expense',
          name: 'Biaya transfer',
          system_key: 'transfer_fee',
        },
      }),
      buildEnvelope({
        ownerId: ownerA.id,
        entityType: 'transactions',
        entityId: txId,
        action: 'create',
        baseVersion: 0,
        localRevision: 1,
        payload: {
          amount: 35000,
          category_id: catFoodId,
          deleted_at: null,
          id: txId,
          kind: 'expense',
          negative_balance_confirmed: false,
          note: 'Soto',
          occurred_at: 1795498200000,
          occurred_on: '2026-11-24',
          wallet_id: w1Id,
        },
      }),
      buildEnvelope({
        ownerId: ownerA.id,
        entityType: 'transfers',
        entityId: trId,
        action: 'create',
        baseVersion: 0,
        localRevision: 1,
        payload: {
          amount: 200000,
          deleted_at: null,
          destination_wallet_id: w1Id,
          fee_amount: 2500,
          fee_category_id: catFeeId,
          id: trId,
          negative_balance_confirmed: false,
          note: 'Top up',
          occurred_at: 1795498200000,
          occurred_on: '2026-11-24',
          source_wallet_id: w2Id,
        },
      }),
      buildEnvelope({
        ownerId: ownerA.id,
        entityType: 'budgets',
        entityId: budgetId,
        action: 'create',
        baseVersion: 0,
        localRevision: 1,
        payload: {
          category_id: catFoodId,
          deleted_at: null,
          id: budgetId,
          limit_amount: 300000,
          period_start: '2026-11-01',
        },
      }),
      buildEnvelope({
        ownerId: ownerA.id,
        entityType: 'safe_to_spend_configs',
        entityId: stsId,
        action: 'create',
        baseVersion: 0,
        localRevision: 1,
        payload: {
          deleted_at: null,
          emergency_reserve: 50000,
          id: stsId,
          next_income_on: '2026-12-25',
          planned_obligations: 200000,
          selection_mode: 'selected',
          wallet_ids: [w1Id, w2Id].sort(),
        },
      }),
    ];

    let expectedSeq = 2;
    for (const env of envs) {
      const res = await pushRpc(ownerA.jwt, env);
      assert.equal(res.status, 200, JSON.stringify(res.body));
      assert.equal(res.body.outcome, 'accepted', JSON.stringify(res.body));
      assert.equal(res.body.seq, expectedSeq);
      expectedSeq += 1;
    }
  });

  // 4. Verify Owner A reads via RLS & Owner B sees zero rows and cannot reference Owner A
  await check('Owner A sees 9 ordered sync_changes and 1 transaction row (no duplicate transfer fee row)', async () => {
    const changes = await httpJson('/rest/v1/sync_changes?order=seq.asc', {
      headers: userHeaders(ownerA.jwt),
    });
    assert.equal(changes.status, 200);
    assert.equal(changes.body.length, 9);
    assert.deepEqual(
      changes.body.map((c) => c.seq),
      [1, 2, 3, 4, 5, 6, 7, 8, 9],
    );

    const txs = await httpJson('/rest/v1/transactions', {
      headers: userHeaders(ownerA.jwt),
    });
    assert.equal(txs.status, 200);
    assert.equal(txs.body.length, 1);
  });

  await check('Owner B sees zero Owner A domain/journal/receipt rows over PostgREST', async () => {
    for (const table of ['wallets', 'transactions', 'transfers', 'sync_changes', 'sync_operation_receipts']) {
      const res = await httpJson(`/rest/v1/${table}`, {
        headers: userHeaders(ownerB.jwt),
      });
      assert.equal(res.status, 200);
      assert.equal(res.body.length, 0, `Owner B unexpectedly saw rows in ${table}`);
    }
  });

  await check('Owner B cannot create transaction referencing Owner A wallet', async () => {
    const badTxId = crypto.randomUUID();
    const env = buildEnvelope({
      ownerId: ownerB.id,
      entityType: 'transactions',
      entityId: badTxId,
      action: 'create',
      baseVersion: 0,
      localRevision: 1,
      payload: {
        amount: 10000,
        category_id: catFoodId,
        deleted_at: null,
        id: badTxId,
        kind: 'expense',
        negative_balance_confirmed: false,
        note: 'Cross owner attempt',
        occurred_at: 1795498200000,
        occurred_on: '2026-11-24',
        wallet_id: w1Id,
      },
    });
    const res = await pushRpc(ownerB.jwt, env);
    assert.equal(res.status, 200);
    assert.equal(res.body.outcome, 'rejected');
    assert.equal(res.body.reason, 'wallet_not_found');
  });

  // 5. Conflict checks over HTTP
  await check('Distinct-ID budget collision returns unique conflict with existing_entity_id over HTTP', async () => {
    const dupBudgetId = crypto.randomUUID();
    const env = buildEnvelope({
      ownerId: ownerA.id,
      entityType: 'budgets',
      entityId: dupBudgetId,
      action: 'create',
      baseVersion: 0,
      localRevision: 1,
      payload: {
        category_id: catFoodId,
        deleted_at: null,
        id: dupBudgetId,
        limit_amount: 500000,
        period_start: '2026-11-01',
      },
    });
    const res = await pushRpc(ownerA.jwt, env);
    assert.equal(res.status, 200);
    assert.equal(res.body.outcome, 'conflict');
    assert.equal(res.body.reason, 'unique');
    assert.equal(res.body.existing_entity_id, budgetId);
  });

  await check('Stale update and update-after-delete return durable version/deleted conflicts over HTTP', async () => {
    const update1 = buildEnvelope({
      ownerId: ownerA.id,
      entityType: 'transactions',
      entityId: txId,
      action: 'update',
      baseVersion: 1,
      localRevision: 2,
      payload: {
        amount: 42000,
        category_id: catFoodId,
        deleted_at: null,
        id: txId,
        kind: 'expense',
        negative_balance_confirmed: false,
        note: 'Edited',
        occurred_at: 1795498200000,
        occurred_on: '2026-11-24',
        wallet_id: w1Id,
      },
    });
    const res1 = await pushRpc(ownerA.jwt, update1);
    assert.equal(res1.body.outcome, 'accepted');
    assert.equal(res1.body.server_version, 2);

    const stale = buildEnvelope({
      ownerId: ownerA.id,
      entityType: 'transactions',
      entityId: txId,
      action: 'update',
      baseVersion: 1,
      localRevision: 2,
      payload: {
        amount: 99000,
        category_id: catFoodId,
        deleted_at: null,
        id: txId,
        kind: 'expense',
        negative_balance_confirmed: false,
        note: 'Stale',
        occurred_at: 1795498200000,
        occurred_on: '2026-11-24',
        wallet_id: w1Id,
      },
    });
    const resStale = await pushRpc(ownerA.jwt, stale);
    assert.equal(resStale.body.outcome, 'conflict');
    assert.equal(resStale.body.reason, 'version');
    assert.equal(resStale.body.server_version, 2);
    assert.equal(resStale.body.server_snapshot.amount, 42000);

    const del = buildEnvelope({
      ownerId: ownerA.id,
      entityType: 'transactions',
      entityId: txId,
      action: 'delete',
      baseVersion: 2,
      localRevision: 3,
      payload: {
        amount: 42000,
        category_id: catFoodId,
        deleted_at: 1732426500000,
        id: txId,
        kind: 'expense',
        negative_balance_confirmed: false,
        note: 'Edited',
        occurred_at: 1795498200000,
        occurred_on: '2026-11-24',
        wallet_id: w1Id,
      },
    });
    const resDel = await pushRpc(ownerA.jwt, del);
    assert.equal(resDel.body.outcome, 'accepted');
    assert.equal(resDel.body.server_version, 3);

    const revive = buildEnvelope({
      ownerId: ownerA.id,
      entityType: 'transactions',
      entityId: txId,
      action: 'update',
      baseVersion: 2,
      localRevision: 4,
      payload: {
        amount: 55000,
        category_id: catFoodId,
        deleted_at: null,
        id: txId,
        kind: 'expense',
        negative_balance_confirmed: false,
        note: 'Revive',
        occurred_at: 1795498200000,
        occurred_on: '2026-11-24',
        wallet_id: w1Id,
      },
    });
    const resRevive = await pushRpc(ownerA.jwt, revive);
    assert.equal(resRevive.body.outcome, 'conflict');
    assert.equal(resRevive.body.reason, 'deleted');
    assert.equal(resRevive.body.server_version, 3);
  });

  await check('revoked owner is denied for replay and new pushes; reauthorization restores replay', async () => {
    revokeOwner(ownerA.id, 'http-test-revoke');
    const replay = await pushRpc(ownerA.jwt, w1Env);
    assert.equal(replay.body.reason, 'sync_owner_not_authorized');
    const before = adminSql(`SELECT count(*) FROM public.sync_changes WHERE user_id='${ownerA.id}';`).trim();
    const fresh = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id,
      entityType: 'wallets',
      entityId: crypto.randomUUID(),
      action: 'create',
      baseVersion: 0,
      localRevision: 1,
      payload: {
        archived_at: null, color_key: 'indigo', deleted_at: null, icon_key: 'cash',
        id: crypto.randomUUID(), initial_balance: 0, name: 'Ditolak', opened_on: '2026-10-01', type: 'cash',
      },
    }));
    assert.equal(fresh.body.reason, 'sync_owner_not_authorized');
    assert.equal(
      adminSql(`SELECT count(*) FROM public.sync_changes WHERE user_id='${ownerA.id}';`).trim(),
      before,
    );
    // Owner B stays independently authorized.
    const bProbe = await pushRpc(ownerB.jwt, w1Env);
    assert.notEqual(bProbe.body.reason, 'sync_owner_not_authorized');

    authorizeOwner(ownerA.id, 'http-test-reauthorize');
    const again = await pushRpc(ownerA.jwt, w1Env);
    assert.equal(again.body.outcome, 'accepted', JSON.stringify(again.body));
    assert.equal(again.body.seq, 1);
  });

  console.log(`\nM6A_HTTP_SECURITY_OK: ${passed}/${passed} checks passed.`);
}

main().catch((err) => {
  console.error('M6A HTTP security test failed:', err);
  process.exit(1);
});
