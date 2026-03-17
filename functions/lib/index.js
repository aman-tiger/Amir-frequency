"use strict";
var __createBinding = (this && this.__createBinding) || (Object.create ? (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    var desc = Object.getOwnPropertyDescriptor(m, k);
    if (!desc || ("get" in desc ? !m.__esModule : desc.writable || desc.configurable)) {
      desc = { enumerable: true, get: function() { return m[k]; } };
    }
    Object.defineProperty(o, k2, desc);
}) : (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    o[k2] = m[k];
}));
var __setModuleDefault = (this && this.__setModuleDefault) || (Object.create ? (function(o, v) {
    Object.defineProperty(o, "default", { enumerable: true, value: v });
}) : function(o, v) {
    o["default"] = v;
});
var __importStar = (this && this.__importStar) || (function () {
    var ownKeys = function(o) {
        ownKeys = Object.getOwnPropertyNames || function (o) {
            var ar = [];
            for (var k in o) if (Object.prototype.hasOwnProperty.call(o, k)) ar[ar.length] = k;
            return ar;
        };
        return ownKeys(o);
    };
    return function (mod) {
        if (mod && mod.__esModule) return mod;
        var result = {};
        if (mod != null) for (var k = ownKeys(mod), i = 0; i < k.length; i++) if (k[i] !== "default") __createBinding(result, mod, k[i]);
        __setModuleDefault(result, mod);
        return result;
    };
})();
Object.defineProperty(exports, "__esModule", { value: true });
exports.pingActive = exports.updateUserProfile = exports.scheduledChurnedNotifications = exports.scheduledWeeklyMondayLocal = exports.scheduledInactivityNotifications = exports.scheduledNoSubNotifications = exports.onUserUpdated = exports.onUserCreated = void 0;
const admin = __importStar(require("firebase-admin"));
const functions = __importStar(require("firebase-functions"));
// ---------------------------------------------------------------------------
// Initialization
// ---------------------------------------------------------------------------
admin.initializeApp();
const db = admin.firestore();
const messaging = admin.messaging();
// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------
/** Fetch a string value from Remote Config */
async function getRemoteConfigValue(key) {
    try {
        const rc = admin.remoteConfig();
        const template = await rc.getTemplate();
        const param = template.parameters[key];
        if (param?.defaultValue && "value" in param.defaultValue) {
            return param.defaultValue.value;
        }
    }
    catch (e) {
        functions.logger.warn(`Remote Config key "${key}" not found, using empty string`, e);
    }
    return "";
}
/** Send FCM notification to a single token */
async function sendToToken(token, body, data) {
    if (!body)
        return;
    await messaging.send({
        token,
        notification: { title: "Hertz Frequencies", body },
        data: data ?? {},
        android: { priority: "high" },
        apns: { payload: { aps: { sound: "default" } } },
    });
}
/** Send to every user in a given segment, with a per-user dedup key */
async function sendToSegment(segment, notifKey, rcKey, data) {
    const body = await getRemoteConfigValue(rcKey);
    if (!body) {
        functions.logger.warn(`Empty Remote Config value for "${rcKey}", skipping.`);
        return;
    }
    let query;
    if (segment === "all") {
        query = db.collection("users");
    }
    else {
        query = db.collection("users").where("segment", "==", segment);
    }
    const snap = await query.get();
    const batch = [];
    for (const doc of snap.docs) {
        const user = doc.data();
        if (!user.fcmToken)
            continue;
        // Deduplicate: don't send same notif to same user twice
        if (user.notificationsSent?.[notifKey])
            continue;
        batch.push(sendToToken(user.fcmToken, body, data)
            .then(() => doc.ref.update({
            [`notificationsSent.${notifKey}`]: true,
        }))
            .catch((err) => functions.logger.error(`Failed to send to ${doc.id}:`, err.message)));
    }
    await Promise.allSettled(batch);
    functions.logger.info(`Sent "${notifKey}" to ${batch.length} users in segment "${segment}"`);
}
/** Days since a Firestore Timestamp */
function daysSince(ts) {
    if (!ts)
        return -1;
    return Math.floor((Date.now() - ts.toMillis()) / 86400000);
}
/** Hours since a Firestore Timestamp */
function hoursSince(ts) {
    if (!ts)
        return -1;
    return Math.floor((Date.now() - ts.toMillis()) / 3600000);
}
// ---------------------------------------------------------------------------
// Firestore triggers — called from the Flutter app via token writes
// ---------------------------------------------------------------------------
/**
 * Called when a new user document is created (after onboarding).
 * Sends the purchase-success notification immediately for active subscribers.
 */
