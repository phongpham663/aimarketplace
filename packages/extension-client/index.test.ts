import assert from 'node:assert/strict'
import { test, type TestContext } from 'node:test'
import { callExtensionCommand } from './index.ts'

function setWindow(t: TestContext, value: unknown) {
  Object.defineProperty(globalThis, 'window', { configurable: true, value })
  t.after(() => Reflect.deleteProperty(globalThis, 'window'))
}

test('uses the HeraMind bridge and unwraps only the operation result', async (t) => {
  const result = { result: 'extension field', success: false, temperature_c: 24 }
  const primary = t.mock.fn(async () => ({ operation_id: 'op-1', result }))
  const legacy = t.mock.fn()
  const fetch = t.mock.method(globalThis, 'fetch')
  setWindow(t, { heramind: { callExtension: primary }, neomind: { callExtension: legacy } })

  const args = { city: 'Da Nang' }
  assert.deepEqual(await callExtensionCommand('weather-forecast-2', 'get_weather', args), { success: true, data: result })
  assert.deepEqual(primary.mock.calls[0].arguments, ['weather-forecast-2', 'get_weather', args])
  assert.equal(primary.mock.callCount(), 1)
  assert.equal(legacy.mock.callCount(), 0)
  assert.equal(fetch.mock.callCount(), 0)
})

test('accepts the legacy alias and preserves null, false, and bare results', async (t) => {
  let payload: unknown
  setWindow(t, { heramind: {}, neomind: { callExtension: async () => payload } })

  for (const result of [null, false, 0]) {
    payload = { operation_id: 'op-2', result }
    assert.deepEqual(await callExtensionCommand('paddle-ocr-vl', 'health'), { success: true, data: result })
  }
  for (const result of [{ result: null, status: 'ok' }, { operation_id: 'extension field' }]) {
    payload = result
    assert.deepEqual(await callExtensionCommand('paddle-ocr-vl', 'health'), { success: true, data: result })
  }
})

test('normalizes bridge failures without retry or fallback', async (t) => {
  const primary = t.mock.fn(async () => { throw new Error('NotRunning') })
  const legacy = t.mock.fn()
  const fetch = t.mock.method(globalThis, 'fetch')
  setWindow(t, { heramind: { callExtension: primary }, neomind: { callExtension: legacy } })

  assert.deepEqual(await callExtensionCommand('weather-forecast', 'get_weather'), { success: false, error: 'NotRunning' })
  assert.equal(primary.mock.callCount(), 1)
  assert.equal(legacy.mock.callCount(), 0)
  assert.equal(fetch.mock.callCount(), 0)
})

test('uses the same-origin preview API only without a bridge', async (t) => {
  setWindow(t, {
    localStorage: { getItem: () => null },
    sessionStorage: { getItem: (key: string) => key === 'heramind_token_session' ? 'preview-token' : null },
  })
  const fetch = t.mock.method(globalThis, 'fetch', async () => Response.json({
    success: true, data: { operation_id: 'op-3', result: null },
  }))

  assert.deepEqual(await callExtensionCommand('paddle-ocr-vl', 'health'), { success: true, data: null })
  assert.deepEqual(fetch.mock.calls[0].arguments, ['/api/extensions/paddle-ocr-vl/command', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer preview-token' },
    body: '{"command":"health","args":{}}',
  }])
  assert.equal(fetch.mock.callCount(), 1)
})

test('shows preview API errors and handles non-JSON HTTP failures', async (t) => {
  setWindow(t, {})
  let response = Response.json({ success: false, error: { code: 'BAD_REQUEST', message: 'Image too large' } }, { status: 400 })
  const fetch = t.mock.method(globalThis, 'fetch', async () => response)

  assert.deepEqual(await callExtensionCommand('paddle-ocr-vl', 'recognize'), { success: false, error: 'Image too large' })
  response = new Response('Service temporarily unavailable', { status: 502 })
  assert.deepEqual(await callExtensionCommand('paddle-ocr-vl', 'recognize'), { success: false, error: 'HTTP 502' })
  assert.equal(fetch.mock.callCount(), 2)
})
