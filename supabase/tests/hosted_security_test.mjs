#!/usr/bin/env node
/**
 * CashFlow M5A — Hosted Staging Security Regression Harness.
 *
 * Strictly scoped to allowlisted staging project references and gated by an
 * explicit opt-in flag so it can NEVER accidentally target a production project.
 *
 * Security design:
 * - Modern Supabase headers:
 *     - Anonymous calls: `apikey: <publishable_key>` (no Authorization header)
 *     - Authenticated calls: `apikey: <publishable_key>` + `Authorization: Bearer <user_jwt>`
 *     - Administrative fixture setup & exact-ID cleanup ONLY: `apikey: <secret_key>`
 * - Administrative secret key is NEVER used to prove RLS; all security checks run
 *   strictly as `anon` or real GoTrue-authenticated `Owner A` / `Owner B` JWTs.
 * - Tracks every created QA user UUID and synthetic fixture ID in an explicit
 *   run-scoped inventory and deletes ONLY those exact IDs in reverse FK order
 *   inside a `finally` block (never TRUNCATE, DROP, or unscoped DELETE).
 * - Never prints keys, passwords, tokens, JWTs, or full connection strings.
 */

import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';

const ALLOWED_STAGING_REFS = new Set(['ccbskebmstxblwzcgaua']);

const optIn = process.env.CASHFLOW_HOSTED_STAGING_OPT_IN || '';
const projectRef = (process.env.SUPABASE_PROJECT_REF || '').trim();
const baseUrl = (process.env.SUPABASE_URL || '').replace(/\/$/, '');
const publishableKey = process.env.SUPABASE_PUBLISHABLE_KEY || '';
const secretKey = process.env.SUPABASE_SECRET_KEY || '';
const dbUrl = process.env.SUPABASE_DB_URL || '';
const supabaseBin = process.env.SUPABASE_CLI_BIN || '';

if (optIn !== 'YES') {
  console.error(
    'Refusing to run hosted security test without explicit opt-in: set CASHFLOW_HOSTED_STAGING_OPT_IN=YES.',
  );
  process.exit(2);
}

if (!ALLOWED_STAGING_REFS.has(projectRef)) {
  console.error(
    `Refusing to run: project ref "${projectRef || '<empty>'}" is not in ALLOWED_STAGING_REFS.`,
  );
  process.exit(2);
}

const expectedUrl = `https://${projectRef}.supabase.co`;
if (baseUrl !== expectedUrl) {
  console.error(
    `Refusing to run: SUPABASE_URL must exactly match "${expectedUrl}".`,
  );
  process.exit(2);
}

if (!publishableKey.startsWith('sb_publishable_') || !secretKey.startsWith('sb_secret_')) {
  console.error(
    'Missing or invalid modern Supabase API keys (expected sb_publishable_... and sb_secret_...).',
  );
  process.exit(2);
}

const TABLES = [
  'profiles',
  'wallets',
  'categories',
  'transactions',
  'transfers',
  'budgets',
  'safe_to_spend_configs',
  'safe_to_spend_wallets',
  'sync_counters',
  'sync_changes',
  'sync_operation_receipts',
];

const runId = crypto.randomBytes(6).toString('hex');
const ts = '2026-11-24T05:30:00.000Z';

