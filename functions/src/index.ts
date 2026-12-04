import * as admin from "firebase-admin";
import { onRequest } from "firebase-functions/v2/https";
import {
  onDocumentCreated,
  onDocumentUpdated,
} from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import * as logger from "firebase-functions/logger";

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
  timezone?: string;
  onboarding_completed_at?: admin.firestore.Timestamp;
  subscribed_at?: admin.firestore.Timestamp;
  churned_at?: admin.firestore.Timestamp;
  last_active_at?: admin.firestore.Timestamp;
  notifications_sent?: Record<string, boolean>;
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

async function getRemoteConfigValue(key: string): Promise<string> {
  try {
    const rc = admin.remoteConfig();
    const template = await rc.getTemplate();
    const param = template.parameters[key];

    const value =
      param?.defaultValue && "value" in param.defaultValue
        ? (param.defaultValue as any).value
        : "";

    logger.info(`RemoteConfig [${key}] =`, value);
    return value;
  } catch (e) {
    logger.error(`RemoteConfig error for key: ${key}`, e);
    return "";
  }
}

/**
 * FIX 1: Invalid tokens are now deleted from Firestore automatically.
 */
async function sendToToken(
  token: string,
  body: string,
  data?: Record<string, string>,
) {
  if (!token || !body) {
    logger.warn("Skipping notification (missing token/body)");
    return false;
  }

  try {
    await messaging.send({
      token,
      notification: { title: "Hertz Frequencies", body },
      data: data ?? {},
      android: { priority: "high" },
      apns: { payload: { aps: { sound: "default" } } },
    });

    logger.info("Notification sent");
    return true;
  } catch (e: any) {
    logger.error("FCM error:", e.message);

    if (
      e.code === "messaging/registration-token-not-registered" ||
      e.code === "messaging/invalid-registration-token"
    ) {
      logger.warn("Invalid notification token; removing stale registration");

      try {
        const snap = await db
          .collection("users")
          .where("fcm_token", "==", token)
          .get();

        const batch = db.batch();
        snap.docs.forEach((doc) => {
          batch.update(doc.ref, {
            fcm_token: admin.firestore.FieldValue.delete(),
          });
        });
        await batch.commit();
        logger.info("Removed invalid token from", snap.size, "user(s)");
      } catch (cleanupError) {
        logger.error("Failed to remove invalid token:", cleanupError);
      }
    }
    return false;
  }
}

function daysSince(ts?: admin.firestore.Timestamp) {
  if (!ts) return -1;
  return Math.floor((Date.now() - ts.toMillis()) / 86400000);
}

function hoursSince(ts?: admin.firestore.Timestamp) {
  if (!ts) return -1;
  return Math.floor((Date.now() - ts.toMillis()) / 3600000);
}

/**
 * FIX 2: Week number helper so weekly_monday key resets every week.
 */
function getWeekNumber(date: Date): number {
  const d = new Date(date);
  d.setHours(0, 0, 0, 0);
  d.setDate(d.getDate() + 3 - ((d.getDay() + 6) % 7));
  const week1 = new Date(d.getFullYear(), 0, 4);
  return (
    1 +
    Math.round(
      ((d.getTime() - week1.getTime()) / 86400000 -
        3 +
        ((week1.getDay() + 6) % 7)) /
        7,
    )
  );
}

// ---------------------------------------------------------------------------
// Firestore triggers
// ---------------------------------------------------------------------------

export const onUserCreated = onDocumentCreated(
  "users/{userId}",
  async (event) => {
    const user = event.data?.data() as UserDoc;

    if (!user?.fcm_token) return;

    logger.info("New user created:", {
      last_active_at: user.last_active_at,
    });

    if (user.segment === "active_subscription") {
      const body = await getRemoteConfigValue("notif_purchase_success");

      if (!await sendToToken(user.fcm_token, body, { type: "purchase_success" })) return;

      await event.data?.ref.update({
        "notifications_sent.purchase_success": true,
      });
    }
  },
);

export const onUserUpdated = onDocumentUpdated(
  "users/{userId}",
  async (event) => {
    const before = event.data?.before.data() as UserDoc;
    const after = event.data?.after.data() as UserDoc;

    if (!after?.fcm_token) return;

    if (
      before.segment !== "active_subscription" &&
      after.segment === "active_subscription" &&
      !after.notifications_sent?.["purchase_success"]
    ) {
      const body = await getRemoteConfigValue("notif_purchase_success");

      if (!await sendToToken(after.fcm_token, body, {
        type: "purchase_success",
      })) return;

      await event.data?.after.ref.update({
        "notifications_sent.purchase_success": true,
      });
    }
  },
);

// ---------------------------------------------------------------------------
// Scheduled: No Subscription
// ---------------------------------------------------------------------------

