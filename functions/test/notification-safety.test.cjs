const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');

// Execute real exported handlers, but no real Firebase/admin module is loaded.
function harness(env = {}, claims = {admin: true}, failSend = false) {
  let reads = 0;
  let sends = 0;
  const db = {collection: () => ({get: async () => {
    reads++;
    return {docs: [{data: () => ({fcm_token: 'fake-test-token'})}]};
  }})};
  const modules = {
    'firebase-admin': {
      initializeApp() {},
      firestore: () => db,
      messaging: () => ({send: async () => {
        sends++;
        if (failSend) throw new Error('offline');
      }}),
      auth: () => ({verifyIdToken: async () => {
        if (claims === null) throw new Error('invalid token');
        return claims;
      }}),
      remoteConfig: () => ({getTemplate: async () => ({
        parameters: {notif_purchase_success: {defaultValue: {value: 'Test body'}}},
      })}),
    },
    'firebase-functions/v2/https': {onRequest: handler => handler},
    'firebase-functions/v2/firestore': {
      onDocumentCreated: (_, handler) => handler,
      onDocumentUpdated: (_, handler) => handler,
    },
    'firebase-functions/v2/scheduler': {onSchedule: (_, handler) => handler},
    'firebase-functions/logger': {info() {}, warn() {}, error() {}},
  };
  const exports = {};
  const source = fs.readFileSync(path.join(__dirname, '../src/index.ts'), 'utf8');
  const compiled = ts.transpileModule(source, {compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020,
  }}).outputText;
  vm.runInNewContext(compiled, {
    exports, process: {env}, Date, console,
    require(name) {
      if (!(name in modules)) throw new Error(`Unexpected real dependency: ${name}`);
      return modules[name];
    },
  });
  return {handlers: exports, get reads() {return reads;}, get sends() {return sends;}};
}

async function request(h, {method = 'POST', authorization = 'Bearer fake', token = 'fake-test-token'} = {}) {
  const response = {
    code: 200, body: '',
    status(code) {this.code = code; return this;},
    send(body) {this.body = body; return this;},
  };
  await h.handlers.testSendNotification({
    method, get: () => authorization, body: {token}, query: {token},
  }, response);
  return response;
}

test('CRITICAL production scheduler and test endpoint never send', async () => {
  for (const env of [{}, {ENABLE_TEST_NOTIFICATIONS: 'true'},
    {FUNCTIONS_EMULATOR: 'true'}]) {
    const h = harness(env);
    await h.handlers.scheduledEveryTwoMinutes();
    assert.equal((await request(h)).code, 404);
    assert.equal(h.reads, 0);
    assert.equal(h.sends, 0);
  }
});

const local = {FUNCTIONS_EMULATOR: 'true', ENABLE_TEST_NOTIFICATIONS: 'true'};
test('CRITICAL test endpoint rejects GET, missing auth, invalid auth and non-admin', async () => {
  assert.equal((await request(harness(local), {method: 'GET'})).code, 405);
  assert.equal((await request(harness(local), {authorization: ''})).code, 401);
  assert.equal((await request(harness(local, null))).code, 401);
  const nonAdmin = harness(local, {admin: false});
  assert.equal((await request(nonAdmin)).code, 403);
  assert.equal(nonAdmin.sends, 0);
});

test('MEDIUM authorized local test validates body and reports actual send failure', async () => {
  const h = harness(local);
  assert.equal((await request(h, {token: 123})).code, 400);
  assert.equal((await request(h)).code, 200);
  assert.equal(h.sends, 1);
  assert.equal((await request(harness(local, {admin: true}, true))).code, 502);
});

test('CRITICAL failed sends never mark purchase notification as delivered', async () => {
  for (const fail of [true, false]) {
    const h = harness({}, {admin: true}, fail);
    let updates = 0;
    await h.handlers.onUserCreated({data: {
      data: () => ({fcm_token: 'fake-test-token', segment: 'active_subscription'}),
      ref: {update: async () => {updates++;}},
    }});
    assert.equal(h.sends, 1);
    assert.equal(updates, fail ? 0 : 1);
  }
});
