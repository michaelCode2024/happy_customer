package com.tongyu.tongyu_agent_console

import android.app.*
import android.content.Context
import android.content.Intent
import android.annotation.SuppressLint
import android.os.*
import android.media.AudioAttributes
import android.media.RingtoneManager
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * 安卓原生本机提醒（非云推送 / 非 FCM）：进程在就轮询通知接口、刷角标。
 * 由系统决定是否重启值班服务。强行停止或禁止自启动时无法接收消息。
 */
class ReceptionService : Service() {
    private val worker = Executors.newSingleThreadScheduledExecutor()
    // 仅保存最近处理过的通知 ID。系统重建服务时，未读列表不能再播一遍。
    private var seenToken: String? = null
    private var seenServer: String? = null
    private val seen = LinkedHashSet<String>()
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?) = null

    override fun onCreate() {
        super.onCreate()
        ensureChannels(this)
        AlertVoice.warmUp(this)
        startForeground(DUTY_ID, dutyNotification(this, lastUnread).build())
        active = true
        acquireWakeLock()
        worker.scheduleWithFixedDelay({ checkMessages() }, 0, 3, TimeUnit.SECONDS)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // 被杀后由系统用空 intent 重启，提醒可恢复；仍无法对抗 Doze 与厂商清理。
        return START_STICKY
    }

    override fun onDestroy() {
        active = false
        worker.shutdownNow()
        releaseWakeLock()
        super.onDestroy()
    }

    @SuppressLint("WakelockTimeout")
    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val pm = getSystemService(POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "tongyu:reception").apply {
            setReferenceCounted(false)
            acquire()
        }
    }

    private fun releaseWakeLock() {
        val lock = wakeLock ?: return
        if (lock.isHeld) lock.release()
        wakeLock = null
    }

    private fun checkMessages() {
        val prefs = getSharedPreferences("tongyu-alerts", MODE_PRIVATE)
        val server = prefs.getString("server", null) ?: return
        val token = prefs.getString("token", null) ?: return
        fun current() = !worker.isShutdown && prefs.getString("token", null) == token &&
            prefs.getString("server", null) == server
        var connection: HttpURLConnection? = null
        try {
            connection =
                (URL("$server/api/v1/console/notifications").openConnection() as HttpURLConnection)
            connection.connectTimeout = 8000
            connection.readTimeout = 8000
            connection.instanceFollowRedirects = false
            connection.setRequestProperty("Authorization", "Bearer $token")
            when (connection.responseCode) {
                401, 403 -> {
                    if (!current()) return
                    prefs.edit().remove("token").remove(SEEN_IDS).apply()
                    stopSelf()
                    return
                }
                200 -> Unit
                else -> return
            }
            val response =
                JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
            if (!current()) return
            if (seenToken != token || seenServer != server) {
                seen.clear()
                val saved = runCatching { JSONArray(prefs.getString(SEEN_IDS, "[]") ?: "[]") }
                    .getOrDefault(JSONArray())
                for (i in 0 until saved.length()) seen.add(saved.getString(i))
                seenToken = token
                seenServer = server
            }
            val unread = response.optInt("unread", 0).coerceAtLeast(0)
            lastUnread = unread
            // 值班条带未读数，供桌面角标使用（厂商支持 setNumber 时显示数字）。
            getSystemService(NotificationManager::class.java)
                .notify(DUTY_ID, dutyNotification(this, unread).build())

            val quietUntilMs = parseQuietUntil(response.optString("quietUntil", ""))
            val quiet = maxOf(quietUntilMs, prefs.getLong("quietUntil", 0)) > System.currentTimeMillis()

            val items = response.getJSONArray("items")
            // 免打扰期间也消费消息 ID，避免结束后把旧消息再响一遍。
            val background = !inForeground(this) && !quiet && notificationsAllowed(this)
            val sound = prefs.getBoolean("enabled", true)
            // 部分系统会把无声频道降级。无法安全播报时交给原有系统频道提示。
            val tone = sound && (prefs.getString("style", "sender") == "tone" || !voiceAllowed(this))
            var latest: String? = null
            for (i in items.length() - 1 downTo 0) {
                val n = items.getJSONObject(i)
                val id = n.getString("id")
                if (!n.isNull("readAt") || !seen.add(id)) continue
                val notificationId = id.hashCode()
                val rawTitle = n.optString("title").trim()
                val ticketId = if (n.isNull("ticketId")) "" else n.optString("ticketId").trim()
                val convTarget = if (ticketId.isNotEmpty() && ticketId != "null") {
                    "ticket:$ticketId"
                } else {
                    n.optString("conversationId").trim()
                }
                if (!current()) return
                if (background) {
                    getSystemService(NotificationManager::class.java).notify(
                        notificationId,
                        messageNotification(
                            this,
                            notificationId,
                            convTarget,
                            rawTitle,
                            tone,
                        ).build(),
                    )
                }
                latest = rawTitle.removeSuffix(" 发来了新消息")
            }
            if (seen.size > 500) {
                val iterator = seen.iterator()
                repeat(200) {
                    if (iterator.hasNext()) {
                        iterator.next()
                        iterator.remove()
                    }
                }
            }
            if (latest == null || !current()) return
            // 在工作线程写入，包含免打扰和前台已消费的通知。空轮询不写磁盘。
            prefs.edit().putString(SEEN_IDS, JSONArray(seen).toString()).commit()
            if (background && sound && !tone) {
                val sender = latest
                Handler(Looper.getMainLooper()).post {
                    if (active && current()) AlertVoice.play(this, sender)
                }
            }
        } catch (_: Exception) {
            // 临时断网继续下一次轮询。
        } finally {
            connection?.disconnect()
        }
    }

    companion object {
        const val SEEN_IDS = "receptionSeenIds"
        const val DUTY_ID = 910
        @Volatile var active = false
            private set
        @Volatile var resumed = false
        // 语音和静音模式不再叠加系统铃声。保留已有频道和用户设定。
        private const val VOICE_CHANNEL = "tongyu-messages-speech"

        fun inForeground(context: Context) = resumed &&
            context.getSystemService(PowerManager::class.java).isInteractive &&
            !context.getSystemService(KeyguardManager::class.java).isKeyguardLocked

        fun notificationsAllowed(context: Context): Boolean {
            val manager = context.getSystemService(NotificationManager::class.java)
            if (!manager.areNotificationsEnabled()) return false
            return Build.VERSION.SDK_INT < 26 ||
                manager.getNotificationChannel("tongyu-messages")?.importance != NotificationManager.IMPORTANCE_NONE
        }

        private fun voiceAllowed(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < 26) return true
            val manager = context.getSystemService(NotificationManager::class.java)
            val original = manager.getNotificationChannel("tongyu-messages") ?: return false
            val voice = manager.getNotificationChannel(VOICE_CHANNEL) ?: return false
            return original.sound != null && original.importance >= NotificationManager.IMPORTANCE_DEFAULT &&
                voice.sound == null && voice.importance >= NotificationManager.IMPORTANCE_DEFAULT
        }
        @Volatile
        private var lastUnread = 0

        fun ensureChannels(context: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            val manager = context.getSystemService(NotificationManager::class.java)
            val duty = NotificationChannel(
                "tongyu-duty",
                "后台接待服务",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                setShowBadge(true)
                setSound(null, null)
            }
            val messages = NotificationChannel(
                "tongyu-messages",
                "客户新消息",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                setShowBadge(true)
                val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                setSound(soundUri, attrs)
                enableLights(true)
                enableVibration(true)
            }
            manager.createNotificationChannel(duty)
            manager.createNotificationChannel(messages)
            val original = manager.getNotificationChannel("tongyu-messages")
            manager.createNotificationChannel(NotificationChannel(
                VOICE_CHANNEL, "客户消息（语音或静音）",
                minOf(original.importance, NotificationManager.IMPORTANCE_HIGH)
                    .coerceAtLeast(NotificationManager.IMPORTANCE_LOW),
            ).apply {
                setShowBadge(original.canShowBadge())
                setSound(null, null)
                if (original.shouldVibrate()) {
                    vibrationPattern = longArrayOf(0, 160, 90, 160)
                    enableVibration(true)
                }
            })
        }

        /** Flutter 列表刷新时同步角标；值班服务未开时也落一条静默通知撑角标。 */
        fun applyUnreadBadge(context: Context, count: Int) {
            lastUnread = count.coerceAtLeast(0)
            ensureChannels(context)
            val manager = context.getSystemService(NotificationManager::class.java)
            if (lastUnread <= 0) {
                // 清掉仅用于角标的静默条；值班条若在跑则改回 0。
                manager.cancel(BADGE_ID)
                if (isDutyRunning(context)) {
                    manager.notify(DUTY_ID, dutyNotification(context, 0).build())
                }
                return
            }
            if (isDutyRunning(context)) {
                manager.notify(DUTY_ID, dutyNotification(context, lastUnread).build())
            } else {
                manager.notify(BADGE_ID, badgeOnlyNotification(context, lastUnread).build())
            }
        }

        private const val BADGE_ID = 911

        private fun isDutyRunning(context: Context): Boolean {
            val am = context.getSystemService(ActivityManager::class.java) ?: return false
            @Suppress("DEPRECATION")
            for (s in am.getRunningServices(Int.MAX_VALUE)) {
                if (s.service.className == ReceptionService::class.java.name) return true
            }
            return false
        }

        fun dutyNotification(context: Context, unread: Int): Notification.Builder {
            val open = PendingIntent.getActivity(
                context,
                DUTY_ID,
                Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val body = if (unread > 0) {
                "本机轮询提醒中 · 未读 $unread"
            } else {
                "本机轮询提醒中，退出账号后停止"
            }
            val builder =
                if (Build.VERSION.SDK_INT >= 26) {
                    Notification.Builder(context, "tongyu-duty")
                } else {
                    @Suppress("DEPRECATION")
                    Notification.Builder(context)
                }
            return builder
                .setSmallIcon(android.R.drawable.ic_dialog_email)
                .setContentTitle("KeenChat 正在值班接待")
                .setContentText(body)
                .setContentIntent(open)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setNumber(unread.coerceAtLeast(0))
        }

        private fun badgeOnlyNotification(context: Context, unread: Int): Notification.Builder {
            val open = PendingIntent.getActivity(
                context,
                BADGE_ID,
                Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val builder =
                if (Build.VERSION.SDK_INT >= 26) {
                    Notification.Builder(context, "tongyu-duty")
                } else {
                    @Suppress("DEPRECATION")
                    Notification.Builder(context)
                }
            // 角标与值班通知共用 tongyu-duty：频道已是低重要性且无提示音。
            // 当前编译 SDK 的 Notification.Builder 没有 setSilent，不能在这里调用。
            return builder
                .setSmallIcon(android.R.drawable.ic_dialog_email)
                .setContentTitle("KeenChat 客服")
                .setContentText("未读 $unread 条")
                .setContentIntent(open)
                .setOnlyAlertOnce(true)
                .setNumber(unread)
        }

        private fun messageNotification(
            context: Context,
            id: Int,
            conversation: String?,
            summaryText: String,
            tone: Boolean,
        ): Notification.Builder {
            val intent = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if (!conversation.isNullOrBlank() && conversation != "null") {
                intent.putExtra("conversationId", conversation)
            }
            val pending = PendingIntent.getActivity(
                context,
                id,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val builder =
                if (Build.VERSION.SDK_INT >= 26) {
                    Notification.Builder(context, if (tone) "tongyu-messages" else VOICE_CHANNEL)
                } else {
                    @Suppress("DEPRECATION")
                    Notification.Builder(context).apply {
                        setDefaults(Notification.DEFAULT_VIBRATE or (if (tone) Notification.DEFAULT_SOUND else 0))
                    }
                }
            val bodyText = summaryText.ifBlank { "有客户消息或工单待处理，请打开工作台查看。" }
            return builder
                .setSmallIcon(android.R.drawable.ic_dialog_email)
                .setContentTitle("KeenChat · 新提醒")
                .setContentText(bodyText)
                .setContentIntent(pending)
                .setAutoCancel(true)
        }

        private fun parseQuietUntil(raw: String): Long {
            if (raw.isBlank() || raw == "null") return 0L
            return try {
                val format =
                    java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", java.util.Locale.US)
                format.timeZone = java.util.TimeZone.getTimeZone("UTC")
                format.parse(raw.take(19))?.time ?: 0L
            } catch (_: Exception) {
                0L
            }
        }
    }
}
