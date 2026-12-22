#!/usr/bin/env node
/**
 * CashFlow M6C — Real HTTP PostgREST Security & Protocol Verification for
 * `accept_remote` Conflict Resolution and Explicit Tombstone Restoration.
 *
 * Usage (disposable local stack only):
 *   eval "$(npx supabase status -o env)"
 *   SUPABASE_URL="$API_URL" \
 *   SUPABASE_PUBLISHABLE_KEY="$PUBLISHABLE_KEY" \
 *   SUPABASE_SECRET_KEY="$SECRET_KEY" \
 *   node supabase/tests/m6c_rpc_http_security_test.mjs
 */

import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';

const baseUrl = (process.env.SUPABASE_URL || '').replace(/\/$/, '');
const publishableKey = process.env.SUPABASE_PUBLISHABLE_KEY || '';
const secretKey = process.env.SUPABASE_SECRET_KEY || '';
const dbContainer = process.env.CASHFLOW_DB_CONTAINER || 'supabase_db_cashflow';

if (!baseUrl || !publishableKey || !secretKey) {
  console.error(
    'Missing required env vars: SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, SUPABASE_SECRET_KEY.',
  );
  process.exit(2);
}

const parsedUrl = new URL(baseUrl);
if (parsedUrl.hostname !== '127.0.0.1' && parsedUrl.hostname !== 'localhost') {
  console.error(`Refusing non-local host: ${parsedUrl.hostname}`);
  process.exit(2);
}

function compareUtf8Bytes(a, b) {
  return Buffer.compare(Buffer.from(a, 'utf8'), Buffer.from(b, 'utf8'));
}

function encodeCanonicalJson(value) {
  if (value === null) return 'null';
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  if (typeof value === 'number') return String(value);
  if (typeof value === 'string') return JSON.stringify(value);
  if (Array.isArray(value)) {
    return `[${value.map((v) => encodeCanonicalJson(v)).join(',')}]`;
  }
  const keys = Object.keys(value).sort(compareUtf8Bytes);
  return `{${keys
    .map((k) => `${JSON.stringify(k)}:${encodeCanonicalJson(value[k])}`)
    .join(',')}}`;
}

function buildEnvelope({
  operationId = crypto.randomUUID(),
  ownerId,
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
    protocol_version: 1,
  });
  const payloadHash = crypto
    .createHash('sha256')
    .update(canonical, 'utf8')
    .digest('hex');
  return {
    protocol_version: 1,
    operation_id: operationId,
    owner_id: ownerId,
    entity_type: entityType,
    entity_id: entityId,
    action,
    base_version: baseVersion,
    local_revision: localRevision,
    payload,
    payload_hash: payloadHash,
  };
}

function runLocalSql(sql) {
  return execFileSync(
    'docker',
    ['exec', '-i', dbContainer, 'psql', '-v', 'ON_ERROR_STOP=1', '-U', 'postgres', '-d', 'postgres', '-At'],
    { input: sql, encoding: 'utf8' },
  ).trim();
}

function authorizeOwner(userId, note) {
  runLocalSql(`SELECT cashflow_sync.authorize_sync_owner('${userId}'::uuid, '${note}');`);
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
  return { status: res.status, body: text ? JSON.parse(text) : null };
}

const adminHeaders = () => ({ apikey: secretKey, Authorization: `Bearer ${secretKey}` });
const anonHeaders = () => ({ apikey: publishableKey });
const userHeaders = (jwt) => ({ apikey: publishableKey, Authorization: `Bearer ${jwt}` });

async function createConfirmedUser(tag) {
  const suffix = crypto.randomBytes(6).toString('hex');
  const email = `m6c-http-${tag}-${suffix}@example.test`;
  const password = `CashFlow!${crypto.randomBytes(12).toString('hex')}`;
  const created = await httpJson('/auth/v1/admin/users', {
    method: 'POST',
    headers: adminHeaders(),
    body: { email, password, email_confirm: true },
  });
  assert.equal(created.status, 200);
  const signIn = await httpJson('/auth/v1/token?grant_type=password', {
    method: 'POST',
    headers: anonHeaders(),
    body: { email, password },
  });
  assert.equal(signIn.status, 200);
  return { id: created.body.id, jwt: signIn.body.access_token };
}

