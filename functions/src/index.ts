import * as admin from "firebase-admin";
import { onCall, HttpsError, onRequest } from "firebase-functions/v2/https";
import { onDocumentCreated, onDocumentUpdated } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import * as logger from "firebase-functions/logger";

// ---------------------------------------------------------------------------
// Initialization
// ---------------------------------------------------------------------------
admin.initializeApp();

const db = admin.firestore();
const messaging = admin.messaging();

// ---------------------------------------------------------------------------
// Types
// ---------------------------------------------------------------------------
type Segment = "no_subscription" | "active_subscription" | "churned" | "all";

interface UserDoc {
  fcm_token?: string;
  segment?: Segment;
  timezone?: string; // Stored as string offset (e.g. "5", "-8")
  onboarding_completed_at?: admin.firestore.Timestamp;
  subscribed_at?: admin.firestore.Timestamp;
  churned_at?: admin.firestore.Timestamp;
  last_active_at?: admin.firestore.Timestamp;
  notifications_sent?: Record<string, boolean>;
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/** Fetch a string value from Remote Config */
async function getRemoteConfigValue(key: string): Promise<string> {
  try {
    const rc = admin.remoteConfig();
    const template = await rc.getTemplate();
    const param = template.parameters[key];
    if (param?.defaultValue && "value" in param.defaultValue) {
      return (param.defaultValue as any).value as string;
    }
  } catch (e) {
    logger.warn(`Remote Config key "${key}" not found, using empty string`, e);
  }
  return "";
}

/** Send FCM notification to a single token */
async function sendToToken(
  token: string,
  body: string,
  data?: Record<string, string>,
): Promise<void> {
  if (!body) return;
  await messaging.send({
    token,
    notification: { title: "Hertz Frequencies", body },
    data: data ?? {},
    android: { priority: "high" },
    apns: { payload: { aps: { sound: "default" } } },
  });
}

/** Days since a Firestore Timestamp */
function daysSince(ts: admin.firestore.Timestamp | undefined): number {
  if (!ts) return -1;
  return Math.floor((Date.now() - ts.toMillis()) / 86_400_000);
}

/** Hours since a Firestore Timestamp */
function hoursSince(ts: admin.firestore.Timestamp | undefined): number {
  if (!ts) return -1;
  return Math.floor((Date.now() - ts.toMillis()) / 3_600_000);
}

// ---------------------------------------------------------------------------
// Firestore triggers (v2)
// ---------------------------------------------------------------------------

/** Called when a new user document is created (after onboarding) */
export const onUserCreated = onDocumentCreated("users/{userId}", async (event) => {
  const user = event.data?.data() as UserDoc;
  if (!user || !user.fcm_token) return;

  if (user.segment === "active_subscription") {
    const body = await getRemoteConfigValue("notif_purchase_success");
    if (body) {
      await sendToToken(user.fcm_token, body, { type: "purchase_success" });
      await event.data?.ref.update({ "notifications_sent.purchase_success": true });
    }
  }
});

/** Called when a user document is updated */
export const onUserUpdated = onDocumentUpdated("users/{userId}", async (event) => {
  const before = event.data?.before.data() as UserDoc;
  const after = event.data?.after.data() as UserDoc;

  if (!after || !after.fcm_token) return;

  // New purchase → send immediately
  if (
    before.segment !== "active_subscription" &&
    after.segment === "active_subscription" &&
    !after.notifications_sent?.["purchase_success"]
  ) {
    const body = await getRemoteConfigValue("notif_purchase_success");
    if (body) {
      await sendToToken(after.fcm_token, body, { type: "purchase_success" });
      await event.data?.after.ref.update({
        "notifications_sent.purchase_success": true,
      });
    }
  }
});

// ---------------------------------------------------------------------------
// Scheduled triggers (v2)
// ---------------------------------------------------------------------------

/** Scheduled: no_subscription funnel (runs every hour) */
export const scheduledNoSubNotifications = onSchedule("every 1 hours", async () => {
  const usersSnap = await (
    db.collection("users") as admin.firestore.CollectionReference<UserDoc>
  )
    .where("segment", "==", "no_subscription")
    .get();

  for (const doc of usersSnap.docs) {
    const user = doc.data();
    if (!user.fcm_token) continue;
    const sent = user.notifications_sent ?? {};
    const hours = hoursSince(user.onboarding_completed_at);
    const days = daysSince(user.onboarding_completed_at);

    if (hours >= 1 && !sent["no_sub_1h"]) {
      const body = await getRemoteConfigValue("notif_no_sub_1h");
      await sendToToken(user.fcm_token, body, { type: "no_sub_1h" })
        .then(() => doc.ref.update({ "notifications_sent.no_sub_1h": true }))
        .catch((e: Error) => logger.error(e.message));
    }
    if (days >= 2 && !sent["no_sub_day2"]) {
      const body = await getRemoteConfigValue("notif_no_sub_day2");
      await sendToToken(user.fcm_token, body, { type: "no_sub_day2" })
        .then(() => doc.ref.update({ "notifications_sent.no_sub_day2": true }))
        .catch((e: Error) => logger.error(e.message));
    }
    if (days >= 5 && !sent["no_sub_day5"]) {
      const body = await getRemoteConfigValue("notif_no_sub_day5");
      await sendToToken(user.fcm_token, body, { type: "no_sub_day5" })
        .then(() => doc.ref.update({ "notifications_sent.no_sub_day5": true }))
        .catch((e: Error) => logger.error(e.message));
    }
    if (days >= 7 && !sent["no_sub_day7"]) {
      const body = await getRemoteConfigValue("notif_no_sub_day7");
      await sendToToken(user.fcm_token, body, { type: "no_sub_day7" })
        .then(() => doc.ref.update({ "notifications_sent.no_sub_day7": true }))
        .catch((e: Error) => logger.error(e.message));
    }
  }
});

/** Scheduled: inactivity triggers for ALL users (runs every 6 hours) */
export const scheduledInactivityNotifications = onSchedule("every 6 hours", async () => {
  const INACTIVITY_DAYS = [2, 4, 7, 10, 15, 20, 30] as const;
  const usersSnap = await (db.collection("users") as admin.firestore.CollectionReference<UserDoc>).get();

  for (const doc of usersSnap.docs) {
    const user = doc.data();
    if (!user.fcm_token) continue;
    const sent = user.notifications_sent ?? {};
    const inactiveDays = daysSince(user.last_active_at);

    for (const day of INACTIVITY_DAYS) {
      const key = `inactive_day${day}`;
      if (inactiveDays >= day && !sent[key]) {
        const body = await getRemoteConfigValue(`notif_${key}`);
        await sendToToken(user.fcm_token, body, { type: key })
          .then(() => doc.ref.update({ [`notifications_sent.${key}`]: true }))
          .catch((e: Error) => logger.error(e.message));
        break;
      }
    }
  }
});

/** Scheduled: Monday at 10:00 local time */
export const scheduledWeeklyMonday = onSchedule("every 1 hours", async () => {
  const now = new Date();
  const utcHour = now.getUTCHours();
  const utcDay = now.getUTCDay();

  const usersSnap = await (db.collection("users") as admin.firestore.CollectionReference<UserDoc>).get();
  const body = await getRemoteConfigValue("notif_weekly_monday");
  if (!body) return;

  for (const doc of usersSnap.docs) {
    const user = doc.data();
    if (!user.fcm_token || !user.timezone) continue;

    const offset = parseInt(user.timezone, 10);
    if (isNaN(offset)) continue;

    let localHour = Math.floor(utcHour + offset);
    let localDay = utcDay;

    if (localHour >= 24) { localHour -= 24; localDay = (localDay + 1) % 7; }
    else if (localHour < 0) { localHour += 24; localDay = (localDay - 1 + 7) % 7; }

    if (localDay === 1 && localHour === 10) {
      const weekNum = Math.floor(now.getTime() / (7 * 86400000));
      const notifKey = `weekly_monday_${weekNum}`;
      if (!user.notifications_sent?.[notifKey]) {
        await sendToToken(user.fcm_token, body, { type: "weekly_monday" })
          .then(() => doc.ref.update({ [`notifications_sent.${notifKey}`]: true }))
          .catch((e: Error) => logger.error(e.message));
      }
    }
  }
});

/** Scheduled: churned users Day 1 */
export const scheduledChurnedNotifications = onSchedule("every 6 hours", async () => {
  const usersSnap = await (db.collection("users") as admin.firestore.CollectionReference<UserDoc>)
    .where("segment", "==", "churned")
    .get();

  for (const doc of usersSnap.docs) {
    const user = doc.data();
    if (!user.fcm_token) continue;
    const sent = user.notifications_sent ?? {};
    const days = daysSince(user.churned_at);

    if (days >= 1 && !sent["churned_day1"]) {
      const body = await getRemoteConfigValue("notif_churned_day1");
      await sendToToken(user.fcm_token, body, { type: "churned_day1" })
        .then(() => doc.ref.update({ "notifications_sent.churned_day1": true }))
        .catch((e: Error) => logger.error(e.message));
    }
  }
});

// ---------------------------------------------------------------------------
// HTTP Callables (v2)
// ---------------------------------------------------------------------------

export const updateUserProfile = onCall(async (request) => {
  const data = request.data as { fcmToken?: string; segment?: Segment; event?: string; timezone?: string };
  if (!data.fcmToken) throw new HttpsError("invalid-argument", "No token provided");

  const docId = data.fcmToken.slice(-28);
  const ref = db.collection("users").doc(docId) as admin.firestore.DocumentReference<UserDoc>;

  const update: Partial<UserDoc> = {
    fcm_token: data.fcmToken,
    last_active_at: admin.firestore.FieldValue.serverTimestamp() as admin.firestore.Timestamp,
  };

  if (data.segment) update.segment = data.segment;
  if (data.timezone) update.timezone = data.timezone;
  if (data.event === "onboarding_complete") {
    update.onboarding_completed_at = admin.firestore.FieldValue.serverTimestamp() as admin.firestore.Timestamp;
  }
  if (data.segment === "active_subscription") {
    update.subscribed_at = admin.firestore.FieldValue.serverTimestamp() as admin.firestore.Timestamp;
  }
  if (data.segment === "churned") {
    update.churned_at = admin.firestore.FieldValue.serverTimestamp() as admin.firestore.Timestamp;
  }

  await ref.set(update, { merge: true });
  return { success: true };
});

export const pingActive = onCall(async (request) => {
  const data = request.data as { fcmToken?: string };
  if (!data.fcmToken) return { success: false };
  const docId = data.fcmToken.slice(-28);
  await db.collection("users").doc(docId).set(
    {
      last_active_at: admin.firestore.FieldValue.serverTimestamp(),
      fcm_token: data.fcmToken,
    },
    { merge: true },
  );
  return { success: true };
});

export const testSendNotification = onRequest(async (req, res) => {
  const token = req.query.token as string;
  if (!token) {
    res.status(400).send("No token provided");
    return;
  }

  const body = await getRemoteConfigValue("notif_weekly_monday");

  try {
    await sendToToken(token, body || "Test notification 🎵", {
      type: "test",
    });
    res.status(200).send("Notification sent successfully!");
  } catch (e: any) {
    res.status(500).send(`Error: ${e.message}`);
  }
});
