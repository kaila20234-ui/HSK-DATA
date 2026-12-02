export async function retryWithBackoff<T>(
  action: () => Promise<T>,
  shouldRetry: (error: unknown) => boolean,
  maxRetries = 2,
  sleep: (milliseconds: number) => Promise<void> = (milliseconds) =>
    new Promise((resolve) => setTimeout(resolve, milliseconds)),
): Promise<T> {
  for (let retry = 0; ; retry += 1) {
    try {
      return await action();
    } catch (error) {
      if (retry >= maxRetries || !shouldRetry(error)) throw error;
      await sleep(100 * 2 ** retry);
    }
  }
}