export const scheduledNoSubNotifications = onSchedule(
  "every 1 hours",
  async () => {
    logger.info("Running No Subscription Notifications");

    const snap = await db
      .collection("users")
      .where("segment", "==", "no_subscription")
      .get();

    logger.info("Users found:", snap.size);

    // FIX 3: Fetch Remote Config ONCE before the loop
    const [body1, body2] = await Promise.all([
      getRemoteConfigValue("notif_no_sub_1h"),
      getRemoteConfigValue("notif_no_sub_day2"),
    ]);

    for (const doc of snap.docs) {
      const user = doc.data() as UserDoc;

      if (!user.fcm_token) continue;

      const sent = user.notifications_sent ?? {};
      const hours = hoursSince(user.onboarding_completed_at);
      const days = daysSince(user.onboarding_completed_at);

      try {
        if (hours >= 1 && !sent["no_sub_1h"]) {
          if (await sendToToken(user.fcm_token, body1, { type: "no_sub_1h" })) {
            await doc.ref.update({ "notifications_sent.no_sub_1h": true });
          }
        }

        if (days >= 2 && !sent["no_sub_day2"]) {
          if (await sendToToken(user.fcm_token, body2, { type: "no_sub_day2" })) {
            await doc.ref.update({ "notifications_sent.no_sub_day2": true });
          }
        }
      } catch (e) {
        logger.error("Error sending notification:", e);
      }
    }
  },
);

// ---------------------------------------------------------------------------
// Scheduled: Inactivity
// ---------------------------------------------------------------------------

export const scheduledInactivityNotifications = onSchedule(
  "every 6 hours",
  async () => {
    logger.info("Running Inactivity Notifications");

    const snap = await db.collection("users").get();
    logger.info("Users:", snap.size);

    // FIX 3: Fetch Remote Config ONCE before the loop
    const body = await getRemoteConfigValue("notif_inactive_day2");

    for (const doc of snap.docs) {
      const user = doc.data() as UserDoc;

      if (!user.fcm_token) continue;

      const days = daysSince(user.last_active_at);

      if (days >= 2 && !user.notifications_sent?.["inactive_day2"]) {
        if (await sendToToken(user.fcm_token, body, {
          type: "inactive_day2",
        })) {

        await doc.ref.update({
          "notifications_sent.inactive_day2": true,
        });
        }
      }
    }
  },
);

// ---------------------------------------------------------------------------
// Scheduled: Weekly Monday
// ---------------------------------------------------------------------------

export const scheduledWeeklyMonday = onSchedule("every 1 hours", async () => {
  logger.info("Running Weekly Monday");

  const now = new Date();
  const utcHour = now.getUTCHours();
  const utcDay = now.getUTCDay();

  // FIX 2: Use a date-based key so it resets every week
  const weekKey = `weekly_monday_${now.getUTCFullYear()}_w${getWeekNumber(now)}`;
  logger.info("Weekly key:", weekKey);

  // FIX 3: Fetch Remote Config ONCE before the loop
  const body = await getRemoteConfigValue("notif_weekly_monday");

  const snap = await db.collection("users").get();

  for (const doc of snap.docs) {
    const user = doc.data() as UserDoc;

    if (!user.fcm_token || !user.timezone) continue;

    const offset = parseInt(user.timezone);
    let localHour = utcHour + offset;
    let localDay = utcDay;

    if (localHour >= 24) {
      localHour -= 24;
      localDay = (localDay + 1) % 7;
    }
    if (localHour < 0) {
      localHour += 24;
      localDay = (localDay + 6) % 7;
    }

    if (localDay === 1 && localHour >= 10 && localHour < 11) {
      if (!user.notifications_sent?.[weekKey]) {
        if (await sendToToken(user.fcm_token, body, { type: "weekly_monday" })) {

        await doc.ref.update({
          [`notifications_sent.${weekKey}`]: true,
        });
        }
      }
    }
  }
});

// ---------------------------------------------------------------------------
// Test endpoint
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// TEMPORARY: Every 2 Minutes test
// ---------------------------------------------------------------------------

export const scheduledEveryTwoMinutes = onSchedule("every 2 minutes", async () => {
    if (process.env.FUNCTIONS_EMULATOR !== "true" ||
        process.env.ENABLE_TEST_NOTIFICATIONS !== "true") return;
    logger.info("Running 2-minute test notification check");
    const snap = await db.collection("users").get();
    
    for (const doc of snap.docs) {
      const user = doc.data() as UserDoc;
      if (user.fcm_token) {
        await sendToToken(user.fcm_token, "Test Push: System is working! 🚀", {
          type: "2min_test",
        });
      }
    }
  });

export const testSendNotification = onRequest(async (req, res) => {
  if (process.env.FUNCTIONS_EMULATOR !== "true" ||
      process.env.ENABLE_TEST_NOTIFICATIONS !== "true") {
    res.status(404).send("Not found");
    return;
  }
  if (req.method !== "POST") {
    res.status(405).send("Method not allowed");
    return;
  }
  const bearer = req.get("authorization");
  if (!bearer?.startsWith("Bearer ")) {
    res.status(401).send("Unauthorized");
    return;
  }
  try {
    const claims = await admin.auth().verifyIdToken(bearer.slice(7));
    if (claims.admin !== true) {
      res.status(403).send("Forbidden");
      return;
    }
  } catch (_) {
    res.status(401).send("Unauthorized");
    return;
  }
  const token = req.body?.token;

  if (typeof token !== "string" || token.length === 0) {
    res.status(400).send("No token");
    return;
  }

  try {
    const sent = await sendToToken(token, "Test notification 🚀", {
      type: "test",
    });

    if (!sent) {
      res.status(502).send("Notification delivery failed");
      return;
    }
    res.send("Sent");
  } catch (e: any) {
    res.status(500).send(e.message);
  }
});