exports.onUserCreated = functions.firestore
    .document("users/{userId}")
    .onCreate(async (snap) => {
    const user = snap.data();
    if (user.segment === "active_subscription" && user.fcmToken) {
        const body = await getRemoteConfigValue("notif_purchase_success");
        if (body) {
            await sendToToken(user.fcmToken, body, { type: "purchase_success" });
            await snap.ref.update({ "notificationsSent.purchase_success": true });
        }
    }
});
/**
 * Called when a user document is updated (e.g. segment change).
 * - active_subscription: send welcome notification immediately
 * - churned: record churn time for Day-1 scheduled check
 */
exports.onUserUpdated = functions.firestore
    .document("users/{userId}")
    .onUpdate(async (change) => {
    const before = change.before.data();
    const after = change.after.data();
    // New purchase → send immediately
    if (before.segment !== "active_subscription" &&
        after.segment === "active_subscription" &&
        after.fcmToken &&
        !after.notificationsSent?.["purchase_success"]) {
        const body = await getRemoteConfigValue("notif_purchase_success");
        if (body) {
            await sendToToken(after.fcmToken, body, { type: "purchase_success" });
            await change.after.ref.update({
                "notificationsSent.purchase_success": true,
            });
        }
    }
});
// ---------------------------------------------------------------------------
// Scheduled: no_subscription funnel (runs every hour)
// ---------------------------------------------------------------------------
exports.scheduledNoSubNotifications = functions.pubsub
    .schedule("every 1 hours")
    .onRun(async () => {
    const usersSnap = await db.collection("users")
        .where("segment", "==", "no_subscription")
        .get();
    for (const doc of usersSnap.docs) {
        const user = doc.data();
        if (!user.fcmToken)
            continue;
        const sent = user.notificationsSent ?? {};
        const hours = hoursSince(user.onboardingCompletedAt);
        const days = daysSince(user.onboardingCompletedAt);
        // 1 hour after onboarding
        if (hours >= 1 && !sent["no_sub_1h"]) {
            const body = await getRemoteConfigValue("notif_no_sub_1h");
            await sendToToken(user.fcmToken, body, { type: "no_sub_1h" })
                .then(() => doc.ref.update({ "notificationsSent.no_sub_1h": true }))
                .catch((e) => functions.logger.error(e.message));
        }
        // Day 2
        if (days >= 2 && !sent["no_sub_day2"]) {
            const body = await getRemoteConfigValue("notif_no_sub_day2");
            await sendToToken(user.fcmToken, body, { type: "no_sub_day2" })
                .then(() => doc.ref.update({ "notificationsSent.no_sub_day2": true }))
                .catch((e) => functions.logger.error(e.message));
        }
        // Day 5
        if (days >= 5 && !sent["no_sub_day5"]) {
            const body = await getRemoteConfigValue("notif_no_sub_day5");
            await sendToToken(user.fcmToken, body, { type: "no_sub_day5" })
                .then(() => doc.ref.update({ "notificationsSent.no_sub_day5": true }))
                .catch((e) => functions.logger.error(e.message));
        }
        // Day 7
        if (days >= 7 && !sent["no_sub_day7"]) {
            const body = await getRemoteConfigValue("notif_no_sub_day7");
            await sendToToken(user.fcmToken, body, { type: "no_sub_day7" })
                .then(() => doc.ref.update({ "notificationsSent.no_sub_day7": true }))
                .catch((e) => functions.logger.error(e.message));
        }
    }
});
// ---------------------------------------------------------------------------
// Scheduled: inactivity triggers for ALL users (runs every 6 hours)
// ---------------------------------------------------------------------------
const INACTIVITY_DAYS = [2, 4, 7, 10, 15, 20, 30];
exports.scheduledInactivityNotifications = functions.pubsub
    .schedule("every 6 hours")
    .onRun(async () => {
    const usersSnap = await db.collection("users").get();
    for (const doc of usersSnap.docs) {
        const user = doc.data();
        if (!user.fcmToken)
            continue;
        const sent = user.notificationsSent ?? {};
        const inactiveDays = daysSince(user.lastActiveAt);
        for (const day of INACTIVITY_DAYS) {
            const key = `inactive_day${day}`;
            if (inactiveDays >= day && !sent[key]) {
                const body = await getRemoteConfigValue(`notif_${key}`);
                await sendToToken(user.fcmToken, body, { type: key })
                    .then(() => doc.ref.update({ [`notificationsSent.${key}`]: true }))
                    .catch((e) => functions.logger.error(e.message));
                break; // Only send one inactivity notif per run per user
            }
        }
    }
});
// ---------------------------------------------------------------------------
// Scheduled: Monday at 10:00 local time (runs every hour to check timezones)
// ---------------------------------------------------------------------------
exports.scheduledWeeklyMondayLocal = functions.pubsub
    .schedule("every 1 hours")
    .onRun(async () => {
    const now = new Date();
    const utcHour = now.getUTCHours();
    const utcDay = now.getUTCDay(); // 0 is Sunday, 1 is Monday
    const usersSnap = await db.collection("users").get();
    const body = await getRemoteConfigValue("notif_weekly_monday");
    if (!body)
        return;
    for (const doc of usersSnap.docs) {
        const user = doc.data();
        if (!user.fcmToken || !user.timezone)
            continue;
        const offset = parseInt(user.timezone, 10);
        if (isNaN(offset))
            continue;
        let localHour = utcHour + offset;
        let localDay = utcDay;
        if (localHour >= 24) {
            localHour -= 24;
            localDay = (localDay + 1) % 7;
        }
        else if (localHour < 0) {
            localHour += 24;
            localDay = (localDay - 1 + 7) % 7;
        }
        // If it's Monday (1) and 10 AM (10)
        if (localDay === 1 && localHour === 10) {
            // Use a week-specific key to avoid re-sending within the same hour
            // but allowing it next Monday.
            const weekNum = Math.floor(now.getTime() / (7 * 86400000));
            const notifKey = `weekly_monday_${weekNum}`;
            if (!user.notificationsSent?.[notifKey]) {
                await sendToToken(user.fcmToken, body, { type: "weekly_monday" })
                    .then(() => doc.ref.update({ [`notificationsSent.${notifKey}`]: true }))
                    .catch((e) => functions.logger.error(e.message));
            }
        }
    }
});
// ---------------------------------------------------------------------------
// Scheduled: churned users Day 1 (runs every 6 hours)
// ---------------------------------------------------------------------------
exports.scheduledChurnedNotifications = functions.pubsub
    .schedule("every 6 hours")
    .onRun(async () => {
    const usersSnap = await db.collection("users")
        .where("segment", "==", "churned")
        .get();
    for (const doc of usersSnap.docs) {
        const user = doc.data();
        if (!user.fcmToken)
            continue;
        const sent = user.notificationsSent ?? {};
        const days = daysSince(user.churnedAt);
        if (days >= 1 && !sent["churned_day1"]) {
            const body = await getRemoteConfigValue("notif_churned_day1");
            await sendToToken(user.fcmToken, body, { type: "churned_day1" })
                .then(() => doc.ref.update({ "notificationsSent.churned_day1": true }))
                .catch((e) => functions.logger.error(e.message));
        }
    }
});
// ---------------------------------------------------------------------------
// HTTP callable: update user token & segment from Flutter app
// ---------------------------------------------------------------------------
exports.updateUserProfile = functions.https.onCall(async (data) => {
    if (!data.fcmToken)
        return { success: false, error: "No token" };
    const docId = data.fcmToken.slice(-28); // Use last 28 chars as stable doc ID
    const ref = db
        .collection("users")
        .doc(docId);
    const update = {
        fcmToken: data.fcmToken,
        lastActiveAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    if (data.segment)
        update.segment = data.segment;
    if (data.timezone)
        update.timezone = data.timezone;
    if (data.event === "onboarding_complete") {
        update.onboardingCompletedAt =
            admin.firestore.FieldValue.serverTimestamp();
    }
    if (data.segment === "active_subscription") {
        update.subscribedAt =
            admin.firestore.FieldValue.serverTimestamp();
    }
    if (data.segment === "churned") {
        update.churnedAt =
            admin.firestore.FieldValue.serverTimestamp();
    }
    await ref.set(update, { merge: true });
    return { success: true };
});
// ---------------------------------------------------------------------------
// HTTP callable: update lastActiveAt (call on every app open from Flutter)
// ---------------------------------------------------------------------------
exports.pingActive = functions.https.onCall(async (data) => {
    if (!data.fcmToken)
        return { success: false };
    const docId = data.fcmToken.slice(-28);
    await db.collection("users").doc(docId).set({
        lastActiveAt: admin.firestore.FieldValue.serverTimestamp(),
        fcmToken: data.fcmToken,
    }, { merge: true });
    return { success: true };
});
//# sourceMappingURL=index.js.map