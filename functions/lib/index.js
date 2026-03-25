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
exports.testSendNotification = exports.scheduledEveryTwoMinutes = exports.scheduledWeeklyMonday = exports.scheduledInactivityNotifications = exports.scheduledNoSubNotifications = exports.onUserUpdated = exports.onUserCreated = void 0;
const admin = __importStar(require("firebase-admin"));
const https_1 = require("firebase-functions/v2/https");
const firestore_1 = require("firebase-functions/v2/firestore");
const scheduler_1 = require("firebase-functions/v2/scheduler");
const logger = __importStar(require("firebase-functions/logger"));
admin.initializeApp();
const db = admin.firestore();
const messaging = admin.messaging();
// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------
async function getRemoteConfigValue(key) {
    try {
        const rc = admin.remoteConfig();
        const template = await rc.getTemplate();
        const param = template.parameters[key];
        const value = param?.defaultValue && "value" in param.defaultValue
            ? param.defaultValue.value
            : "";
        logger.info(`RemoteConfig [${key}] =`, value);
        return value;
    }
    catch (e) {
        logger.error(`RemoteConfig error for key: ${key}`, e);
        return "";
    }
}
/**
 * FIX 1: Invalid tokens are now deleted from Firestore automatically.
 */
async function sendToToken(token, body, data) {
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
    }
    catch (e) {
        logger.error("FCM error:", e.message);
        if (e.code === "messaging/registration-token-not-registered" ||
            e.code === "messaging/invalid-registration-token") {
            logger.warn("Invalid token detected, removing from Firestore:", token);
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
            }
            catch (cleanupError) {
                logger.error("Failed to remove invalid token:", cleanupError);
            }
        }
    }
}
function daysSince(ts) {
    if (!ts)
        return -1;
    return Math.floor((Date.now() - ts.toMillis()) / 86400000);
}
function hoursSince(ts) {
    if (!ts)
        return -1;
    return Math.floor((Date.now() - ts.toMillis()) / 3600000);
}
/**
 * FIX 2: Week number helper so weekly_monday key resets every week.
 */
function getWeekNumber(date) {
    const d = new Date(date);
    d.setHours(0, 0, 0, 0);
    d.setDate(d.getDate() + 3 - ((d.getDay() + 6) % 7));
    const week1 = new Date(d.getFullYear(), 0, 4);
    return (1 +
        Math.round(((d.getTime() - week1.getTime()) / 86400000 -
            3 +
            ((week1.getDay() + 6) % 7)) /
            7));
}
// ---------------------------------------------------------------------------
// Firestore triggers
// ---------------------------------------------------------------------------
exports.onUserCreated = (0, firestore_1.onDocumentCreated)("users/{userId}", async (event) => {
    const user = event.data?.data();
    if (!user?.fcm_token)
        return;
    logger.info("New user created:", {
        fcm_token: user.fcm_token,
        last_active_at: user.last_active_at,
    });
    if (user.segment === "active_subscription") {
        const body = await getRemoteConfigValue("notif_purchase_success");
        await sendToToken(user.fcm_token, body, { type: "purchase_success" });
        await event.data?.ref.update({
            "notifications_sent.purchase_success": true,
        });
    }
});
exports.onUserUpdated = (0, firestore_1.onDocumentUpdated)("users/{userId}", async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!after?.fcm_token)
        return;
    if (before.segment !== "active_subscription" &&
        after.segment === "active_subscription" &&
        !after.notifications_sent?.["purchase_success"]) {
        const body = await getRemoteConfigValue("notif_purchase_success");
        await sendToToken(after.fcm_token, body, {
            type: "purchase_success",
        });
        await event.data?.after.ref.update({
            "notifications_sent.purchase_success": true,
        });
    }
});
// ---------------------------------------------------------------------------
// Scheduled: No Subscription
// ---------------------------------------------------------------------------
exports.scheduledNoSubNotifications = (0, scheduler_1.onSchedule)("every 1 hours", async () => {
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
        const user = doc.data();
        if (!user.fcm_token)
            continue;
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
        }
        catch (e) {
            logger.error("Error sending notification:", e);
        }
    }
});
// ---------------------------------------------------------------------------
// Scheduled: Inactivity
// ---------------------------------------------------------------------------
exports.scheduledInactivityNotifications = (0, scheduler_1.onSchedule)("every 6 hours", async () => {
    logger.info("Running Inactivity Notifications");
    const snap = await db.collection("users").get();
    logger.info("Users:", snap.size);
    // FIX 3: Fetch Remote Config ONCE before the loop
    const body = await getRemoteConfigValue("notif_inactive_day2");
    for (const doc of snap.docs) {
        const user = doc.data();
        if (!user.fcm_token)
            continue;
        const days = daysSince(user.last_active_at);
        if (days >= 2 && !user.notifications_sent?.["inactive_day2"]) {
            await sendToToken(user.fcm_token, body, {
                type: "inactive_day2",
            });
            await doc.ref.update({
                "notifications_sent.inactive_day2": true,
            });
        }
    }
});
// ---------------------------------------------------------------------------
// Scheduled: Weekly Monday
// ---------------------------------------------------------------------------
exports.scheduledWeeklyMonday = (0, scheduler_1.onSchedule)("every 1 hours", async () => {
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
        const user = doc.data();
        if (!user.fcm_token || !user.timezone)
            continue;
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
                await sendToToken(user.fcm_token, body, { type: "weekly_monday" });
                await doc.ref.update({
                    [`notifications_sent.${weekKey}`]: true,
                });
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
exports.scheduledEveryTwoMinutes = (0, scheduler_1.onSchedule)("every 2 minutes", async () => {
    logger.info("Running 2-minute test notification check");
    const snap = await db.collection("users").get();
    for (const doc of snap.docs) {
        const user = doc.data();
        if (user.fcm_token) {
            await sendToToken(user.fcm_token, "Test Push: System is working! 🚀", {
                type: "2min_test",
            });
        }
    }
});
exports.testSendNotification = (0, https_1.onRequest)(async (req, res) => {
    const token = req.query.token;
    if (!token) {
        res.status(400).send("No token");
        return;
    }
    try {
        await sendToToken(token, "Test notification 🚀", {
            type: "test",
        });
        res.send("Sent");
    }
    catch (e) {
        res.status(500).send(e.message);
    }
});
//# sourceMappingURL=index.js.map