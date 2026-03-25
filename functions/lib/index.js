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
exports.testSendNotification = exports.pingActive = exports.updateUserProfile = exports.scheduledChurnedNotifications = exports.scheduledWeeklyMonday = exports.scheduledInactivityNotifications = exports.scheduledNoSubNotifications = exports.onUserUpdated = exports.onUserCreated = void 0;
const admin = __importStar(require("firebase-admin"));
const https_1 = require("firebase-functions/v2/https");
const firestore_1 = require("firebase-functions/v2/firestore");
const scheduler_1 = require("firebase-functions/v2/scheduler");
const logger = __importStar(require("firebase-functions/logger"));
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
        logger.warn(`Remote Config key "${key}" not found, using empty string`, e);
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
// Firestore triggers (v2)
// ---------------------------------------------------------------------------
/** Called when a new user document is created (after onboarding) */
exports.onUserCreated = (0, firestore_1.onDocumentCreated)("users/{userId}", async (event) => {
    const user = event.data?.data();
    if (!user || !user.fcm_token)
        return;
    if (user.segment === "active_subscription") {
        const body = await getRemoteConfigValue("notif_purchase_success");
        if (body) {
            await sendToToken(user.fcm_token, body, { type: "purchase_success" });
            await event.data?.ref.update({ "notifications_sent.purchase_success": true });
        }
    }
});
/** Called when a user document is updated */
exports.onUserUpdated = (0, firestore_1.onDocumentUpdated)("users/{userId}", async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!after || !after.fcm_token)
        return;
    // New purchase → send immediately
    if (before.segment !== "active_subscription" &&
        after.segment === "active_subscription" &&
        !after.notifications_sent?.["purchase_success"]) {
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
exports.scheduledNoSubNotifications = (0, scheduler_1.onSchedule)("every 1 hours", async () => {
    const usersSnap = await db.collection("users")
        .where("segment", "==", "no_subscription")
        .get();
    for (const doc of usersSnap.docs) {
        const user = doc.data();
        if (!user.fcm_token)
            continue;
        const sent = user.notifications_sent ?? {};
        const hours = hoursSince(user.onboarding_completed_at);
        const days = daysSince(user.onboarding_completed_at);
        if (hours >= 1 && !sent["no_sub_1h"]) {
            const body = await getRemoteConfigValue("notif_no_sub_1h");
            await sendToToken(user.fcm_token, body, { type: "no_sub_1h" })
                .then(() => doc.ref.update({ "notifications_sent.no_sub_1h": true }))
                .catch((e) => logger.error(e.message));
        }
        if (days >= 2 && !sent["no_sub_day2"]) {
            const body = await getRemoteConfigValue("notif_no_sub_day2");
            await sendToToken(user.fcm_token, body, { type: "no_sub_day2" })
                .then(() => doc.ref.update({ "notifications_sent.no_sub_day2": true }))
                .catch((e) => logger.error(e.message));
        }
        if (days >= 5 && !sent["no_sub_day5"]) {
            const body = await getRemoteConfigValue("notif_no_sub_day5");
            await sendToToken(user.fcm_token, body, { type: "no_sub_day5" })
                .then(() => doc.ref.update({ "notifications_sent.no_sub_day5": true }))
                .catch((e) => logger.error(e.message));
        }
        if (days >= 7 && !sent["no_sub_day7"]) {
            const body = await getRemoteConfigValue("notif_no_sub_day7");
            await sendToToken(user.fcm_token, body, { type: "no_sub_day7" })
                .then(() => doc.ref.update({ "notifications_sent.no_sub_day7": true }))
                .catch((e) => logger.error(e.message));
        }
    }
});
/** Scheduled: inactivity triggers for ALL users (runs every 6 hours) */
exports.scheduledInactivityNotifications = (0, scheduler_1.onSchedule)("every 6 hours", async () => {
    const INACTIVITY_DAYS = [2, 4, 7, 10, 15, 20, 30];
    const usersSnap = await db.collection("users").get();
    for (const doc of usersSnap.docs) {
        const user = doc.data();
        if (!user.fcm_token)
            continue;
        const sent = user.notifications_sent ?? {};
        const inactiveDays = daysSince(user.last_active_at);
        for (const day of INACTIVITY_DAYS) {
            const key = `inactive_day${day}`;
            if (inactiveDays >= day && !sent[key]) {
                const body = await getRemoteConfigValue(`notif_${key}`);
                await sendToToken(user.fcm_token, body, { type: key })
                    .then(() => doc.ref.update({ [`notifications_sent.${key}`]: true }))
                    .catch((e) => logger.error(e.message));
                break;
            }
        }
    }
});
/** Scheduled: Monday at 10:00 local time */
exports.scheduledWeeklyMonday = (0, scheduler_1.onSchedule)("every 1 hours", async () => {
    const now = new Date();
    const utcHour = now.getUTCHours();
    const utcDay = now.getUTCDay();
    const usersSnap = await db.collection("users").get();
    const body = await getRemoteConfigValue("notif_weekly_monday");
    if (!body)
        return;
    for (const doc of usersSnap.docs) {
        const user = doc.data();
        if (!user.fcm_token || !user.timezone)
            continue;
        const offset = parseInt(user.timezone, 10);
        if (isNaN(offset))
            continue;
        let localHour = Math.floor(utcHour + offset);
        let localDay = utcDay;
        if (localHour >= 24) {
            localHour -= 24;
            localDay = (localDay + 1) % 7;
        }
        else if (localHour < 0) {
            localHour += 24;
            localDay = (localDay - 1 + 7) % 7;
        }
        if (localDay === 1 && localHour === 10) {
            const weekNum = Math.floor(now.getTime() / (7 * 86400000));
            const notifKey = `weekly_monday_${weekNum}`;
            if (!user.notifications_sent?.[notifKey]) {
                await sendToToken(user.fcm_token, body, { type: "weekly_monday" })
                    .then(() => doc.ref.update({ [`notifications_sent.${notifKey}`]: true }))
                    .catch((e) => logger.error(e.message));
            }
        }
    }
});
/** Scheduled: churned users Day 1 */
exports.scheduledChurnedNotifications = (0, scheduler_1.onSchedule)("every 6 hours", async () => {
    const usersSnap = await db.collection("users")
        .where("segment", "==", "churned")
        .get();
    for (const doc of usersSnap.docs) {
        const user = doc.data();
        if (!user.fcm_token)
            continue;
        const sent = user.notifications_sent ?? {};
        const days = daysSince(user.churned_at);
        if (days >= 1 && !sent["churned_day1"]) {
            const body = await getRemoteConfigValue("notif_churned_day1");
            await sendToToken(user.fcm_token, body, { type: "churned_day1" })
                .then(() => doc.ref.update({ "notifications_sent.churned_day1": true }))
                .catch((e) => logger.error(e.message));
        }
    }
});
// ---------------------------------------------------------------------------
// HTTP Callables (v2)
// ---------------------------------------------------------------------------
exports.updateUserProfile = (0, https_1.onCall)(async (request) => {
    const data = request.data;
    if (!data.fcmToken)
        throw new https_1.HttpsError("invalid-argument", "No token provided");
    const docId = data.fcmToken.slice(-28);
    const ref = db.collection("users").doc(docId);
    const update = {
        fcm_token: data.fcmToken,
        last_active_at: admin.firestore.FieldValue.serverTimestamp(),
    };
    if (data.segment)
        update.segment = data.segment;
    if (data.timezone)
        update.timezone = data.timezone;
    if (data.event === "onboarding_complete") {
        update.onboarding_completed_at = admin.firestore.FieldValue.serverTimestamp();
    }
    if (data.segment === "active_subscription") {
        update.subscribed_at = admin.firestore.FieldValue.serverTimestamp();
    }
    if (data.segment === "churned") {
        update.churned_at = admin.firestore.FieldValue.serverTimestamp();
    }
    await ref.set(update, { merge: true });
    return { success: true };
});
exports.pingActive = (0, https_1.onCall)(async (request) => {
    const data = request.data;
    if (!data.fcmToken)
        return { success: false };
    const docId = data.fcmToken.slice(-28);
    await db.collection("users").doc(docId).set({
        last_active_at: admin.firestore.FieldValue.serverTimestamp(),
        fcm_token: data.fcmToken,
    }, { merge: true });
    return { success: true };
});
exports.testSendNotification = (0, https_1.onRequest)(async (req, res) => {
    const token = req.query.token;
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
    }
    catch (e) {
        res.status(500).send(`Error: ${e.message}`);
    }
});
//# sourceMappingURL=index.js.map