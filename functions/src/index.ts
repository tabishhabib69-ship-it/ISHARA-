/**
 * Ishara Cloud Functions.
 *
 * See a full list of supported triggers at https://firebase.google.com/docs/functions
 */

import {setGlobalOptions} from "firebase-functions";
import {onDocumentCreated} from "firebase-functions/v2/firestore";
import * as logger from "firebase-functions/logger";
import {initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import {getMessaging} from "firebase-admin/messaging";

// For cost control, you can set the maximum number of containers that can be
// running at the same time. This helps mitigate the impact of unexpected
// traffic spikes by instead downgrading performance. This limit is a
// per-function limit. You can override the limit for each function using the
// `maxInstances` option in the function's options, e.g.
// `onRequest({ maxInstances: 5 }, (req, res) => { ... })`.
setGlobalOptions({maxInstances: 10});

initializeApp();

/**
 * Messaging: push a notification to the recipient of a new chat message so
 * it arrives even when their app is closed. The app stores device tokens in
 * the private users/{uid}.fcmTokens array. When the app is open it shows its
 * own notification and ignores pushes with data.type == "chat".
 */
export const onChatMessageCreated = onDocumentCreated(
  "conversations/{convId}/messages/{msgId}",
  async (event) => {
    const msg = event.data?.data();
    if (!msg) return;
    const db = getFirestore();
    const convId = event.params.convId;
    const conv = (await db.doc(`conversations/${convId}`).get()).data();
    if (!conv) return;

    const senderId = msg.senderId as string;
    const recipientId = (conv.participants as string[])
      .find((u) => u !== senderId);
    if (!recipientId) return;

    const [recipient, sender] = await Promise.all([
      db.doc(`users/${recipientId}`).get(),
      db.doc(`profiles/${senderId}`).get(),
    ]);
    const tokens = (recipient.get("fcmTokens") as string[] | undefined) ?? [];
    if (tokens.length === 0) return;

    const name = (sender.get("name") as string | undefined) ?? "Ishara";
    const text = String(msg.text ?? "");
    const body = (msg.source === "gesture" ? "✋ " : "") +
      (text.length > 180 ? text.slice(0, 180) + "…" : text);

    const res = await getMessaging().sendEachForMulticast({
      tokens,
      notification: {title: name, body},
      data: {type: "chat", convId, senderId},
      android: {
        priority: "high",
        notification: {channelId: "ishara_messages", tag: convId},
      },
    });

    // Drop tokens of uninstalled apps / signed-out devices.
    const stale = res.responses
      .map((r, i) => (r.error &&
        ["messaging/registration-token-not-registered",
          "messaging/invalid-registration-token"]
          .includes(r.error.code)) ? tokens[i] : null)
      .filter((t): t is string => t !== null);
    if (stale.length > 0) {
      await db.doc(`users/${recipientId}`)
        .update({fcmTokens: FieldValue.arrayRemove(...stale)});
    }
    logger.info("chat push", {convId, sent: res.successCount,
      failed: res.failureCount});
  });
