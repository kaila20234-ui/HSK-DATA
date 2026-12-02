export function createTimedCache<T>(
  ttlMs: number,
  now: () => number = Date.now,
) {
  let value: T | undefined;
  let expiresAt = 0;

  return {
    async get(load: () => Promise<T>): Promise<T> {
      if (value !== undefined && now() < expiresAt) return value;
      const loaded = await load();
      value = loaded;
      expiresAt = now() + ttlMs;
      return loaded;
    },
    clear(): void {
      value = undefined;
      expiresAt = 0;
    },
  };
}