async function pushRpc(jwt, envelope) {
  return httpJson('/rest/v1/rpc/push_sync_operation', {
    method: 'POST',
    headers: userHeaders(jwt),
    body: { p_envelope: envelope },
  });
}

async function pullRpc(jwt, request) {
  return httpJson('/rest/v1/rpc/pull_sync_changes', {
    method: 'POST',
    headers: userHeaders(jwt),
    body: { p_request: request },
  });
}

let passed = 0;
async function check(name, fn) {
  try {
    await fn();
    passed++;
    console.log(`PASS [${passed}]: ${name}`);
  } catch (err) {
    console.error(`FAIL: ${name}`);
    console.error(err);
    process.exitCode = 1;
    throw err;
  }
}

async function main() {
  const ownerA = await createConfirmedUser('a');
  const ownerB = await createConfirmedUser('b');
  authorizeOwner(ownerA.id, 'm6c-http-owner-a');

  const walletId = crypto.randomUUID();
  const catId = crypto.randomUUID();
  const txId = crypto.randomUUID();
  const budgetId = crypto.randomUUID();

  // Seed wallet, category, transaction, and budget for Owner A
  for (const env of [
    buildEnvelope({
      ownerId: ownerA.id, entityType: 'wallets', entityId: walletId, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { archived_at: null, color_key: 'indigo', deleted_at: null, icon_key: 'cash', id: walletId, initial_balance: 500000, name: 'Tunai', opened_on: '2026-10-01', type: 'cash' },
    }),
    buildEnvelope({
      ownerId: ownerA.id, entityType: 'categories', entityId: catId, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { archived_at: null, color_key: 'amber', deleted_at: null, icon_key: 'food', id: catId, kind: 'expense', name: 'Makan', system_key: null },
    }),
    buildEnvelope({
      ownerId: ownerA.id, entityType: 'transactions', entityId: txId, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { amount: 35000, category_id: catId, deleted_at: null, id: txId, kind: 'expense', negative_balance_confirmed: false, note: 'Makan siang', occurred_at: 1795498200000, occurred_on: '2026-11-24', wallet_id: walletId },
    }),
    buildEnvelope({
      ownerId: ownerA.id, entityType: 'budgets', entityId: budgetId, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { category_id: catId, deleted_at: null, id: budgetId, limit_amount: 300000, period_start: '2026-11-01' },
    }),
  ]) {
    const r = await pushRpc(ownerA.jwt, env);
    assert.equal(r.status, 200);
    assert.equal(r.body.outcome, 'accepted');
  }

  await check('unallowlisted Owner B is denied accept_remote over HTTP (and pull HTTP 403)', async () => {
    const pushRes = await pushRpc(ownerB.jwt, buildEnvelope({
      ownerId: ownerB.id, entityType: 'transactions', entityId: txId, action: 'accept_remote', baseVersion: 1, localRevision: 2,
      payload: { id: txId },
    }));
    assert.equal(pushRes.status, 200);
    assert.equal(pushRes.body.outcome, 'rejected');
    assert.equal(pushRes.body.reason, 'sync_owner_not_authorized');

    const pullRes = await pullRpc(ownerB.jwt, {
      protocol_version: 1, owner_id: ownerB.id, cursor: 0, high_water: null, page_size: 20,
    });
    assert.equal(pullRes.status, 403);
    assert.equal(pullRes.body.message, 'sync_owner_not_authorized');
  });

  const acceptOpId = crypto.randomUUID();
  const acceptV1Env = buildEnvelope({
    operationId: acceptOpId,
    ownerId: ownerA.id,
    entityType: 'transactions',
    entityId: txId,
    action: 'accept_remote',
    baseVersion: 1,
    localRevision: 2,
    payload: { id: txId },
  });

  await check('accept_remote returns accepted with seq=null, exact snapshot, and zero counter/journal increment', async () => {
    const res = await pushRpc(ownerA.jwt, acceptV1Env);
    assert.equal(res.status, 200);
    assert.equal(res.body.outcome, 'accepted');
    assert.equal(res.body.server_version, 1);
    assert.equal(res.body.seq, null);
    assert.equal(res.body.server_snapshot.amount, 35000);

    const pull = await pullRpc(ownerA.jwt, {
      protocol_version: 1, owner_id: ownerA.id, cursor: 0, high_water: null, page_size: 50,
    });
    assert.equal(pull.status, 200);
    assert.equal(pull.body.high_water, 4);
    assert.equal(pull.body.entries.length, 4);
  });

  await check('accept_remote exact replay returns cached receipt even after entity moves to v2, while new stale accept_remote returns conflict', async () => {
    const upd = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'transactions', entityId: txId, action: 'update', baseVersion: 1, localRevision: 2,
      payload: { amount: 42000, category_id: catId, deleted_at: null, id: txId, kind: 'expense', negative_balance_confirmed: false, note: 'Makan v2', occurred_at: 1795498200000, occurred_on: '2026-11-24', wallet_id: walletId },
    }));
    assert.equal(upd.status, 200);
    assert.equal(upd.body.outcome, 'accepted');
    assert.equal(upd.body.server_version, 2);

    const replay = await pushRpc(ownerA.jwt, acceptV1Env);
    assert.equal(replay.status, 200);
    assert.equal(replay.body.outcome, 'accepted');
    assert.equal(replay.body.server_version, 1);
    assert.equal(replay.body.seq, null);

    const stale = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'transactions', entityId: txId, action: 'accept_remote', baseVersion: 1, localRevision: 3,
      payload: { id: txId },
    }));
    assert.equal(stale.status, 200);
    assert.equal(stale.body.outcome, 'conflict');
    assert.equal(stale.body.reason, 'version');
    assert.equal(stale.body.server_version, 2);
    assert.equal(stale.body.server_snapshot.amount, 42000);
  });

  await check('cross-owner accept_remote from authorized Owner B returns entity_not_found with null snapshot', async () => {
    authorizeOwner(ownerB.id, 'm6c-http-owner-b');
    const res = await pushRpc(ownerB.jwt, buildEnvelope({
      ownerId: ownerB.id, entityType: 'transactions', entityId: txId, action: 'accept_remote', baseVersion: 2, localRevision: 2,
      payload: { id: txId },
    }));
    assert.equal(res.status, 200);
    assert.equal(res.body.outcome, 'rejected');
    assert.equal(res.body.reason, 'entity_not_found');
    assert.equal(res.body.server_snapshot, null);
  });

  await check('transactions stale delete update returns deleted conflict while exact version-matched restore succeeds and journals', async () => {
    const del = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'transactions', entityId: txId, action: 'delete', baseVersion: 2, localRevision: 3,
      payload: { amount: 42000, category_id: catId, deleted_at: 1732426500000, id: txId, kind: 'expense', negative_balance_confirmed: false, note: 'Makan v2', occurred_at: 1795498200000, occurred_on: '2026-11-24', wallet_id: walletId },
    }));
    assert.equal(del.body.outcome, 'accepted');
    assert.equal(del.body.server_version, 3);

    const staleRestore = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'transactions', entityId: txId, action: 'update', baseVersion: 2, localRevision: 4,
      payload: { amount: 46000, category_id: catId, deleted_at: null, id: txId, kind: 'expense', negative_balance_confirmed: false, note: 'Stale', occurred_at: 1795498200000, occurred_on: '2026-11-24', wallet_id: walletId },
    }));
    assert.equal(staleRestore.body.outcome, 'conflict');
    assert.equal(staleRestore.body.reason, 'deleted');
    assert.equal(staleRestore.body.server_version, 3);

    const restore = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'transactions', entityId: txId, action: 'update', baseVersion: 3, localRevision: 5,
      payload: { amount: 46000, category_id: catId, deleted_at: null, id: txId, kind: 'expense', negative_balance_confirmed: false, note: 'Restored', occurred_at: 1795498200000, occurred_on: '2026-11-24', wallet_id: walletId },
    }));
    assert.equal(restore.status, 200);
    assert.equal(restore.body.outcome, 'accepted');
    assert.equal(restore.body.server_version, 4);
    assert.equal(restore.body.server_snapshot.deleted_at, null);
    assert.equal(restore.body.server_snapshot.amount, 46000);
  });

  await check('budgets explicit tombstone restore succeeds and rejects competing active budget with unique conflict', async () => {
    const del = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'budgets', entityId: budgetId, action: 'delete', baseVersion: 1, localRevision: 2,
      payload: { category_id: catId, deleted_at: 1732426500000, id: budgetId, limit_amount: 300000, period_start: '2026-11-01' },
    }));
    assert.equal(del.body.server_version, 2);

    const restore = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'budgets', entityId: budgetId, action: 'update', baseVersion: 2, localRevision: 3,
      payload: { category_id: catId, deleted_at: null, id: budgetId, limit_amount: 350000, period_start: '2026-11-01' },
    }));
    assert.equal(restore.body.outcome, 'accepted');
    assert.equal(restore.body.server_version, 3);
    assert.equal(restore.body.server_snapshot.deleted_at, null);

    const del2 = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'budgets', entityId: budgetId, action: 'delete', baseVersion: 3, localRevision: 4,
      payload: { category_id: catId, deleted_at: 1732426600000, id: budgetId, limit_amount: 350000, period_start: '2026-11-01' },
    }));
    assert.equal(del2.body.server_version, 4);

    const competingId = crypto.randomUUID();
    const comp = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'budgets', entityId: competingId, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { category_id: catId, deleted_at: null, id: competingId, limit_amount: 500000, period_start: '2026-11-01' },
    }));
    assert.equal(comp.body.outcome, 'accepted');

    const restoreBlocked = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'budgets', entityId: budgetId, action: 'update', baseVersion: 4, localRevision: 5,
      payload: { category_id: catId, deleted_at: null, id: budgetId, limit_amount: 360000, period_start: '2026-11-01' },
    }));
    assert.equal(restoreBlocked.body.outcome, 'conflict');
    assert.equal(restoreBlocked.body.reason, 'unique');
    assert.equal(restoreBlocked.body.existing_entity_id, competingId);
  });

  await check('non-restorable tombstoned wallet remains denied over HTTP even at exact version', async () => {
    const tempWalletId = crypto.randomUUID();
    const c = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'wallets', entityId: tempWalletId, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { archived_at: null, color_key: 'red', deleted_at: null, icon_key: 'wallet', id: tempWalletId, initial_balance: 0, name: 'Temp', opened_on: '2026-10-01', type: 'ewallet' },
    }));
    assert.equal(c.body.outcome, 'accepted');
    const d = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'wallets', entityId: tempWalletId, action: 'delete', baseVersion: 1, localRevision: 2,
      payload: { archived_at: null, color_key: 'red', deleted_at: 1732426700000, icon_key: 'wallet', id: tempWalletId, initial_balance: 0, name: 'Temp', opened_on: '2026-10-01', type: 'ewallet' },
    }));
    assert.equal(d.body.server_version, 2);
    const rev = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'wallets', entityId: tempWalletId, action: 'update', baseVersion: 2, localRevision: 3,
      payload: { archived_at: null, color_key: 'red', deleted_at: null, icon_key: 'wallet', id: tempWalletId, initial_balance: 0, name: 'Revived', opened_on: '2026-10-01', type: 'ewallet' },
    }));
    assert.equal(rev.body.outcome, 'conflict');
    assert.equal(rev.body.reason, 'deleted');
  });

  console.log(`\nM6C_HTTP_SECURITY_OK: ${passed}/${passed} checks passed.`);
}

main().catch((err) => {
  console.error('M6C HTTP security test failed:', err);
  process.exit(1);
});
