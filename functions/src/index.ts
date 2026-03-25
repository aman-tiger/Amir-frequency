import * as admin from "firebase-admin";
import { onCall, HttpsError, onRequest } from "firebase-functions/v2/https";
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

async function sendToToken(
  token: string,
  body: string,
  data?: Record<string, string>,
) {
  if (!token || !body) {
    logger.warn("Skipping notification (missing token/body)");
    return;
  }

  try {
    await messaging.send({
      token,
      notification: { title: "Hertz Frequencies", body },
      data: data ?? {},
      android: { priority: "high" },
      apns: { payload: { aps: { sound: "default" } } },
    });

    logger.info("Notification sent to:", token);
  } catch (e: any) {
    logger.error("FCM error:", e.message);

    if (e.code === "messaging/registration-token-not-registered") {
      logger.warn("Invalid token detected:", token);
    }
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

// ---------------------------------------------------------------------------
// Firestore triggers
// ---------------------------------------------------------------------------

export const onUserCreated = onDocumentCreated(
  "users/{userId}",
  async (event) => {
    const user = event.data?.data() as UserDoc;

    if (!user?.fcm_token) return;

    logger.info("New user created:", user);

    if (user.segment === "active_subscription") {
      const body = await getRemoteConfigValue("notif_purchase_success");

      await sendToToken(user.fcm_token, body, { type: "purchase_success" });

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

      await sendToToken(after.fcm_token, body, {
        type: "purchase_success",
      });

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

    const body1 = await getRemoteConfigValue("notif_no_sub_1h");
    const body2 = await getRemoteConfigValue("notif_no_sub_day2");

    for (const doc of snap.docs) {
      const user = doc.data() as UserDoc;

      logger.info("User:", doc.id, user);

      if (!user.fcm_token) continue;

      const sent = user.notifications_sent ?? {};
      const hours = hoursSince(user.onboarding_completed_at);
      const days = daysSince(user.onboarding_completed_at);

      try {
        if (hours >= 1 && !sent["no_sub_1h"]) {
          await sendToToken(user.fcm_token, body1, { type: "no_sub_1h" });
          await doc.ref.update({ "notifications_sent.no_sub_1h": true });
        }

        if (days >= 2 && !sent["no_sub_day2"]) {
          await sendToToken(user.fcm_token, body2, { type: "no_sub_day2" });
          await doc.ref.update({ "notifications_sent.no_sub_day2": true });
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

    for (const doc of snap.docs) {
      const user = doc.data() as UserDoc;

      if (!user.fcm_token) continue;

      const days = daysSince(user.last_active_at);

      if (days >= 2 && !user.notifications_sent?.["inactive_day2"]) {
        const body = await getRemoteConfigValue("notif_inactive_day2");

        await sendToToken(user.fcm_token, body, {
          type: "inactive_day2",
        });

        await doc.ref.update({
          "notifications_sent.inactive_day2": true,
        });
      }
    }
  },
);

// ---------------------------------------------------------------------------
// Scheduled: Weekly Monday (FIXED)
// ---------------------------------------------------------------------------

export const scheduledWeeklyMonday = onSchedule("every 1 hours", async () => {
  logger.info("Running Weekly Monday");

  const now = new Date();
  const utcHour = now.getUTCHours();
  const utcDay = now.getUTCDay();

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
      const key = "weekly_monday";

      if (!user.notifications_sent?.[key]) {
        await sendToToken(user.fcm_token, body, { type: key });

        await doc.ref.update({
          [`notifications_sent.${key}`]: true,
        });
      }
    }
  }
});

// ---------------------------------------------------------------------------
// Test endpoint
// ---------------------------------------------------------------------------

export const testSendNotification = onRequest(async (req, res) => {
  const token = req.query.token as string;

  if (!token) {
    res.status(400).send("No token");
    return;
  }

  try {
    await sendToToken(token, "Test notification 🚀", {
      type: "test",
    });

    res.send("Sent");
  } catch (e: any) {
    res.status(500).send(e.message);
  }
});
