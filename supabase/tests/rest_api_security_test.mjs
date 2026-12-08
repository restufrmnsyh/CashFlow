#!/usr/bin/env node
/**
 * CashFlow M5A — Real PostgREST & GoTrue HTTP API Security Regression Suite.
 *
 * Verifies anonymous denial, cross-owner isolation, owner spoofing rejection,
 * and direct INSERT/UPDATE/DELETE/UPSERT denial over the real Supabase HTTP
 * Data API (Kong -> PostgREST -> PostgreSQL RLS + grants).
 *
 * Usage (local disposable Supabase stack only):
 *   eval "$(npx supabase status -o env)"
 *   SUPABASE_URL="$API_URL" \
 *   SUPABASE_PUBLISHABLE_KEY="$PUBLISHABLE_KEY" \
 *   SUPABASE_SECRET_KEY="$SECRET_KEY" \
 *   node supabase/tests/rest_api_security_test.mjs
 *
 * NEVER run against a production project and NEVER hardcode keys in source.
 */

import assert from 'node:assert/strict';
import crypto from 'node:crypto';

const baseUrl = (process.env.SUPABASE_URL || '').replace(/\/$/, '');
const publishableKey = process.env.SUPABASE_PUBLISHABLE_KEY || '';
const secretKey = process.env.SUPABASE_SECRET_KEY || '';

