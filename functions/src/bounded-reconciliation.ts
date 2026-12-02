export interface ReconciliationCounts {
  total: number;
  attempted: number;
  failed: number;
  skipped: number;
}

export async function processBounded<T>(
  items: readonly T[],
  options: {
    concurrency: number;
    timeBudgetMs: number;
    now?: () => number;
  },
  processItem: (item: T) => Promise<boolean>,
  onError: (item: T, error: unknown) => void,
): Promise<ReconciliationCounts> {
  const now = options.now ?? Date.now;
  const deadline = now() + options.timeBudgetMs;
  let nextIndex = 0;
  let attempted = 0;
  let failed = 0;

  const worker = async (): Promise<void> => {
    while (now() < deadline) {
      const index = nextIndex;
      if (index >= items.length) return;
      nextIndex += 1;
      const item = items[index];
      if (item === undefined) return;
      attempted += 1;
      try {
        if (!(await processItem(item))) failed += 1;
      } catch (error) {
        failed += 1;
        onError(item, error);
      }
    }
  };

  const workerCount = Math.min(
    items.length,
    Math.max(1, Math.floor(options.concurrency)),
  );
  await Promise.all(Array.from({ length: workerCount }, () => worker()));
  return {
    total: items.length,
    attempted,
    failed,
    skipped: items.length - attempted,
  };
}
