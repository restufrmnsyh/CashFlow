/** Real local GoTrue/PostgREST pull tests. Use only with the disposable stack. */
import { strict as assert } from 'node:assert';
import { createHash, randomUUID } from 'node:crypto';
import { execFileSync, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';

const baseUrl = new URL(process.env.SUPABASE_URL ?? 'http://localhost:54321');
const key = process.env.SUPABASE_PUBLISHABLE_KEY;
const secret = process.env.SUPABASE_SECRET_KEY;
if (!['localhost', '127.0.0.1', '[::1]'].includes(baseUrl.hostname) ||
    baseUrl.protocol !== 'http:' || !key || !secret) {
  throw new Error('Requires disposable loopback Supabase API and local keys.');
}

const psql = ['exec', '-i', 'supabase_db_cashflow', 'psql', '-X', '-U', 'postgres',
  '-v', 'ON_ERROR_STOP=1', '-qAt'];
const sql = (statement) => execFileSync('docker', [...psql, '-c', statement], { encoding: 'utf8' }).trim();
const literal = (value) => "'" + value.replaceAll("'", "''") + "'";
const json = (value) => literal(JSON.stringify(value)) + '::jsonb';

async function request(path, { method = 'POST', body, token, admin = false } = {}) {
  const response = await fetch(new URL(path, baseUrl), {
    method, redirect: 'error',
    headers: {
      apikey: admin ? secret : key,
      'Content-Type': 'application/json',
      ...(token ? { Authorization: 'Bearer ' + token } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(20000),
  });
  const text = await response.text();
  return { status: response.status, size: Buffer.byteLength(text), data: text ? JSON.parse(text) : null };
}

async function owner() {
  const email = randomUUID() + '@example.test';
  const password = 'M6Bfixture!' + randomUUID();
  const created = await request('/auth/v1/admin/users', {
    admin: true, body: { email, password, email_confirm: true },
  });
  assert.ok([200, 201].includes(created.status), 'create disposable GoTrue owner');
  const signed = await request('/auth/v1/token?grant_type=password', { body: { email, password } });
  assert.equal(signed.status, 200, 'obtain a real owner session');
  assert.equal(signed.data.user.id, created.data.id);
  return { id: created.data.id, token: signed.data.access_token };
}

const pull = (who, values = {}, token = who.token) => request('/rest/v1/rpc/pull_sync_changes', {
  token, body: { p_request: {
    protocol_version: 1, owner_id: who.id, cursor: 0, high_water: null, page_size: 200, ...values,
  } },
});
const push = (who, envelope) => request('/rest/v1/rpc/push_sync_operation', {
  token: who.token, body: { p_envelope: envelope },
});
const authorize = ({ id }) => sql("SELECT cashflow_sync.authorize_sync_owner(" + literal(id) + ", 'm6b-local-http');");

function walletOperation(who, id = randomUUID(), base = 0) {
  // All keys are ASCII and explicitly sorted to satisfy the M6A canonical hash.
  const payload = {
    archived_at: null, color_key: 'indigo', deleted_at: null, icon_key: 'cash',
    id, initial_balance: 525000, name: 'Tunai versi ' + (base + 1),
    opened_on: '2026-11-01', type: 'cash',
  };
  const core = {
    action: base === 0 ? 'create' : 'update', base_version: base, entity_id: id,
    entity_type: 'wallets', local_revision: base + 1, payload, protocol_version: 1,
  };
  return {
    ...core, owner_id: who.id, operation_id: randomUUID(),
    payload_hash: createHash('sha256').update(JSON.stringify(core)).digest('hex'),
  };
}

async function heldWriter(who, envelope) {
  const child = spawn('docker', psql, { stdio: ['pipe', 'pipe', 'pipe'], windowsHide: true });
  child.stderr.resume();
  const lineReader = createInterface({ input: child.stdout });
  const finished = new Promise((resolve) => {
    child.once('exit', (code) => resolve(code));
    child.once('error', () => resolve(1));
  });
  // Close explicitly even if an assertion fails, so the local lock is released.
  function close(commit = false) {
    if (!child.stdin.destroyed) child.stdin.end(commit ? 'COMMIT;\n' : 'ROLLBACK;\n');
    return finished;
  }
  const signal = new Promise((resolve) => {
    lineReader.on('line', (line) => {
      if (line === '2') resolve(true);
    });
    finished.then(() => resolve(false));
  });
  child.stdin.on('error', () => {});
  child.stdin.write('BEGIN; SET LOCAL ROLE authenticated;\n' +
    "SELECT set_config('request.jwt.claim.sub', " + literal(who.id) + ", true);\n" +
    "SELECT public.push_sync_operation(" + json(envelope) + ")->>'seq';\n");
  let timer;
  try {
    const ready = await Promise.race([signal, new Promise((resolve) => {
      timer = setTimeout(() => resolve(false), 10000);
    })]);
    if (!ready) throw new Error('Local writer did not reach the held sequence.');
    return close;
  } catch (error) {
    await close();
    throw error;
  } finally {
    clearTimeout(timer);
  }
}

const revoke = ({ id }) => sql("SELECT cashflow_sync.revoke_sync_owner(" + literal(id) + ", 'm6b-local-http-revoke');");

let passed = 0;
async function check(name, fn) {
  await fn();
  passed += 1;
  console.log(`ok ${passed} - ${name}`);
}

const a = await owner();
const b = await owner();

await check('anonymous caller rejected on pull_sync_changes', async () => {
  const res = await request('/rest/v1/rpc/pull_sync_changes', {
    body: { p_request: { protocol_version: 1, owner_id: a.id, cursor: 0, high_water: null, page_size: 1 } },
  });
  assert.ok(res.status === 401 || res.status === 403, `Expected 401/403, got ${res.status}`);
});

await check('unauthorized authenticated owner receives HTTP 403 sync_owner_not_authorized', async () => {
  const denied = await pull(a);
  assert.equal(denied.status, 403, `Expected HTTP 403, got ${denied.status}: ${JSON.stringify(denied.data)}`);
  assert.equal(denied.data.message, 'sync_owner_not_authorized');
});

await check('authorized empty owner returns H=0 without provisioning counter; spoofed & invalid windows rejected', async () => {
  authorize(a);
  authorize(b);
  const empty = await pull(a);
  assert.deepEqual([empty.status, empty.data.high_water, empty.data.next_cursor, empty.data.complete], [200, 0, 0, true]);
  assert.equal(sql('SELECT count(*) FROM public.sync_counters WHERE user_id=' + literal(a.id)), '0');
  assert.equal((await pull(a, { owner_id: b.id })).status, 403);
  assert.equal((await pull(b, { high_water: 1, cursor: 1 })).status, 400);
  for (const input of [{ cursor: -1 }, { high_water: -1 }, { page_size: 201 }, { protocol_version: 2 }]) {
    assert.equal((await pull(a, input)).status, 400, 'invalid protocol window rejected');
  }
});

await check('concurrent first push + parallel pulls never trigger READ COMMITTED false-positive invalid_history', async () => {
  for (let round = 0; round < 5; round++) {
    const fresh = await owner();
    authorize(fresh);
    const op = walletOperation(fresh);
    const [pushRes, ...pullResults] = await Promise.all([
      push(fresh, op),
      ...Array.from({ length: 8 }, () => pull(fresh)),
    ]);
    assert.equal(pushRes.status, 200);
    assert.equal(pushRes.data.seq, 1);
    for (const res of pullResults) {
      assert.equal(res.status, 200, `Unexpected pull failure during concurrent first push: ${JSON.stringify(res.data)}`);
      assert.ok(
        (res.data.high_water === 0 && res.data.entries.length === 0 && res.data.complete === true) ||
        (res.data.high_water === 1 && res.data.entries.length === 1 && res.data.entries[0].seq === 1 && res.data.complete === true),
        `Inconsistent pull snapshot: ${JSON.stringify(res.data)}`,
      );
    }
  }
});

await check('captured high-water, held uncommitted writer rollback, incremental pull, and M6A exact replay', async () => {
  const first = walletOperation(a);
  assert.equal((await push(a, first)).data.seq, 1);
  const holding = await heldWriter(a, walletOperation(a));
  try {
    const during = await pull(a, { page_size: 1 });
    assert.equal(during.data.high_water, 1, 'the held write is still invisible');
    assert.equal(during.data.entries[0].seq, 1);
    const later = walletOperation(a);
    const waiting = push(a, later);
    assert.equal(await holding(false), 0, 'uncommitted sequence rolled back');
    assert.equal((await waiting).data.seq, 2, 'waiting write reuses sequence without a gap');
    const stable = await pull(a, { cursor: 1, high_water: 1, page_size: 1 });
    assert.deepEqual(stable.data.entries, []);
    assert.equal(stable.data.complete, true);
    const changed = await pull(a, { cursor: 1, page_size: 1 });
    assert.deepEqual(changed.data.entries.map((entry) => entry.seq), [2]);
    assert.equal((await push(a, later)).data.seq, 2, 'M6A exact replay stable');
  } finally {
    await holding(false);
  }
  assert.equal((await pull(b)).data.high_water, 0, 'another owner cannot see A history');
});

await check('revoked owner receives HTTP 403 on pull and reauthorization restores access', async () => {
  revoke(a);
  const denied = await pull(a);
  assert.equal(denied.status, 403);
  assert.equal(denied.data.message, 'sync_owner_not_authorized');
  authorize(a);
  const restored = await pull(a);
  assert.equal(restored.status, 200);
  assert.equal(restored.data.high_water, 2);
});

await check('768 KiB wire byte bound splits 120 large 200-wallet snapshots cleanly across pages', async () => {
  // Isolate the byte-bound contract from wallet creation overhead. Each retained
  // snapshot has the largest supported sorted membership, as produced by M6A.
  sql("INSERT INTO public.sync_counters(user_id,last_seq) VALUES (" + literal(b.id) + ",120);" +
    "INSERT INTO public.sync_changes(user_id,seq,entity_type,entity_id,version,payload,committed_at) " +
    "SELECT " + literal(b.id) + ", n, 'safe_to_spend_configs'," +
    "'5a200000-0000-4000-8000-000000000001',n," +
    "jsonb_build_object('id','5a200000-0000-4000-8000-000000000001','version',n," +
    "'selection_mode','selected','wallet_ids',(SELECT jsonb_agg('5a100000-0000-4000-8000-' || lpad(i::text,12,'0') ORDER BY i) FROM generate_series(1,200) i)," +
    "'created_at',1797552000000,'updated_at',1797552000000,'deleted_at',NULL," +
    "'planned_obligations',300000,'emergency_reserve',47500,'next_income_on','2026-12-25'),now()" +
    " FROM generate_series(1,120) n;");
  const large = await pull(b);
  assert.equal(large.status, 200);
  assert.equal(large.data.high_water, 120);
  assert.ok(large.size <= 786432 && large.data.entries.length > 0 && !large.data.complete);
  assert.equal(large.data.entries[0].snapshot.wallet_ids.length, 200);
  const remainder = await pull(b, { cursor: large.data.next_cursor, high_water: 120 });
  assert.equal(remainder.data.complete, true);
  const seen = [...large.data.entries, ...remainder.data.entries].map((entry) => entry.seq);
  assert.deepEqual(seen, Array.from({ length: 120 }, (_, index) => index + 1));
});

console.log(`\nM6B_HTTP_SECURITY_OK: ${passed}/${passed} checks passed.`);