function sanitizeText(text) {
  let out = String(text ?? '');
  for (const sensitive of [publishableKey, secretKey, dbUrl]) {
    if (sensitive && out.includes(sensitive)) {
      out = out.split(sensitive).join('[REDACTED]');
    }
  }
  out = out.replace(/postgresql:\/\/[^\s'"]+/gi, '[REDACTED_DB_URL]');
  out = out.replace(/eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g, '[REDACTED_JWT]');
  return out;
}

function sqlLiteral(val) {
  if (val === null || val === undefined) return 'NULL';
  if (typeof val === 'number') return String(val);
  if (typeof val === 'boolean') return val ? 'true' : 'false';
  if (typeof val === 'object') {
    return `'${JSON.stringify(val).replace(/'/g, "''")}'::jsonb`;
  }
  return `'${String(val).replace(/'/g, "''")}'`;
}

function runAdminSql(sql) {
  if (!dbUrl || !supabaseBin) {
    throw new Error('SUPABASE_DB_URL and SUPABASE_CLI_BIN are required for SQL administrative fixture management.');
  }
  try {
    execFileSync(supabaseBin, ['db', 'query', `--remote=${dbUrl}`, '--yes', sql], {
      stdio: ['ignore', 'pipe', 'pipe'],
      encoding: 'utf8',
    });
  } catch (err) {
    throw new Error(
      `Admin SQL execution failed: ${sanitizeText(err?.stderr || err?.message || err)}`,
    );
  }
}

let passed = 0;
async function check(name, fn) {
  try {
    await fn();
    passed += 1;
    console.log(`ok ${passed} - ${name}`);
  } catch (err) {
    throw new Error(`${name}: ${sanitizeText(err?.message || err)}`);
  }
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

// Modern Supabase header conventions:
// - Publishable & secret keys go on `apikey` ONLY.
// - User session JWT goes on `Authorization: Bearer <jwt>` alongside `apikey`.
const anonHeaders = (extra = {}) => ({
  apikey: publishableKey,
  ...extra,
});

const userHeaders = (jwt, extra = {}) => ({
  apikey: publishableKey,
  Authorization: `Bearer ${jwt}`,
  ...extra,
});

const adminHeaders = (extra = {}) => ({
  apikey: secretKey,
  ...extra,
});

function assertPgPermissionDenied(res, label) {
  assert.ok(
    res.status === 401 || res.status === 403,
    `${label}: expected HTTP 401/403, got ${res.status} (${sanitizeText(JSON.stringify(res.body))})`,
  );
  assert.ok(
    res.body && typeof res.body === 'object' && res.body.code === '42501',
    `${label}: expected PostgreSQL SQLSTATE 42501 permission denied, got ${sanitizeText(JSON.stringify(res.body))}`,
  );
}

// Explicit inventory of every resource created by THIS run for exact-ID cleanup.
const inventory = {
  users: [], // { label, id }
  fixtures: {
    sync_operation_receipts: [], // { user_id, operation_id }
    sync_changes: [], // { user_id, seq }
    sync_counters: [], // { user_id }
    safe_to_spend_wallets: [], // { user_id, config_id, wallet_id }
    safe_to_spend_configs: [], // { id }
    budgets: [], // { id }
    transfers: [], // { id }
    transactions: [], // { id }
    categories: [], // { id }
    wallets: [], // { id }
    profiles: [], // { id }
  },
};

async function createQaUser(label) {
  const email = `qa-m5a-${label.toLowerCase()}-${runId}@cashflow-staging.test`;
  const password = `Qa!${crypto.randomBytes(18).toString('base64url')}9`;
  const created = await httpJson('/auth/v1/admin/users', {
    method: 'POST',
    headers: adminHeaders(),
    body: { email, password, email_confirm: true },
  });
  assert.equal(
    created.status,
    200,
    `Admin QA user creation failed (${created.status}): ${sanitizeText(JSON.stringify(created.body))}`,
  );
  const userId = created.body.id;
  inventory.users.push({ label, id: userId });

  const signIn = await httpJson('/auth/v1/token?grant_type=password', {
    method: 'POST',
    headers: anonHeaders(),
    body: { email, password },
  });
  assert.equal(
    signIn.status,
    200,
    `QA user sign-in failed (${signIn.status}): ${sanitizeText(JSON.stringify(signIn.body))}`,
  );
  assert.ok(signIn.body?.access_token, 'GoTrue sign-in did not return an access_token JWT');
  return { label, id: userId, jwt: signIn.body.access_token };
}

const pendingSeedStatements = [];

async function adminSeed(table, row, keyRecord) {
  if (dbUrl && supabaseBin) {
    const cols = Object.keys(row);
    const vals = cols.map((c) => sqlLiteral(row[c]));
    pendingSeedStatements.push(
      `INSERT INTO public.${table} (${cols.join(', ')}) VALUES (${vals.join(', ')});`,
    );
    inventory.fixtures[table].push(keyRecord);
    return;
  }
  const res = await httpJson(`/rest/v1/${table}`, {
    method: 'POST',
    headers: adminHeaders({ Prefer: 'return=minimal' }),
    body: row,
  });
  assert.equal(
    res.status,
    201,
    `Admin fixture seed into ${table} failed (${res.status}): ${sanitizeText(JSON.stringify(res.body))}`,
  );
  inventory.fixtures[table].push(keyRecord);
}

function flushAdminSeeds() {
  if (pendingSeedStatements.length === 0) return;
  runAdminSql(`DO $m5a$\nBEGIN\n${pendingSeedStatements.join('\n')}\nEND $m5a$;`);
  pendingSeedStatements.length = 0;
}

function buildPayload(table, ownerId, f) {
  switch (table) {
    case 'profiles':
      return {
        id: crypto.randomUUID(),
        user_id: ownerId,
        display_name: 'Unauth Profile',
        created_at: ts,
        updated_at: ts,
        version: 1,
      };
    case 'wallets':
      return {
        id: crypto.randomUUID(),
        user_id: ownerId,
        name: 'Unauth Wallet',
        type: 'cash',
        initial_balance: 1000,
        opened_on: '2026-11-01',
        icon_key: 'cash',
        color_key: 'indigo',
        created_at: ts,
        updated_at: ts,
        version: 1,
      };
    case 'categories':
      return {
        id: crypto.randomUUID(),
        user_id: ownerId,
        name: 'Unauth Cat',
        kind: 'expense',
        icon_key: 'food',
        color_key: 'amber',
        created_at: ts,
        updated_at: ts,
        version: 1,
      };
    case 'transactions':
      return {
        id: crypto.randomUUID(),
        user_id: ownerId,
        wallet_id: f.w1,
        category_id: f.cExp,
        kind: 'expense',
        amount: 5000,
        occurred_at: ts,
        occurred_on: '2026-11-24',
        note: 'Unauth Tx',
        created_at: ts,
        updated_at: ts,
        version: 1,
      };
    case 'transfers':
      return {
        id: crypto.randomUUID(),
        user_id: ownerId,
        source_wallet_id: f.w1,
        destination_wallet_id: f.w2,
        amount: 5000,
        fee_amount: 0,
        fee_category_id: null,
        occurred_at: ts,
        occurred_on: '2026-11-24',
        note: 'Unauth Tf',
        created_at: ts,
        updated_at: ts,
        version: 1,
      };
    case 'budgets':
      return {
        id: crypto.randomUUID(),
        user_id: ownerId,
        category_id: f.cExp,
        period_start: '2026-12-01',
        limit_amount: 500000,
        created_at: ts,
        updated_at: ts,
        version: 1,
      };
    case 'safe_to_spend_configs':
      return {
        id: crypto.randomUUID(),
        user_id: ownerId,
        selection_mode: 'all_active',
        planned_obligations: 0,
        emergency_reserve: 0,
        next_income_on: '2026-12-04',
        created_at: ts,
        updated_at: ts,
        version: 1,
      };
    case 'safe_to_spend_wallets':
      return {
        user_id: ownerId,
        config_id: f.sts,
        wallet_id: f.w2,
      };
    case 'sync_counters':
      return {
        user_id: ownerId,
        last_seq: 99,
      };
    case 'sync_changes':
      return {
        user_id: ownerId,
        seq: 99,
        entity_type: 'wallets',
        entity_id: f.w1,
        version: 2,
        payload: { spoof: true },
        committed_at: ts,
      };
    case 'sync_operation_receipts':
      return {
        user_id: ownerId,
        operation_id: crypto.randomUUID(),
        payload_hash: 'c'.repeat(64),
        outcome: 'accepted',
        entity_type: 'wallets',
        entity_id: f.w1,
        server_version: 2,
        response: { spoof: true },
        created_at: ts,
      };
    default:
      throw new Error(`Unknown table ${table}`);
  }
}

function buildUpdateBody(table) {
  switch (table) {
    case 'profiles':
      return { display_name: 'Tampered' };
    case 'wallets':
      return { initial_balance: 999999 };
    case 'categories':
      return { name: 'Tampered' };
    case 'transactions':
      return { amount: 1 };
    case 'transfers':
      return { amount: 1 };
    case 'budgets':
      return { limit_amount: 1 };
    case 'safe_to_spend_configs':
      return { planned_obligations: 1 };
    case 'safe_to_spend_wallets':
      return { wallet_id: crypto.randomUUID() };
    case 'sync_counters':
      return { last_seq: 999 };
    case 'sync_changes':
      return { payload: { tampered: true } };
    case 'sync_operation_receipts':
      return { outcome: 'rejected' };
    default:
      throw new Error(`Unknown table ${table}`);
  }
}

function buildFilterQuery(table, ownerId, f) {
  switch (table) {
    case 'profiles':
      return `id=eq.${f.profile}`;
    case 'wallets':
      return `id=eq.${f.w1}`;
    case 'categories':
      return `id=eq.${f.cExp}`;
    case 'transactions':
      return `id=eq.${f.tx}`;
    case 'transfers':
      return `id=eq.${f.tf}`;
    case 'budgets':
      return `id=eq.${f.budget}`;
    case 'safe_to_spend_configs':
      return `id=eq.${f.sts}`;
    case 'safe_to_spend_wallets':
      return `user_id=eq.${ownerId}&config_id=eq.${f.sts}&wallet_id=eq.${f.w1}`;
    case 'sync_counters':
      return `user_id=eq.${ownerId}`;
    case 'sync_changes':
      return `user_id=eq.${ownerId}&seq=eq.1`;
    case 'sync_operation_receipts':
      return `user_id=eq.${ownerId}&operation_id=eq.${f.op}`;
    default:
      throw new Error(`Unknown table ${table}`);
  }
}

function makeFixtureIds(hashChar) {
  return {
    profile: crypto.randomUUID(),
    w1: crypto.randomUUID(),
    w2: crypto.randomUUID(),
    cExp: crypto.randomUUID(),
    cFee: crypto.randomUUID(),
    tx: crypto.randomUUID(),
    tf: crypto.randomUUID(),
    budget: crypto.randomUUID(),
    sts: crypto.randomUUID(),
    op: crypto.randomUUID(),
    hash: hashChar.repeat(64),
  };
}

const fA = makeFixtureIds('a');
const fB = makeFixtureIds('b');

let ownerA = null;
let ownerB = null;
let cleanupErrors = [];

console.log(`Starting M5A Hosted Security Verification (run=${runId}, ref=${projectRef})`);

try {
  // Administrative setup ONLY (never used to prove client RLS).
  ownerA = await createQaUser('OwnerA');
  ownerB = await createQaUser('OwnerB');

  for (const [owner, f] of [
    [ownerA, fA],
    [ownerB, fB],
  ]) {
    await adminSeed(
      'profiles',
      {
        id: f.profile,
        user_id: owner.id,
        display_name: `${owner.label} QA`,
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
      { id: f.profile },
    );
    await adminSeed(
      'wallets',
      {
        id: f.w1,
        user_id: owner.id,
        name: `${owner.label} BCA`,
        type: 'bank',
        initial_balance: 2000000,
        opened_on: '2026-10-01',
        icon_key: 'bank',
        color_key: 'indigo',
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
      { id: f.w1 },
    );
    await adminSeed(
      'wallets',
      {
        id: f.w2,
        user_id: owner.id,
        name: `${owner.label} DANA`,
        type: 'ewallet',
        initial_balance: 500000,
        opened_on: '2026-10-01',
        icon_key: 'wallet',
        color_key: 'green',
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
      { id: f.w2 },
    );
    await adminSeed(
      'categories',
      {
        id: f.cExp,
        user_id: owner.id,
        name: `${owner.label} Makanan`,
        kind: 'expense',
        icon_key: 'food',
        color_key: 'amber',
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
      { id: f.cExp },
    );
    await adminSeed(
      'categories',
      {
        id: f.cFee,
        user_id: owner.id,
        name: 'Biaya transfer',
        kind: 'expense',
        icon_key: 'transfer',
        color_key: 'indigo',
        system_key: 'transfer_fee',
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
      { id: f.cFee },
    );
    await adminSeed(
      'transactions',
      {
        id: f.tx,
        user_id: owner.id,
        wallet_id: f.w1,
        category_id: f.cExp,
        kind: 'expense',
        amount: 35000,
        occurred_at: ts,
        occurred_on: '2026-11-24',
        note: `${owner.label} private note`,
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
      { id: f.tx },
    );
    await adminSeed(
      'transfers',
      {
        id: f.tf,
        user_id: owner.id,
        source_wallet_id: f.w1,
        destination_wallet_id: f.w2,
        amount: 100000,
        fee_amount: 2500,
        fee_category_id: f.cFee,
        occurred_at: ts,
        occurred_on: '2026-11-24',
        note: `${owner.label} transfer`,
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
      { id: f.tf },
    );
    await adminSeed(
      'budgets',
      {
        id: f.budget,
        user_id: owner.id,
        category_id: f.cExp,
        period_start: '2026-11-01',
        limit_amount: 600000,
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
      { id: f.budget },
    );
    await adminSeed(
      'safe_to_spend_configs',
      {
        id: f.sts,
        user_id: owner.id,
        selection_mode: 'selected',
        planned_obligations: 500000,
        emergency_reserve: 200000,
        next_income_on: '2026-12-04',
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
      { id: f.sts },
    );
    await adminSeed(
      'safe_to_spend_wallets',
      {
        user_id: owner.id,
        config_id: f.sts,
        wallet_id: f.w1,
      },
      { user_id: owner.id, config_id: f.sts, wallet_id: f.w1 },
    );
    await adminSeed(
      'sync_counters',
      { user_id: owner.id, last_seq: 1 },
      { user_id: owner.id },
    );
    await adminSeed(
      'sync_changes',
      {
        user_id: owner.id,
        seq: 1,
        entity_type: 'wallets',
        entity_id: f.w1,
        version: 1,
        payload: { owner: owner.label },
        committed_at: ts,
      },
      { user_id: owner.id, seq: 1 },
    );
    await adminSeed(
      'sync_operation_receipts',
      {
        user_id: owner.id,
        operation_id: f.op,
        payload_hash: f.hash,
        outcome: 'accepted',
        entity_type: 'wallets',
        entity_id: f.w1,
        server_version: 1,
        response: { status: 'accepted' },
        created_at: ts,
      },
      { user_id: owner.id, operation_id: f.op },
    );
  }
  flushAdminSeeds();

  // ==========================================================================
  // Section 5: Anonymous Security Tests across ALL 11 tables (55 tests)
  // ==========================================================================
  for (const table of TABLES) {
    const filterA = buildFilterQuery(table, ownerA.id, fA);
    const insertBody = buildPayload(table, ownerA.id, fA);
    const updateBody = buildUpdateBody(table);

    await check(`anon SELECT denied (42501) on ${table}`, async () => {
      const res = await httpJson(`/rest/v1/${table}?select=*`, {
        headers: anonHeaders(),
      });
      assertPgPermissionDenied(res, `anon SELECT ${table}`);
    });

    await check(`anon INSERT denied (42501) on ${table}`, async () => {
      const res = await httpJson(`/rest/v1/${table}`, {
        method: 'POST',
        headers: anonHeaders(),
        body: insertBody,
      });
      assertPgPermissionDenied(res, `anon INSERT ${table}`);
    });

    await check(`anon UPDATE denied (42501) on ${table}`, async () => {
      const res = await httpJson(`/rest/v1/${table}?${filterA}`, {
        method: 'PATCH',
        headers: anonHeaders(),
        body: updateBody,
      });
      assertPgPermissionDenied(res, `anon UPDATE ${table}`);
    });

    await check(`anon DELETE denied (42501) on ${table}`, async () => {
      const res = await httpJson(`/rest/v1/${table}?${filterA}`, {
        method: 'DELETE',
        headers: anonHeaders(),
      });
      assertPgPermissionDenied(res, `anon DELETE ${table}`);
    });

    await check(`anon UPSERT denied (42501) on ${table}`, async () => {
      const res = await httpJson(`/rest/v1/${table}`, {
        method: 'POST',
        headers: anonHeaders({ Prefer: 'resolution=merge-duplicates' }),
        body: insertBody,
      });
      assertPgPermissionDenied(res, `anon UPSERT ${table}`);
    });
  }

  // ==========================================================================
  // Section 6: Authenticated Owner Isolation across ALL 11 tables (44 tests)
  // ==========================================================================
  for (const table of TABLES) {
    const expectedCount = table === 'wallets' || table === 'categories' ? 2 : 1;

    await check(`Owner A positive-control GET isolated on ${table}`, async () => {
      const res = await httpJson(`/rest/v1/${table}?select=*`, {
        headers: userHeaders(ownerA.jwt),
      });
      assert.equal(res.status, 200, `Owner A GET ${table} failed (${res.status})`);
      assert.equal(res.body.length, expectedCount, `Owner A expected ${expectedCount} rows in ${table}`);
      for (const row of res.body) {
        assert.equal(row.user_id, ownerA.id);
      }
    });

    await check(`Owner B positive-control GET isolated on ${table}`, async () => {
      const res = await httpJson(`/rest/v1/${table}?select=*`, {
        headers: userHeaders(ownerB.jwt),
      });
      assert.equal(res.status, 200, `Owner B GET ${table} failed (${res.status})`);
      assert.equal(res.body.length, expectedCount, `Owner B expected ${expectedCount} rows in ${table}`);
      for (const row of res.body) {
        assert.equal(row.user_id, ownerB.id);
      }
    });

    await check(`Owner A direct lookup of Owner B row returns [] on ${table}`, async () => {
      const res = await httpJson(
        `/rest/v1/${table}?${buildFilterQuery(table, ownerB.id, fB)}`,
        { headers: userHeaders(ownerA.jwt) },
      );
      assert.equal(res.status, 200);
      assert.deepEqual(res.body, []);
    });

    await check(`Owner B direct lookup of Owner A row returns [] on ${table}`, async () => {
      const res = await httpJson(
        `/rest/v1/${table}?${buildFilterQuery(table, ownerA.id, fA)}`,
        { headers: userHeaders(ownerB.jwt) },
      );
      assert.equal(res.status, 200);
      assert.deepEqual(res.body, []);
    });
  }

  // ==========================================================================
  // Section 7: Unauthorized Mutation Tests — Owner A & Owner B across ALL 11 tables
  // ==========================================================================
  for (const [actor, actorF, other, otherF] of [
    [ownerA, fA, ownerB, fB],
    [ownerB, fB, ownerA, fA],
  ]) {
    for (const table of TABLES) {
      const ownInsert = buildPayload(table, actor.id, actorF);
      const spoofInsert = buildPayload(table, other.id, otherF);
      const updateBody = buildUpdateBody(table);
      const ownFilter = buildFilterQuery(table, actor.id, actorF);
      const otherFilter = buildFilterQuery(table, other.id, otherF);

      await check(`${actor.label} direct INSERT (own user_id) denied on ${table}`, async () => {
        const res = await httpJson(`/rest/v1/${table}`, {
          method: 'POST',
          headers: userHeaders(actor.jwt),
          body: ownInsert,
        });
        assertPgPermissionDenied(res, `${actor.label} INSERT own ${table}`);
      });

      await check(`${actor.label} spoofed INSERT (${other.label} user_id) denied on ${table}`, async () => {
        const res = await httpJson(`/rest/v1/${table}`, {
          method: 'POST',
          headers: userHeaders(actor.jwt),
          body: spoofInsert,
        });
        assertPgPermissionDenied(res, `${actor.label} spoof INSERT ${table}`);
      });

      await check(`${actor.label} direct UPDATE (own row) denied on ${table}`, async () => {
        const res = await httpJson(`/rest/v1/${table}?${ownFilter}`, {
          method: 'PATCH',
          headers: userHeaders(actor.jwt),
          body: updateBody,
        });
        assertPgPermissionDenied(res, `${actor.label} UPDATE own ${table}`);
      });

      await check(`${actor.label} direct UPDATE (${other.label} row) denied on ${table}`, async () => {
        const res = await httpJson(`/rest/v1/${table}?${otherFilter}`, {
          method: 'PATCH',
          headers: userHeaders(actor.jwt),
          body: updateBody,
        });
        assertPgPermissionDenied(res, `${actor.label} UPDATE foreign ${table}`);
      });

      await check(`${actor.label} direct DELETE (own row) denied on ${table}`, async () => {
        const res = await httpJson(`/rest/v1/${table}?${ownFilter}`, {
          method: 'DELETE',
          headers: userHeaders(actor.jwt),
        });
        assertPgPermissionDenied(res, `${actor.label} DELETE own ${table}`);
      });

      await check(`${actor.label} direct DELETE (${other.label} row) denied on ${table}`, async () => {
        const res = await httpJson(`/rest/v1/${table}?${otherFilter}`, {
          method: 'DELETE',
          headers: userHeaders(actor.jwt),
        });
        assertPgPermissionDenied(res, `${actor.label} DELETE foreign ${table}`);
      });

      await check(`${actor.label} direct UPSERT (own & ${other.label}) denied on ${table}`, async () => {
        const resOwn = await httpJson(`/rest/v1/${table}`, {
          method: 'POST',
          headers: userHeaders(actor.jwt, { Prefer: 'resolution=merge-duplicates' }),
          body: ownInsert,
        });
        assertPgPermissionDenied(resOwn, `${actor.label} UPSERT own ${table}`);

        const resOther = await httpJson(`/rest/v1/${table}`, {
          method: 'POST',
          headers: userHeaders(actor.jwt, { Prefer: 'resolution=merge-duplicates' }),
          body: spoofInsert,
        });
        assertPgPermissionDenied(resOther, `${actor.label} UPSERT foreign ${table}`);
      });
    }
  }

  // Verify fixtures are completely unchanged after all unauthorized mutation attempts
  await check('Owner A & B fixtures remain completely unchanged after unauthorized requests', async () => {
    const aTx = await httpJson(`/rest/v1/transactions?id=eq.${fA.tx}`, {
      headers: userHeaders(ownerA.jwt),
    });
    assert.equal(aTx.status, 200);
    assert.equal(aTx.body.length, 1);
    assert.equal(aTx.body[0].amount, 35000);
    assert.equal(aTx.body[0].version, 1);

    const bTx = await httpJson(`/rest/v1/transactions?id=eq.${fB.tx}`, {
      headers: userHeaders(ownerB.jwt),
    });
    assert.equal(bTx.status, 200);
    assert.equal(bTx.body.length, 1);
    assert.equal(bTx.body[0].amount, 35000);
    assert.equal(bTx.body[0].version, 1);

    const aCounter = await httpJson(`/rest/v1/sync_counters?user_id=eq.${ownerA.id}`, {
      headers: userHeaders(ownerA.jwt),
    });
    assert.equal(aCounter.status, 200);
    assert.equal(aCounter.body[0].last_seq, 1);
  });

  // ==========================================================================
  // Section 9: Hosted Platform Compatibility — public.rls_auto_enable() non-callable RPC
  // ==========================================================================
  await check('Platform event trigger public.rls_auto_enable() is not callable via anon RPC', async () => {
    const res = await httpJson('/rest/v1/rpc/rls_auto_enable', {
      method: 'POST',
      headers: anonHeaders(),
      body: {},
    });
    assert.ok(
      res.status >= 400 && res.status < 500,
      `Expected 4xx when calling event_trigger via RPC, got ${res.status}`,
    );
  });

  await check('Platform event trigger public.rls_auto_enable() is not callable via authenticated RPC', async () => {
    const res = await httpJson('/rest/v1/rpc/rls_auto_enable', {
      method: 'POST',
      headers: userHeaders(ownerA.jwt),
      body: {},
    });
    assert.ok(
      res.status >= 400 && res.status < 500,
      `Expected 4xx when calling event_trigger via authenticated RPC, got ${res.status}`,
    );
  });

  console.log(`\nHOSTED HTTP SECURITY SUITE SUMMARY: ${passed} checks passed (run=${runId}).`);
} finally {
  // Exact-ID cleanup in strict reverse foreign-key dependency order.
  const cleanupSteps = [
    [
      'sync_operation_receipts',
      (k) => `user_id=eq.${k.user_id}&operation_id=eq.${k.operation_id}`,
      (k) =>
        `DELETE FROM public.sync_operation_receipts WHERE user_id = ${sqlLiteral(k.user_id)} AND operation_id = ${sqlLiteral(k.operation_id)};`,
    ],
    [
      'sync_changes',
      (k) => `user_id=eq.${k.user_id}&seq=eq.${k.seq}`,
      (k) =>
        `DELETE FROM public.sync_changes WHERE user_id = ${sqlLiteral(k.user_id)} AND seq = ${sqlLiteral(k.seq)};`,
    ],
    [
      'sync_counters',
      (k) => `user_id=eq.${k.user_id}`,
      (k) =>
        `DELETE FROM public.sync_counters WHERE user_id = ${sqlLiteral(k.user_id)};`,
    ],
    [
      'safe_to_spend_wallets',
      (k) => `user_id=eq.${k.user_id}&config_id=eq.${k.config_id}&wallet_id=eq.${k.wallet_id}`,
      (k) =>
        `DELETE FROM public.safe_to_spend_wallets WHERE user_id = ${sqlLiteral(k.user_id)} AND config_id = ${sqlLiteral(k.config_id)} AND wallet_id = ${sqlLiteral(k.wallet_id)};`,
    ],
    [
      'safe_to_spend_configs',
      (k) => `id=eq.${k.id}`,
      (k) =>
        `DELETE FROM public.safe_to_spend_configs WHERE id = ${sqlLiteral(k.id)};`,
    ],
    [
      'budgets',
      (k) => `id=eq.${k.id}`,
      (k) => `DELETE FROM public.budgets WHERE id = ${sqlLiteral(k.id)};`,
    ],
    [
      'transfers',
      (k) => `id=eq.${k.id}`,
      (k) => `DELETE FROM public.transfers WHERE id = ${sqlLiteral(k.id)};`,
    ],
    [
      'transactions',
      (k) => `id=eq.${k.id}`,
      (k) => `DELETE FROM public.transactions WHERE id = ${sqlLiteral(k.id)};`,
    ],
    [
      'categories',
      (k) => `id=eq.${k.id}`,
      (k) => `DELETE FROM public.categories WHERE id = ${sqlLiteral(k.id)};`,
    ],
    [
      'wallets',
      (k) => `id=eq.${k.id}`,
      (k) => `DELETE FROM public.wallets WHERE id = ${sqlLiteral(k.id)};`,
    ],
    [
      'profiles',
      (k) => `id=eq.${k.id}`,
      (k) => `DELETE FROM public.profiles WHERE id = ${sqlLiteral(k.id)};`,
    ],
  ];

  if (dbUrl && supabaseBin) {
    const deleteStatements = [];
    for (const [table, , buildSql] of cleanupSteps) {
      for (const keyRecord of inventory.fixtures[table]) {
        deleteStatements.push(buildSql(keyRecord));
      }
    }
    if (deleteStatements.length > 0) {
      try {
        runAdminSql(`DO $m5a$\nBEGIN\n${deleteStatements.join('\n')}\nEND $m5a$;`);
      } catch (err) {
        cleanupErrors.push(`SQL fixture cleanup failed: ${sanitizeText(err?.message || err)}`);
        for (const [table] of cleanupSteps) {
          if (inventory.fixtures[table].length > 0) {
            cleanupErrors.push(
              `Remaining candidate IDs in ${table}: ${JSON.stringify(inventory.fixtures[table])}`,
            );
          }
        }
      }
    }
  } else {
    for (const [table, buildQuery] of cleanupSteps) {
      for (const keyRecord of inventory.fixtures[table]) {
        const q = buildQuery(keyRecord);
        const res = await httpJson(`/rest/v1/${table}?${q}`, {
          method: 'DELETE',
          headers: adminHeaders({ Prefer: 'return=minimal' }),
        });
        if (res.status < 200 || res.status >= 300) {
          cleanupErrors.push(`Failed cleanup ${table} (${JSON.stringify(keyRecord)}): HTTP ${res.status}`);
        }
      }
    }
  }

  for (const user of inventory.users) {
    const res = await httpJson(`/auth/v1/admin/users/${user.id}`, {
      method: 'DELETE',
      headers: adminHeaders(),
    });
    if (res.status < 200 || res.status >= 300) {
      cleanupErrors.push(`Failed cleanup auth.users (${user.label} ${user.id}): HTTP ${res.status}`);
    }
  }

  if (cleanupErrors.length > 0) {
    console.error('CLEANUP ERRORS DETECTED:');
    for (const line of cleanupErrors) {
      console.error(`  - ${sanitizeText(line)}`);
    }
    process.exitCode = 1;
  } else {
    console.log(
      `CLEANUP COMPLETE: deleted exact run=${runId} fixtures and ${inventory.users.length} temporary QA users.`,
    );
  }
}
