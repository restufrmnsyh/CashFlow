#!/usr/bin/env node
/**
 * CashFlow M6A — PostgreSQL 17 Real Multi-Connection Concurrency, Cursor
 * Safety, Rollback Atomicity & M5A->M6A Upgrade Migration Verification Suite.
 *
 * Proves all Section 16 invariants against the real PostgreSQL 17 engine using
 * concurrent PostgREST/GoTrue connections and multi-session PostgreSQL
 * transactions with deterministic lock barriers (no flaky sleeps).
 *
 * Usage (disposable local stack only):
 *   eval "$(npx supabase status -o env)"
 *   SUPABASE_URL="$API_URL" \
 *   SUPABASE_PUBLISHABLE_KEY="$PUBLISHABLE_KEY" \
 *   SUPABASE_SECRET_KEY="$SECRET_KEY" \
 *   node supabase/tests/m6a_concurrency_test.mjs
 */

import assert from 'node:assert/strict';
import { execFile, spawn } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);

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

async function httpJson(urlPath, { method = 'GET', headers = {}, body } = {}) {
  const res = await fetch(`${baseUrl}${urlPath}`, {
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

const adminHeaders = () => ({
  apikey: secretKey,
  Authorization: `Bearer ${secretKey}`,
});
const anonHeaders = () => ({ apikey: publishableKey });
const userHeaders = (jwt) => ({
  apikey: publishableKey,
  Authorization: `Bearer ${jwt}`,
});

async function createConfirmedUser(tag) {
  const suffix = crypto.randomBytes(6).toString('hex');
  const email = `m6a-conc-${tag}-${suffix}@example.test`;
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
  // Privileged local fixture: deny-by-default allowlist requires admin authorization.
  await runPsql(
    `SELECT cashflow_sync.authorize_sync_owner('${created.body.id}', 'concurrency-test-${tag}');`,
  );
  return { id: created.body.id, jwt: signIn.body.access_token };
}

async function pushRpc(jwt, envelope) {
  return httpJson('/rest/v1/rpc/push_sync_operation', {
    method: 'POST',
    headers: userHeaders(jwt),
    body: { p_envelope: envelope },
  });
}

async function runPsql(sql, { database = 'postgres' } = {}) {
  return new Promise((resolve, reject) => {
    const proc = spawn('docker', [
      'exec',
      '-i',
      dbContainer,
      'psql',
      '-v',
      'ON_ERROR_STOP=1',
      '-U',
      'postgres',
      '-d',
      database,
      '-At',
    ]);
    let stdout = '';
    let stderr = '';
    proc.stdout.on('data', (chunk) => {
      stdout += chunk.toString('utf8');
    });
    proc.stderr.on('data', (chunk) => {
      stderr += chunk.toString('utf8');
    });
    proc.on('error', reject);
    proc.on('close', (code) => {
      if (code === 0) {
        resolve(stdout.trim());
      } else {
        reject(new Error(`psql exited ${code}: ${stderr || stdout}`));
      }
    });
    proc.stdin.end(sql);
  });
}

/**
 * Interactive persistent psql session over docker exec stdin/stdout for
 * deterministic multi-connection lock barrier tests.
 */
class PsqlSession {
  constructor(database = 'postgres') {
    this.proc = spawn('docker', [
      'exec',
      '-i',
      dbContainer,
      'psql',
      '-v',
      'ON_ERROR_STOP=1',
      '-U',
      'postgres',
      '-d',
      database,
      '-At',
      '-q',
    ]);
    this.buffer = '';
    this.stderr = '';
    this.proc.stdout.on('data', (chunk) => {
      this.buffer += chunk.toString('utf8');
    });
    this.proc.stderr.on('data', (chunk) => {
      this.stderr += chunk.toString('utf8');
    });
  }

  async query(sql) {
    const sentinel = `__SENTINEL_${crypto.randomBytes(6).toString('hex')}__`;
    this.buffer = '';
    this.proc.stdin.write(`${sql};\nSELECT '${sentinel}';\n`);
    const deadline = Date.now() + 10000;
    while (Date.now() < deadline) {
      const idx = this.buffer.indexOf(sentinel);
      if (idx !== -1) {
        return this.buffer.slice(0, idx).trim();
      }
      if (this.proc.exitCode !== null) {
        throw new Error(`psql session exited (${this.proc.exitCode}): ${this.stderr}`);
      }
      await new Promise((r) => setTimeout(r, 15));
    }
    throw new Error(`psql query timed out: ${sql}\nstderr: ${this.stderr}`);
  }

  async close() {
    try {
      this.proc.stdin.end();
    } catch {
      // ignore
    }
    await new Promise((r) => {
      if (this.proc.exitCode !== null) return r();
      this.proc.once('close', r);
      setTimeout(() => {
        this.proc.kill('SIGKILL');
        r();
      }, 1500);
    });
  }
}

let passed = 0;
async function check(name, fn) {
  await fn();
  passed += 1;
  console.log(`ok ${passed} - ${name}`);
}

async function main() {
  // 1. Concurrent first-ever pushes for a brand-new owner (sync_counters provisioning)
  await check('Concurrent first-ever pushes for brand-new owner provision sync_counters safely with gap-free seq 1..4', async () => {
    const owner = await createConfirmedUser('first');
    const envelopes = Array.from({ length: 4 }, (_, i) => {
      const wid = crypto.randomUUID();
      return buildEnvelope({
        ownerId: owner.id,
        entityType: 'wallets',
        entityId: wid,
        action: 'create',
        baseVersion: 0,
        localRevision: 1,
        payload: {
          archived_at: null,
          color_key: 'indigo',
          deleted_at: null,
          icon_key: 'cash',
          id: wid,
          initial_balance: 100000 * (i + 1),
          name: `Wallet ${i + 1}`,
          opened_on: '2026-10-01',
          type: 'cash',
        },
      });
    });

    const results = await Promise.all(envelopes.map((e) => pushRpc(owner.jwt, e)));
    for (const r of results) {
      assert.equal(r.status, 200, JSON.stringify(r.body));
      assert.equal(r.body.outcome, 'accepted');
    }
    const seqs = results.map((r) => r.body.seq).sort((a, b) => a - b);
    assert.deepEqual(seqs, [1, 2, 3, 4]);
  });

  // 2. Concurrent duplicate operation_id + same hash -> single accounting effect & identical receipt
  await check('Concurrent duplicate operation_id + same hash serializes to 1 accounting effect and 1 journal entry', async () => {
    const owner = await createConfirmedUser('dup-same');
    const wid = crypto.randomUUID();
    const opId = crypto.randomUUID();
    const env = buildEnvelope({
      operationId: opId,
      ownerId: owner.id,
      entityType: 'wallets',
      entityId: wid,
      action: 'create',
      baseVersion: 0,
      localRevision: 1,
      payload: {
        archived_at: null,
        color_key: 'green',
        deleted_at: null,
        icon_key: 'bank',
        id: wid,
        initial_balance: 750000,
        name: 'Bank Utama',
        opened_on: '2026-10-01',
        type: 'bank',
      },
    });

    const results = await Promise.all(
      Array.from({ length: 5 }, () => pushRpc(owner.jwt, env)),
    );
    for (const r of results) {
      assert.equal(r.status, 200);
      assert.equal(r.body.outcome, 'accepted');
      assert.equal(r.body.seq, 1);
      assert.equal(r.body.server_version, 1);
    }
    const changes = await httpJson('/rest/v1/sync_changes', {
      headers: userHeaders(owner.jwt),
    });
    assert.equal(changes.body.length, 1);
  });

  // 3. Concurrent duplicate operation_id + different hash -> 1 accepted, others rejected as operation_id_reused
  await check('Concurrent duplicate operation_id + different hash accepts one and rejects rest as operation_id_reused', async () => {
    const owner = await createConfirmedUser('dup-diff');
    const opId = crypto.randomUUID();
    const wA = crypto.randomUUID();
    const wB = crypto.randomUUID();
    const envA = buildEnvelope({
      operationId: opId,
      ownerId: owner.id,
      entityType: 'wallets',
      entityId: wA,
      action: 'create',
      baseVersion: 0,
      localRevision: 1,
      payload: {
        archived_at: null,
        color_key: 'indigo',
        deleted_at: null,
        icon_key: 'cash',
        id: wA,
        initial_balance: 100000,
        name: 'A',
        opened_on: '2026-10-01',
        type: 'cash',
      },
    });
    const envB = buildEnvelope({
      operationId: opId,
      ownerId: owner.id,
      entityType: 'wallets',
      entityId: wB,
      action: 'create',
      baseVersion: 0,
      localRevision: 1,
      payload: {
        archived_at: null,
        color_key: 'red',
        deleted_at: null,
        icon_key: 'bank',
        id: wB,
        initial_balance: 999999,
        name: 'B',
        opened_on: '2026-10-01',
        type: 'bank',
      },
    });

    const results = await Promise.all([pushRpc(owner.jwt, envA), pushRpc(owner.jwt, envB)]);
    const outcomes = results.map((r) => r.body.outcome).sort();
    assert.deepEqual(outcomes, ['accepted', 'rejected']);
    const rejected = results.find((r) => r.body.outcome === 'rejected');
    assert.equal(rejected.body.reason, 'operation_id_reused');
  });

  // 4. Concurrent updates to same entity with same base_version -> 1 accepted, 1 version conflict
  await check('Concurrent updates on same entity + base_version -> 1 accepted (v2), 1 durable conflict(version)', async () => {
    const owner = await createConfirmedUser('upd-race');
    const wid = crypto.randomUUID();
    const createRes = await pushRpc(
      owner.jwt,
      buildEnvelope({
        ownerId: owner.id,
        entityType: 'wallets',
        entityId: wid,
        action: 'create',
        baseVersion: 0,
        localRevision: 1,
        payload: {
          archived_at: null,
          color_key: 'indigo',
          deleted_at: null,
          icon_key: 'cash',
          id: wid,
          initial_balance: 200000,
          name: 'Awal',
          opened_on: '2026-10-01',
          type: 'cash',
        },
      }),
    );
    assert.equal(createRes.body.outcome, 'accepted');

    const upd1 = buildEnvelope({
      ownerId: owner.id,
      entityType: 'wallets',
      entityId: wid,
      action: 'update',
      baseVersion: 1,
      localRevision: 2,
      payload: {
        archived_at: null,
        color_key: 'indigo',
        deleted_at: null,
        icon_key: 'cash',
        id: wid,
        initial_balance: 250000,
        name: 'Device 1',
        opened_on: '2026-10-01',
        type: 'cash',
      },
    });
    const upd2 = buildEnvelope({
      ownerId: owner.id,
      entityType: 'wallets',
      entityId: wid,
      action: 'update',
      baseVersion: 1,
      localRevision: 2,
      payload: {
        archived_at: null,
        color_key: 'green',
        deleted_at: null,
        icon_key: 'cash',
        id: wid,
        initial_balance: 300000,
        name: 'Device 2',
        opened_on: '2026-10-01',
        type: 'cash',
      },
    });

    const results = await Promise.all([pushRpc(owner.jwt, upd1), pushRpc(owner.jwt, upd2)]);
    const accepted = results.filter((r) => r.body.outcome === 'accepted');
    const conflicted = results.filter((r) => r.body.outcome === 'conflict');
    assert.equal(accepted.length, 1);
    assert.equal(conflicted.length, 1);
    assert.equal(accepted[0].body.server_version, 2);
    assert.equal(conflicted[0].body.reason, 'version');
    assert.equal(conflicted[0].body.server_version, 2);
  });

  // 5. Concurrent update vs delete -> never silent resurrection
  await check('Concurrent update vs delete on same transaction -> 1 accepted, 1 durable conflict, never silent resurrection', async () => {
    const owner = await createConfirmedUser('upd-del');
    const wid = crypto.randomUUID();
    const cid = crypto.randomUUID();
    const tid = crypto.randomUUID();
    await pushRpc(owner.jwt, buildEnvelope({
      ownerId: owner.id, entityType: 'wallets', entityId: wid, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { archived_at: null, color_key: 'indigo', deleted_at: null, icon_key: 'cash', id: wid, initial_balance: 500000, name: 'W', opened_on: '2026-10-01', type: 'cash' },
    }));
    await pushRpc(owner.jwt, buildEnvelope({
      ownerId: owner.id, entityType: 'categories', entityId: cid, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { archived_at: null, color_key: 'amber', deleted_at: null, icon_key: 'food', id: cid, kind: 'expense', name: 'Makan', system_key: null },
    }));
    await pushRpc(owner.jwt, buildEnvelope({
      ownerId: owner.id, entityType: 'transactions', entityId: tid, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { amount: 25000, category_id: cid, deleted_at: null, id: tid, kind: 'expense', negative_balance_confirmed: false, note: 'A', occurred_at: 1795498200000, occurred_on: '2026-11-24', wallet_id: wid },
    }));

    const upd = buildEnvelope({
      ownerId: owner.id, entityType: 'transactions', entityId: tid, action: 'update', baseVersion: 1, localRevision: 2,
      payload: { amount: 30000, category_id: cid, deleted_at: null, id: tid, kind: 'expense', negative_balance_confirmed: false, note: 'Edit', occurred_at: 1795498200000, occurred_on: '2026-11-24', wallet_id: wid },
    });
    const del = buildEnvelope({
      ownerId: owner.id, entityType: 'transactions', entityId: tid, action: 'delete', baseVersion: 1, localRevision: 2,
      payload: { amount: 25000, category_id: cid, deleted_at: 1732426400000, id: tid, kind: 'expense', negative_balance_confirmed: false, note: 'A', occurred_at: 1795498200000, occurred_on: '2026-11-24', wallet_id: wid },
    });

    const results = await Promise.all([pushRpc(owner.jwt, upd), pushRpc(owner.jwt, del)]);
    const accepted = results.filter((r) => r.body.outcome === 'accepted');
    const conflicted = results.filter((r) => r.body.outcome === 'conflict');
    assert.equal(accepted.length, 1);
    assert.equal(conflicted.length, 1);
    assert.ok(['version', 'deleted'].includes(conflicted[0].body.reason));
  });

  // 6. Concurrent distinct-ID unique collisions (budget, profile, system category, STS)
  await check('Concurrent distinct-ID creates for budget, profile, transfer_fee category, and STS -> 1 accepted, 1 unique conflict with existing_entity_id', async () => {
    const owner = await createConfirmedUser('uniq-race');
    const wid = crypto.randomUUID();
    const cid = crypto.randomUUID();
    await pushRpc(owner.jwt, buildEnvelope({
      ownerId: owner.id, entityType: 'wallets', entityId: wid, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { archived_at: null, color_key: 'indigo', deleted_at: null, icon_key: 'cash', id: wid, initial_balance: 500000, name: 'W', opened_on: '2026-10-01', type: 'cash' },
    }));
    await pushRpc(owner.jwt, buildEnvelope({
      ownerId: owner.id, entityType: 'categories', entityId: cid, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { archived_at: null, color_key: 'amber', deleted_at: null, icon_key: 'food', id: cid, kind: 'expense', name: 'Makan', system_key: null },
    }));

    // Budgets
    const b1 = crypto.randomUUID();
    const b2 = crypto.randomUUID();
    const bRes = await Promise.all([
      pushRpc(owner.jwt, buildEnvelope({
        ownerId: owner.id, entityType: 'budgets', entityId: b1, action: 'create', baseVersion: 0, localRevision: 1,
        payload: { category_id: cid, deleted_at: null, id: b1, limit_amount: 300000, period_start: '2026-11-01' },
      })),
      pushRpc(owner.jwt, buildEnvelope({
        ownerId: owner.id, entityType: 'budgets', entityId: b2, action: 'create', baseVersion: 0, localRevision: 1,
        payload: { category_id: cid, deleted_at: null, id: b2, limit_amount: 400000, period_start: '2026-11-01' },
      })),
    ]);
    const bWin = bRes.find((r) => r.body.outcome === 'accepted');
    const bLose = bRes.find((r) => r.body.outcome === 'conflict');
    assert.ok(bWin && bLose);
    assert.equal(bLose.body.reason, 'unique');
    assert.equal(bLose.body.existing_entity_id, bWin.body.entity_id);

    // Profiles
    const p1 = crypto.randomUUID();
    const p2 = crypto.randomUUID();
    const pRes = await Promise.all([
      pushRpc(owner.jwt, buildEnvelope({
        ownerId: owner.id, entityType: 'profiles', entityId: p1, action: 'create', baseVersion: 0, localRevision: 1,
        payload: { accounting_timezone: 'Asia/Jakarta', appearance: 'light', currency: 'IDR', deleted_at: null, display_name: 'P1', id: p1, onboarding_completed_at: 1732426200000 },
      })),
      pushRpc(owner.jwt, buildEnvelope({
        ownerId: owner.id, entityType: 'profiles', entityId: p2, action: 'create', baseVersion: 0, localRevision: 1,
        payload: { accounting_timezone: 'Asia/Jakarta', appearance: 'dark', currency: 'IDR', deleted_at: null, display_name: 'P2', id: p2, onboarding_completed_at: 1732426200000 },
      })),
    ]);
    const pWin = pRes.find((r) => r.body.outcome === 'accepted');
    const pLose = pRes.find((r) => r.body.outcome === 'conflict');
    assert.ok(pWin && pLose);
    assert.equal(pLose.body.reason, 'unique');
    assert.equal(pLose.body.existing_entity_id, pWin.body.entity_id);

    // System transfer_fee category
    const f1 = crypto.randomUUID();
    const f2 = crypto.randomUUID();
    const fRes = await Promise.all([
      pushRpc(owner.jwt, buildEnvelope({
        ownerId: owner.id, entityType: 'categories', entityId: f1, action: 'create', baseVersion: 0, localRevision: 1,
        payload: { archived_at: null, color_key: 'indigo', deleted_at: null, icon_key: 'transfer', id: f1, kind: 'expense', name: 'Biaya transfer', system_key: 'transfer_fee' },
      })),
      pushRpc(owner.jwt, buildEnvelope({
        ownerId: owner.id, entityType: 'categories', entityId: f2, action: 'create', baseVersion: 0, localRevision: 1,
        payload: { archived_at: null, color_key: 'indigo', deleted_at: null, icon_key: 'transfer', id: f2, kind: 'expense', name: 'Biaya transfer', system_key: 'transfer_fee' },
      })),
    ]);
    const fWin = fRes.find((r) => r.body.outcome === 'accepted');
    const fLose = fRes.find((r) => r.body.outcome === 'conflict');
    assert.ok(fWin && fLose);
    assert.equal(fLose.body.reason, 'unique');
    assert.equal(fLose.body.existing_entity_id, fWin.body.entity_id);

    // Safe-to-Spend configs
    const s1 = crypto.randomUUID();
    const s2 = crypto.randomUUID();
    const sRes = await Promise.all([
      pushRpc(owner.jwt, buildEnvelope({
        ownerId: owner.id, entityType: 'safe_to_spend_configs', entityId: s1, action: 'create', baseVersion: 0, localRevision: 1,
        payload: { deleted_at: null, emergency_reserve: 0, id: s1, next_income_on: '2026-12-25', planned_obligations: 0, selection_mode: 'all_active', wallet_ids: [] },
      })),
      pushRpc(owner.jwt, buildEnvelope({
        ownerId: owner.id, entityType: 'safe_to_spend_configs', entityId: s2, action: 'create', baseVersion: 0, localRevision: 1,
        payload: { deleted_at: null, emergency_reserve: 1000, id: s2, next_income_on: '2026-12-25', planned_obligations: 0, selection_mode: 'all_active', wallet_ids: [] },
      })),
    ]);
    const sWin = sRes.find((r) => r.body.outcome === 'accepted');
    const sLose = sRes.find((r) => r.body.outcome === 'conflict');
    assert.ok(sWin && sLose);
    assert.equal(sLose.body.reason, 'unique');
    assert.equal(sLose.body.existing_entity_id, sWin.body.entity_id);
  });

  // 7. Delayed lower-seq commit lock barrier + rollback atomicity + cross-owner non-blocking
  await check('Delayed lower-seq commit never exposes higher seq first, rollback leaves zero gaps, and distinct owners do not block each other', async () => {
    const ownerA = await createConfirmedUser('lock-a');
    const ownerB = await createConfirmedUser('lock-b');

    // Seed seq=1 for Owner A
    const wA1 = crypto.randomUUID();
    const rA1 = await pushRpc(ownerA.jwt, buildEnvelope({
      ownerId: ownerA.id, entityType: 'wallets', entityId: wA1, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { archived_at: null, color_key: 'indigo', deleted_at: null, icon_key: 'cash', id: wA1, initial_balance: 100000, name: 'A1', opened_on: '2026-10-01', type: 'cash' },
    }));
    assert.equal(rA1.body.seq, 1);

    // Session 1 (Writer A): start explicit transaction, call push_sync_operation (acquires FOR UPDATE lock on Owner A sync_counters and writes seq=2), but HOLD before commit/rollback!
    const wA2 = crypto.randomUUID();
    const envA2 = buildEnvelope({
      ownerId: ownerA.id, entityType: 'wallets', entityId: wA2, action: 'create', baseVersion: 0, localRevision: 1,
      payload: { archived_at: null, color_key: 'green', deleted_at: null, icon_key: 'bank', id: wA2, initial_balance: 200000, name: 'A2-rolled-back', opened_on: '2026-10-01', type: 'bank' },
    });

    const writerA = new PsqlSession();
    try {
      await writerA.query('BEGIN');
      await writerA.query(`SET LOCAL ROLE authenticated`);
      await writerA.query(
        `SELECT set_config('request.jwt.claims', '{"sub":"${ownerA.id}","role":"authenticated"}', true)`,
      );
      const a2Out = await writerA.query(
        `SELECT (public.push_sync_operation('${JSON.stringify(envA2).replace(/'/g, "''")}'::jsonb))->>'seq'`,
      );
      assert.equal(a2Out, '2', 'Uncommitted Writer A allocated seq 2 under lock');

      // While Writer A holds the lock on Owner A's sync_counters:
      // 7a. Start Writer A2 (HTTP) — it MUST block behind Writer A's lock!
      const wA3 = crypto.randomUUID();
      let writerA3Done = false;
      const writerA3Promise = pushRpc(ownerA.jwt, buildEnvelope({
        ownerId: ownerA.id, entityType: 'wallets', entityId: wA3, action: 'create', baseVersion: 0, localRevision: 1,
        payload: { archived_at: null, color_key: 'amber', deleted_at: null, icon_key: 'wallet', id: wA3, initial_balance: 300000, name: 'A3-waiting', opened_on: '2026-10-01', type: 'ewallet' },
      })).then((res) => {
        writerA3Done = true;
        return res;
      });

      // 7b. Owner B pushes concurrently — MUST NOT be blocked by Owner A's lock!
      const wB1 = crypto.randomUUID();
      const bStart = Date.now();
      const resB = await pushRpc(ownerB.jwt, buildEnvelope({
        ownerId: ownerB.id, entityType: 'wallets', entityId: wB1, action: 'create', baseVersion: 0, localRevision: 1,
        payload: { archived_at: null, color_key: 'red', deleted_at: null, icon_key: 'cash', id: wB1, initial_balance: 400000, name: 'B1', opened_on: '2026-10-01', type: 'cash' },
      }));
      assert.equal(resB.status, 200);
      assert.equal(resB.body.outcome, 'accepted');
      assert.equal(resB.body.seq, 1);
      assert.ok(Date.now() - bStart < 5000, 'Owner B was blocked by Owner A lock');

      // 7c. Concurrent Reader of Owner A sees ONLY committed seq=1, NEVER seq=2 or seq=3!
      const readerCounters = await httpJson('/rest/v1/sync_counters', {
        headers: userHeaders(ownerA.jwt),
      });
      assert.equal(readerCounters.body[0].last_seq, 1);
      assert.equal(writerA3Done, false, 'Writer A3 must remain serialized until Writer A releases lock');

      // 7d. Roll back Writer A! Verify A2 domain/counter/journal/receipt all rolled back AND A3 receives gap-free seq=2!
      await writerA.query('ROLLBACK');
      const resA3 = await writerA3Promise;
      assert.equal(resA3.status, 200);
      assert.equal(resA3.body.outcome, 'accepted');
      assert.equal(resA3.body.seq, 2, 'After Writer A rollback, Writer A3 receives exact gap-free seq 2');

      const finalChanges = await httpJson('/rest/v1/sync_changes?order=seq.asc', {
        headers: userHeaders(ownerA.jwt),
      });
      assert.deepEqual(finalChanges.body.map((c) => c.seq), [1, 2]);
      assert.deepEqual(finalChanges.body.map((c) => c.entity_id), [wA1, wA3]);
    } finally {
      await writerA.close();
    }
  });

  // 8. Fresh-DB vs M5A-seeded-DB Upgrade Migration Compatibility Test
  await check('M5A->M6A upgrade migration on seeded scratch database preserves existing rows, RLS, and enables M6A RPC', async () => {
    const scratchDb = `cashflow_m6a_upgrade_${crypto.randomBytes(4).toString('hex')}`;
    const migDir = path.resolve(process.cwd(), 'supabase/migrations');
    const m5a1 = fs.readFileSync(path.join(migDir, '20261208000001_m5a_cloud_schema.sql'), 'utf8');
    const m5a2 = fs.readFileSync(path.join(migDir, '20261208000002_m5a_rls_and_grants.sql'), 'utf8');
    const m6a = fs.readFileSync(path.join(migDir, '20261216000001_m6a_sync_push_rpc.sql'), 'utf8');

    await runPsql(`CREATE DATABASE ${scratchDb};`);
    try {
      // Minimal auth stub matching Supabase auth.users + auth.uid() inside scratch DB
      await runPsql(
        `CREATE SCHEMA IF NOT EXISTS auth;
         CREATE TABLE auth.users (id uuid PRIMARY KEY);
         CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
           SELECT coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''), (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'))::uuid
         $$;
         GRANT USAGE ON SCHEMA auth TO anon, authenticated;`,
        { database: scratchDb },
      );

      // Apply M5A migrations only
      await runPsql(m5a1, { database: scratchDb });
      await runPsql(m5a2, { database: scratchDb });

      // Seed representative M5A owner + wallet
      const uid = '11111111-1111-4111-8111-111111111111';
      const existingWalletId = 'aaaa0002-0000-4000-8000-000000000001';
      await runPsql(
        `INSERT INTO auth.users (id) VALUES ('${uid}');
         INSERT INTO public.wallets (id, user_id, name, type, initial_balance, opened_on, icon_key, color_key, created_at, updated_at, version)
         VALUES ('${existingWalletId}', '${uid}', 'Existing M5A Wallet', 'bank', 1500000, '2026-10-01', 'bank', 'indigo', '2026-11-24T05:30:00.000Z', '2026-11-24T05:30:00.000Z', 1);`,
        { database: scratchDb },
      );

      // Apply additive M6A migration on top of seeded M5A database
      await runPsql(m6a, { database: scratchDb });

      // Verify existing wallet is preserved and can be updated via M6A RPC as `authenticated`
      const updateEnv = buildEnvelope({
        ownerId: uid,
        entityType: 'wallets',
        entityId: existingWalletId,
        action: 'update',
        baseVersion: 1,
        localRevision: 2,
        payload: {
          archived_at: null,
          color_key: 'indigo',
          deleted_at: null,
          icon_key: 'bank',
          id: existingWalletId,
          initial_balance: 1500000,
          name: 'Updated After M6A Upgrade',
          opened_on: '2026-10-01',
          type: 'bank',
        },
      });
      const pushSql = `SET ROLE authenticated;
         SELECT set_config('request.jwt.claims', '{"sub":"${uid}","role":"authenticated"}', false);
         SELECT (public.push_sync_operation('${JSON.stringify(updateEnv).replace(/'/g, "''")}'::jsonb))->>'reason';`;
      const denied = await runPsql(pushSql, { database: scratchDb });
      assert.equal(denied.split('\n').pop(), 'sync_owner_not_authorized');
      await runPsql(
        `SELECT cashflow_sync.authorize_sync_owner('${uid}', 'upgrade-test');`,
        { database: scratchDb },
      );
      const out = await runPsql(
        `SET ROLE authenticated;
         SELECT set_config('request.jwt.claims', '{"sub":"${uid}","role":"authenticated"}', false);
         SELECT (public.push_sync_operation('${JSON.stringify(updateEnv).replace(/'/g, "''")}'::jsonb))->>'server_version';`,
        { database: scratchDb },
      );
      assert.equal(out.split('\n').pop(), '2');
      if (process.env.CASHFLOW_TEST_M6B === '1') {
        const migration = fs.readFileSync(path.join(migDir, '20261218000001_m6b_sync_pull_rpc.sql'), 'utf8');
        await runPsql(migration, { database: scratchDb });
        const result = await runPsql(
          `SET ROLE authenticated;
           SELECT set_config('request.jwt.claim.sub', '${uid}', false);
           SELECT public.pull_sync_changes(jsonb_build_object(
             'protocol_version', 1, 'owner_id', '${uid}', 'cursor', 0,
             'high_water', NULL, 'page_size', 200));`,
          { database: scratchDb },
        );
        const page = JSON.parse(result.split('\n').pop());
        assert.equal(page.high_water, 1);
        assert.equal(page.entries[0].version, 2);
        assert.equal(page.entries[0].snapshot.initial_balance, 1500000);
        const preserved = await runPsql(
          "SELECT count(*) FROM public.sync_operation_receipts;", { database: scratchDb },
        );
        assert.equal(preserved.split('\n').pop(), '1');
        console.log('M6B_UPGRADE_OK: seeded wallet, receipt and journal preserved');
      }
      if (process.env.CASHFLOW_TEST_M6C === '1') {
        const m6cMig = fs.readFileSync(path.join(migDir, '20261221000001_m6c_sync_conflict_resolution.sql'), 'utf8');
        await runPsql(m6cMig, { database: scratchDb });
        const acceptEnv = buildEnvelope({
          ownerId: uid,
          entityType: 'wallets',
          entityId: existingWalletId,
          action: 'accept_remote',
          baseVersion: 2,
          localRevision: 3,
          payload: { id: existingWalletId },
        });
        const acceptRaw = await runPsql(
          `SET ROLE authenticated;
           SELECT set_config('request.jwt.claims', '{"sub":"${uid}","role":"authenticated"}', false);
           SELECT public.push_sync_operation('${JSON.stringify(acceptEnv).replace(/'/g, "''")}'::jsonb);`,
          { database: scratchDb },
        );
        const acceptRes = JSON.parse(acceptRaw.split('\n').pop());
        assert.equal(acceptRes.outcome, 'accepted');
        assert.equal(acceptRes.server_version, 2);
        assert.equal(acceptRes.seq, null);
        const seqAfter = await runPsql(
          "SELECT last_seq FROM public.sync_counters;", { database: scratchDb },
        );
        assert.equal(seqAfter.split('\n').pop(), '1');
        const receiptsAfter = await runPsql(
          "SELECT count(*) FROM public.sync_operation_receipts;", { database: scratchDb },
        );
        assert.equal(receiptsAfter.split('\n').pop(), '2');
        console.log('M6C_UPGRADE_OK: accept_remote succeeded on upgraded DB with zero counter/journal bump');
      }
    } finally {
      await runPsql(`DROP DATABASE IF EXISTS ${scratchDb} WITH (FORCE);`);
    }
  });

  if (process.env.CASHFLOW_TEST_M6C === '1') {
    await check('Concurrent accept_remote vs update on same owner serializes cleanly under sync_counters FOR UPDATE', async () => {
      const owner = await createConfirmedUser('m6c-race');
      const walletId = crypto.randomUUID();
      const createRes = await pushRpc(owner.jwt, buildEnvelope({
        ownerId: owner.id, entityType: 'wallets', entityId: walletId, action: 'create', baseVersion: 0, localRevision: 1,
        payload: { archived_at: null, color_key: 'indigo', deleted_at: null, icon_key: 'cash', id: walletId, initial_balance: 100000, name: 'Race', opened_on: '2026-10-01', type: 'cash' },
      }));
      assert.equal(createRes.body.outcome, 'accepted');

      // Launch concurrent update (v1->v2) and accept_remote (at v1) simultaneously
      const [updRes, accRes] = await Promise.all([
        pushRpc(owner.jwt, buildEnvelope({
          ownerId: owner.id, entityType: 'wallets', entityId: walletId, action: 'update', baseVersion: 1, localRevision: 2,
          payload: { archived_at: null, color_key: 'indigo', deleted_at: null, icon_key: 'cash', id: walletId, initial_balance: 100000, name: 'Race v2', opened_on: '2026-10-01', type: 'cash' },
        })),
        pushRpc(owner.jwt, buildEnvelope({
          ownerId: owner.id, entityType: 'wallets', entityId: walletId, action: 'accept_remote', baseVersion: 1, localRevision: 2,
          payload: { id: walletId },
        })),
      ]);
      assert.equal(updRes.status, 200);
      assert.equal(accRes.status, 200);
      assert.equal(updRes.body.outcome, 'accepted');
      assert.equal(updRes.body.server_version, 2);
      // Depending on lock acquisition order, accept_remote EITHER won lock first
      // (accepted v1 with seq=null) OR ran after update (conflict v2 with latest snapshot).
      if (accRes.body.outcome === 'accepted') {
        assert.equal(accRes.body.server_version, 1);
        assert.equal(accRes.body.seq, null);
      } else {
        assert.equal(accRes.body.outcome, 'conflict');
        assert.equal(accRes.body.reason, 'version');
        assert.equal(accRes.body.server_version, 2);
        assert.equal(accRes.body.server_snapshot.name, 'Race v2');
      }
      const changes = await httpJson('/rest/v1/sync_changes?order=seq.asc', {
        headers: userHeaders(owner.jwt),
      });
      assert.deepEqual(changes.body.map((c) => c.seq), [1, 2]);
    });
  }

  console.log(`\nM6A_CONCURRENCY_OK: ${passed}/${passed} checks passed.`);
}

main().catch((err) => {
  console.error('M6A concurrency test failed:', err);
  process.exit(1);
});
