/**
 * Backend origin for fetch/axios.
 * Leave VITE_API_URL empty to call the same host that served the page.
 * Vite dev proxies those calls to the local backend. The production reverse
 * proxy does the same, so one frontend build works on the server IP and on
 * rafikiai.co.ke. Set VITE_API_URL only when the UI and API are on different hosts.
 */
export const API_BASE_URL: string = (import.meta.env.VITE_API_URL || '').trim();

export function isUnreachableServerError(err: unknown): boolean {
  if (err instanceof TypeError && /fetch|network/i.test(err.message)) return true;
  if (err && typeof err === 'object' && 'message' in err) {
    return /failed to fetch|networkerror|load failed/i.test(String((err as { message: unknown }).message));
  }
  return false;
}

export function unreachableServerMessage(): string {
  return 'Cannot reach the Rafiki server. Start the backend on port 8000, then try again.';
}
