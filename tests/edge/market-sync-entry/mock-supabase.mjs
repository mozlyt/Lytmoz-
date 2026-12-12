export const log = (globalThis.__log = globalThis.__log || []);
export function createClient(url, key, opts) {
  const auth = opts?.global?.headers?.Authorization || null;
  return { rpc: async (fn, args) => { log.push({ fn, args, key, auth }); return globalThis.__rpc(fn, args, key, auth); } };
}
