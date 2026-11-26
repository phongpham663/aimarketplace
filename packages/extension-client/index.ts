export type ExtensionCommandResult<T> =
  | { success: true; data: T; error?: never }
  | { success: false; error: string; data?: never }

type Bridge = {
  callExtension?: (id: string, command: string, args: Record<string, unknown>) => Promise<unknown>
}

type HostWindow = Window & { heramind?: Bridge; neomind?: Bridge }

function record(value: unknown): Record<string, unknown> | undefined {
  return value !== null && typeof value === 'object' ? value as Record<string, unknown> : undefined
}

function errorMessage(value: unknown, fallback = 'Extension command failed'): string {
  const body = record(value)
  const error = body?.error
  for (const message of [value, body?.message, error, record(error)?.message, body?.detail]) {
    if (typeof message === 'string' && message.trim()) return message.trim()
  }
  return fallback
}

export async function callExtensionCommand<T>(
  extensionId: string,
  command: string,
  args: Record<string, unknown> = {},
): Promise<ExtensionCommandResult<T>> {
  try {
    const host = typeof window === 'undefined' ? undefined : window as HostWindow
    const bridge = typeof host?.heramind?.callExtension === 'function' ? host.heramind : host?.neomind
    let payload: unknown
    if (typeof bridge?.callExtension === 'function') {
      payload = await bridge.callExtension(extensionId, command, args)
      if (record(payload)?.success === false) return { success: false, error: errorMessage(payload) }
    } else {
      // Bridge-less previews use their same-origin API (or dev proxy).
      const headers: Record<string, string> = { 'Content-Type': 'application/json' }
      try {
        const token = host?.localStorage.getItem('heramind_token') || host?.sessionStorage.getItem('heramind_token_session')
        if (token) headers.Authorization = `Bearer ${token}`
      } catch {
        // Storage is optional in previews.
      }
      const response = await fetch(`/api/extensions/${encodeURIComponent(extensionId)}/command`, {
        method: 'POST', headers, body: JSON.stringify({ command, args }),
      })
      const body: unknown = await response.json().catch(() => undefined)
      const envelope = record(body)
      if (!response.ok || envelope?.success === false) {
        return { success: false, error: errorMessage(body, response.ok ? undefined : `HTTP ${response.status}`) }
      }
      if (envelope?.success !== true) return { success: false, error: 'Invalid extension response' }
      payload = envelope.data
    }

    // The host unwraps only the outer API envelope; null is a valid operation result.
    const operation = record(payload)
    if (typeof operation?.operation_id === 'string' && Object.prototype.hasOwnProperty.call(operation, 'result')) {
      payload = operation.result
    }
    if (payload === undefined) return { success: false, error: 'Invalid extension response' }
    return { success: true, data: payload as T }
  } catch (error) {
    return { success: false, error: errorMessage(error) }
  }
}
