export type NotificationPreferences =
  | { messages?: boolean; offers?: boolean }
  | null;

/** Returns false only when the recipient explicitly disabled this category. */
export function shouldSendPush(
  preferences: NotificationPreferences,
  messageType: string,
): boolean {
  if (!preferences) return true;
  if (messageType === 'offer') return preferences.offers !== false;
  return preferences.messages !== false;
}