if (!baseUrl || !publishableKey || !secretKey) {
  console.error(
    'Missing required env vars: SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, SUPABASE_SECRET_KEY.',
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

function adminHeaders(extra = {}) {
  return {
    apikey: secretKey,
    Authorization: `Bearer ${secretKey}`,
    ...extra,
  };
}

function anonHeaders(extra = {}) {
  return {
    apikey: publishableKey,
    ...extra,
  };
}

function userHeaders(jwt, extra = {}) {
  return {
    apikey: publishableKey,
    Authorization: `Bearer ${jwt}`,
    ...extra,
  };
}

async function createConfirmedUser(email, password) {
  const created = await httpJson('/auth/v1/admin/users', {
    method: 'POST',
    headers: adminHeaders(),
    body: { email, password, email_confirm: true },
  });
  assert.equal(
    created.status,
    200,
    `Admin user creation failed (${created.status}): ${JSON.stringify(created.body)}`,
  );
  const signIn = await httpJson('/auth/v1/token?grant_type=password', {
    method: 'POST',
    headers: anonHeaders(),
    body: { email, password },
  });
  assert.equal(
    signIn.status,
    200,
    `User sign-in failed (${signIn.status}): ${JSON.stringify(signIn.body)}`,
  );
  return {
    id: created.body.id,
    jwt: signIn.body.access_token,
  };
}

async function adminInsert(table, row) {
  const res = await httpJson(`/rest/v1/${table}`, {
    method: 'POST',
    headers: adminHeaders({ Prefer: 'return=minimal' }),
    body: row,
  });
  assert.equal(
    res.status,
    201,
    `Admin fixture insert into ${table} failed (${res.status}): ${JSON.stringify(res.body)}`,
  );
}

async function adminDeleteByUser(table, userId) {
  await httpJson(`/rest/v1/${table}?user_id=eq.${userId}`, {
    method: 'DELETE',
    headers: adminHeaders({ Prefer: 'return=minimal' }),
  });
}

function assertPermissionDenied(res, label) {
  assert.ok(
    res.status === 401 || res.status === 403,
    `${label}: expected HTTP 401/403, got ${res.status} (${JSON.stringify(res.body)})`,
  );
  if (res.body && typeof res.body === 'object' && 'code' in res.body) {
    assert.equal(
      res.body.code,
      '42501',
      `${label}: expected SQLSTATE 42501, got ${JSON.stringify(res.body)}`,
    );
  }
}

const runTag = crypto.randomUUID().slice(0, 8);
const ts = '2026-11-24T05:30:00.000Z';

const ids = {
  aProfile: crypto.randomUUID(),
  aWallet1: crypto.randomUUID(),
  aWallet2: crypto.randomUUID(),
  aCatExp: crypto.randomUUID(),
  aCatFee: crypto.randomUUID(),
  aTx: crypto.randomUUID(),
  aTf: crypto.randomUUID(),
  aBudget: crypto.randomUUID(),
  aSts: crypto.randomUUID(),
  aOp: crypto.randomUUID(),
  bProfile: crypto.randomUUID(),
  bWallet1: crypto.randomUUID(),
  bWallet2: crypto.randomUUID(),
  bCatExp: crypto.randomUUID(),
  bCatFee: crypto.randomUUID(),
  bTx: crypto.randomUUID(),
  bTf: crypto.randomUUID(),
  bBudget: crypto.randomUUID(),
  bSts: crypto.randomUUID(),
  bOp: crypto.randomUUID(),
};

let ownerA = null;
let ownerB = null;

try {
  // Administrative fixture setup only (never used to prove client security).
  ownerA = await createConfirmedUser(
    `m5a-owner-a-${runTag}@example.test`,
    `TestPassA!${runTag}`,
  );
  ownerB = await createConfirmedUser(
    `m5a-owner-b-${runTag}@example.test`,
    `TestPassB!${runTag}`,
  );

  for (const [owner, p] of [
    [
      ownerA,
      {
        label: 'Owner A',
        profile: ids.aProfile,
        w1: ids.aWallet1,
        w2: ids.aWallet2,
        cExp: ids.aCatExp,
        cFee: ids.aCatFee,
        tx: ids.aTx,
        tf: ids.aTf,
        budget: ids.aBudget,
        sts: ids.aSts,
        op: ids.aOp,
        hash: 'a'.repeat(64),
      },
    ],
    [
      ownerB,
      {
        label: 'Owner B',
        profile: ids.bProfile,
        w1: ids.bWallet1,
        w2: ids.bWallet2,
        cExp: ids.bCatExp,
        cFee: ids.bCatFee,
        tx: ids.bTx,
        tf: ids.bTf,
        budget: ids.bBudget,
        sts: ids.bSts,
        op: ids.bOp,
        hash: 'b'.repeat(64),
      },
    ],
  ]) {
    await adminInsert('profiles', {
      id: p.profile,
      user_id: owner.id,
      display_name: p.label,
      created_at: ts,
      updated_at: ts,
      version: 1,
    });
    await adminInsert('wallets', {
      id: p.w1,
      user_id: owner.id,
      name: `${p.label} BCA`,
      type: 'bank',
      initial_balance: 2000000,
      opened_on: '2026-10-01',
      icon_key: 'bank',
      color_key: 'indigo',
      created_at: ts,
      updated_at: ts,
      version: 1,
    });
    await adminInsert('wallets', {
      id: p.w2,
      user_id: owner.id,
      name: `${p.label} DANA`,
      type: 'ewallet',
      initial_balance: 500000,
      opened_on: '2026-10-01',
      icon_key: 'wallet',
      color_key: 'green',
      created_at: ts,
      updated_at: ts,
      version: 1,
    });
    await adminInsert('categories', {
      id: p.cExp,
      user_id: owner.id,
      name: `${p.label} Makanan`,
      kind: 'expense',
      icon_key: 'food',
      color_key: 'amber',
      created_at: ts,
      updated_at: ts,
      version: 1,
    });
    await adminInsert('categories', {
      id: p.cFee,
      user_id: owner.id,
      name: 'Biaya transfer',
      kind: 'expense',
      icon_key: 'transfer',
      color_key: 'indigo',
      system_key: 'transfer_fee',
      created_at: ts,
      updated_at: ts,
      version: 1,
    });
    await adminInsert('transactions', {
      id: p.tx,
      user_id: owner.id,
      wallet_id: p.w1,
      category_id: p.cExp,
      kind: 'expense',
      amount: 35000,
      occurred_at: ts,
      occurred_on: '2026-11-24',
      note: `${p.label} private`,
      created_at: ts,
      updated_at: ts,
      version: 1,
    });
    await adminInsert('transfers', {
      id: p.tf,
      user_id: owner.id,
      source_wallet_id: p.w1,
      destination_wallet_id: p.w2,
      amount: 100000,
      fee_amount: 2500,
      fee_category_id: p.cFee,
      occurred_at: ts,
      occurred_on: '2026-11-24',
      note: `${p.label} transfer`,
      created_at: ts,
      updated_at: ts,
      version: 1,
    });
    await adminInsert('budgets', {
      id: p.budget,
      user_id: owner.id,
      category_id: p.cExp,
      period_start: '2026-11-01',
      limit_amount: 600000,
      created_at: ts,
      updated_at: ts,
      version: 1,
    });
    await adminInsert('safe_to_spend_configs', {
      id: p.sts,
      user_id: owner.id,
      selection_mode: 'selected',
      planned_obligations: 500000,
      emergency_reserve: 200000,
      next_income_on: '2026-12-04',
      created_at: ts,
      updated_at: ts,
      version: 1,
    });
    await adminInsert('safe_to_spend_wallets', {
      user_id: owner.id,
      config_id: p.sts,
      wallet_id: p.w1,
    });
    await adminInsert('sync_counters', {
      user_id: owner.id,
      last_seq: 1,
    });
    await adminInsert('sync_changes', {
      user_id: owner.id,
      seq: 1,
      entity_type: 'wallets',
      entity_id: p.w1,
      version: 1,
      payload: { owner: p.label },
      committed_at: ts,
    });
    await adminInsert('sync_operation_receipts', {
      user_id: owner.id,
      operation_id: p.op,
      payload_hash: p.hash,
      outcome: 'accepted',
      entity_type: 'wallets',
      entity_id: p.w1,
      server_version: 1,
      response: { status: 'accepted' },
      created_at: ts,
    });
  }

  // 1. Anonymous REST API reads denied across all 11 tables
  for (const table of TABLES) {
    await check(`REST anon GET denied on ${table}`, async () => {
      const res = await httpJson(`/rest/v1/${table}?select=*`, {
        headers: anonHeaders(),
      });
      assertPermissionDenied(res, `anon GET ${table}`);
    });
  }

  // 2. Anonymous REST API mutations denied (INSERT, UPDATE, DELETE, UPSERT)
  await check('REST anon POST (INSERT) denied on wallets', async () => {
    const res = await httpJson('/rest/v1/wallets', {
      method: 'POST',
      headers: anonHeaders(),
      body: {
        id: crypto.randomUUID(),
        user_id: ownerA.id,
        name: 'Anon',
        type: 'cash',
        initial_balance: 0,
        opened_on: '2026-11-01',
        icon_key: 'cash',
        color_key: 'indigo',
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
    });
    assertPermissionDenied(res, 'anon POST wallets');
  });

  await check('REST anon PATCH (UPDATE) denied on wallets', async () => {
    const res = await httpJson(`/rest/v1/wallets?id=eq.${ids.aWallet1}`, {
      method: 'PATCH',
      headers: anonHeaders(),
      body: { name: 'Hacked' },
    });
    assertPermissionDenied(res, 'anon PATCH wallets');
  });

  await check('REST anon DELETE denied on wallets', async () => {
    const res = await httpJson(`/rest/v1/wallets?id=eq.${ids.aWallet1}`, {
      method: 'DELETE',
      headers: anonHeaders(),
    });
    assertPermissionDenied(res, 'anon DELETE wallets');
  });

  await check('REST anon UPSERT denied on sync_counters', async () => {
    const res = await httpJson('/rest/v1/sync_counters', {
      method: 'POST',
      headers: anonHeaders({ Prefer: 'resolution=merge-duplicates' }),
      body: { user_id: ownerA.id, last_seq: 999 },
    });
    assertPermissionDenied(res, 'anon UPSERT sync_counters');
  });

  // 3. Authenticated Owner A sees ONLY Owner A across all 11 tables
  for (const table of TABLES) {
    await check(`REST Owner A GET isolated on ${table}`, async () => {
      const res = await httpJson(`/rest/v1/${table}?select=*`, {
        headers: userHeaders(ownerA.jwt),
      });
      assert.equal(res.status, 200, `Owner A GET ${table} failed: ${res.status}`);
      assert.ok(Array.isArray(res.body) && res.body.length >= 1);
      for (const row of res.body) {
        assert.equal(row.user_id, ownerA.id, `Leaked non-Owner-A row in ${table}`);
      }
    });
  }

  // 4. Authenticated Owner B sees ONLY Owner B across all 11 tables
  for (const table of TABLES) {
    await check(`REST Owner B GET isolated on ${table}`, async () => {
      const res = await httpJson(`/rest/v1/${table}?select=*`, {
        headers: userHeaders(ownerB.jwt),
      });
      assert.equal(res.status, 200, `Owner B GET ${table} failed: ${res.status}`);
      assert.ok(Array.isArray(res.body) && res.body.length >= 1);
      for (const row of res.body) {
        assert.equal(row.user_id, ownerB.id, `Leaked non-Owner-B row in ${table}`);
      }
    });
  }

  // 5. Direct UUID lookup of foreign owner's transaction returns empty array
  await check('REST Owner A targeted UUID lookup of Owner B transaction returns []', async () => {
    const res = await httpJson(`/rest/v1/transactions?id=eq.${ids.bTx}`, {
      headers: userHeaders(ownerA.jwt),
    });
    assert.equal(res.status, 200);
    assert.deepEqual(res.body, []);
  });

  // 6. Direct authenticated INSERT / owner-spoofed INSERT / UPDATE / DELETE / UPSERT denied
  await check('REST Owner A direct POST (own user_id) denied on wallets', async () => {
    const res = await httpJson('/rest/v1/wallets', {
      method: 'POST',
      headers: userHeaders(ownerA.jwt),
      body: {
        id: crypto.randomUUID(),
        user_id: ownerA.id,
        name: 'Direct',
        type: 'cash',
        initial_balance: 0,
        opened_on: '2026-11-01',
        icon_key: 'cash',
        color_key: 'indigo',
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
    });
    assertPermissionDenied(res, 'Owner A POST own wallet');
  });

  await check('REST Owner A spoofed POST (Owner B user_id) denied on wallets', async () => {
    const res = await httpJson('/rest/v1/wallets', {
      method: 'POST',
      headers: userHeaders(ownerA.jwt),
      body: {
        id: crypto.randomUUID(),
        user_id: ownerB.id,
        name: 'Spoof B',
        type: 'cash',
        initial_balance: 0,
        opened_on: '2026-11-01',
        icon_key: 'cash',
        color_key: 'indigo',
        created_at: ts,
        updated_at: ts,
        version: 1,
      },
    });
    assertPermissionDenied(res, 'Owner A spoofed POST wallet');
  });

  await check('REST Owner A direct PATCH denied on own transaction', async () => {
    const res = await httpJson(`/rest/v1/transactions?id=eq.${ids.aTx}`, {
      method: 'PATCH',
      headers: userHeaders(ownerA.jwt),
      body: { amount: 1 },
    });
    assertPermissionDenied(res, 'Owner A PATCH transaction');
  });

  await check('REST Owner A direct DELETE denied on own transaction', async () => {
    const res = await httpJson(`/rest/v1/transactions?id=eq.${ids.aTx}`, {
      method: 'DELETE',
      headers: userHeaders(ownerA.jwt),
    });
    assertPermissionDenied(res, 'Owner A DELETE transaction');
  });

  await check('REST Owner A direct UPSERT denied on budgets', async () => {
    const res = await httpJson('/rest/v1/budgets', {
      method: 'POST',
      headers: userHeaders(ownerA.jwt, { Prefer: 'resolution=merge-duplicates' }),
      body: {
        id: ids.aBudget,
        user_id: ownerA.id,
        category_id: ids.aCatExp,
        period_start: '2026-11-01',
        limit_amount: 1,
        created_at: ts,
        updated_at: ts,
        version: 2,
      },
    });
    assertPermissionDenied(res, 'Owner A UPSERT budgets');
  });

  await check('REST Owner A direct PATCH denied on sync_counters', async () => {
    const res = await httpJson(`/rest/v1/sync_counters?user_id=eq.${ownerA.id}`, {
      method: 'PATCH',
      headers: userHeaders(ownerA.jwt),
      body: { last_seq: 999 },
    });
    assertPermissionDenied(res, 'Owner A PATCH sync_counters');
  });

  await check('REST Owner A direct POST denied on sync_changes', async () => {
    const res = await httpJson('/rest/v1/sync_changes', {
      method: 'POST',
      headers: userHeaders(ownerA.jwt),
      body: {
        user_id: ownerA.id,
        seq: 2,
        entity_type: 'wallets',
        entity_id: ids.aWallet1,
        version: 2,
        payload: {},
        committed_at: ts,
      },
    });
    assertPermissionDenied(res, 'Owner A POST sync_changes');
  });

  await check('REST Owner A direct DELETE denied on sync_operation_receipts', async () => {
    const res = await httpJson(
      `/rest/v1/sync_operation_receipts?operation_id=eq.${ids.aOp}`,
      {
        method: 'DELETE',
        headers: userHeaders(ownerA.jwt),
      },
    );
    assertPermissionDenied(res, 'Owner A DELETE sync_operation_receipts');
  });

  console.log(`\nALL ${passed} REST API SECURITY CHECKS PASSED.`);
} finally {
  // Clean up test fixtures in reverse FK dependency order, then delete test users.
  const cleanupOrder = [
    'sync_operation_receipts',
    'sync_changes',
    'sync_counters',
    'safe_to_spend_wallets',
    'safe_to_spend_configs',
    'budgets',
    'transfers',
    'transactions',
    'categories',
    'wallets',
    'profiles',
  ];
  for (const owner of [ownerA, ownerB]) {
    if (!owner) continue;
    for (const table of cleanupOrder) {
      await adminDeleteByUser(table, owner.id);
    }
    await httpJson(`/auth/v1/admin/users/${owner.id}`, {
      method: 'DELETE',
      headers: adminHeaders(),
    });
  }
}
