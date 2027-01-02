package com.tongyu.tongyu_agent_console

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private var alertChannel:MethodChannel?=null
    private var pending: MethodChannel.Result? = null
    private var batteryAsked = false
    override fun onResume() {
        super.onResume()
        ReceptionService.resumed = true
    }
    override fun onPause() {
        ReceptionService.resumed = false
        super.onPause()
    }
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        ApkInstall.attach(this, engine.dartExecutor.binaryMessenger)
        val channel=MethodChannel(engine.dartExecutor.binaryMessenger,"tongyu/alerts")
        alertChannel=channel
        channel.setMethodCallHandler { call,result ->
            val prefs=getSharedPreferences("tongyu-alerts",MODE_PRIVATE)
            when(call.method) {
                "initialConversation" -> {val id=intent?.getStringExtra("conversationId");intent?.removeExtra("conversationId");result.success(id)}
                "quiet" -> {prefs.edit().putLong("quietUntil",call.argument<Number>("until")?.toLong()?:0L).apply();result.success(null)}
                "settings" -> result.success(mapOf("enabled" to prefs.getBoolean("enabled",true),"style" to prefs.getString("style","sender")))
                "saveSettings" -> {prefs.edit().putBoolean("enabled",call.argument<Boolean>("enabled")?:true).putString("style",call.argument<String>("style")?:"sender").apply();result.success(null)}
                "alert", "test" -> {
                    val test = call.method == "test"
                    // 后台由轮询服务统一提醒，WebSocket 不再播放第二次。
                    if (test || ReceptionService.inForeground(this)) {
                        AlertVoice.play(this, if (test) "张先生" else call.argument<String>("sender") ?: "客户", test, !test)
                    }
                    result.success(null)
                }
                "backgroundEnabled" -> result.success(
                    prefs.contains("token") && !prefs.getBoolean("backgroundOff",false) &&
                        ReceptionService.notificationsAllowed(this))
                "disableBackground" -> {
                    if (call.argument<Boolean>("userDisabled") == true) prefs.edit().putBoolean("backgroundOff", true).apply()
                    stopService(Intent(this, ReceptionService::class.java))
                    prefs.edit().remove("token").remove("server").remove(ReceptionService.SEEN_IDS).apply()
                    ReceptionService.applyUnreadBadge(this, 0)
                    result.success(null)
                }
                // 桌面未读角标：本机通知 setNumber，不做厂商云推送。
                "setBadge" -> {
                    val count = call.argument<Number>("count")?.toInt() ?: 0
                    ReceptionService.applyUnreadBadge(this, count)
                    result.success(null)
                }
                "enableBackground" -> {
                    if (call.argument<Boolean>("automatic") == true && prefs.getBoolean("backgroundOff", false)) {
                        result.success("后台接待提醒已关闭")
                        return@setMethodCallHandler
                    }
                    val server=call.argument<String>("server")?:""
                    val token=call.argument<String>("token")?:""
                    if(!server.startsWith("https://")||token.isBlank()){result.error("INVALID","请使用 HTTPS 客服服务并登录",null);return@setMethodCallHandler}
                    if(pending!=null){result.error("BUSY","请先完成权限授权",null);return@setMethodCallHandler}
                    val edit = prefs.edit()
                    if (server != prefs.getString("server", null) || token != prefs.getString("token", null)) {
                        edit.remove(ReceptionService.SEEN_IDS)
                    }
                    edit.putString("server",server).putString("token",token).apply()
                    if(Build.VERSION.SDK_INT>=33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED){pending=result;requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS),927)}
                    else {startReception();result.success("安卓本机消息提醒已开启（进程内轮询/角标，非云推送）")}
                }
                // 查询通语是否已被系统电池优化豁免（不受限制）。
                "openAppDetails" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(Uri.parse("package:$packageName")))
                        result.success(null)
                    } catch (_: ActivityNotFoundException) {
                        result.error("NO_ACTIVITY", "无法打开应用详情", null)
                    }
                }
                "batteryOptimizationState" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    val exempt = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M)
                        pm.isIgnoringBatteryOptimizations(packageName) else true
                    result.success(mapOf("exempt" to exempt))
                }
                // 引导用户把通语设为电池优化豁免。优先直接弹豁免确认框，
                // 不被支持时回退到电池优化总列表（用户需手动找到通语）。
                "openBatterySettings" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                                .setData(Uri.parse("package:$packageName"))
                            startActivity(intent)
                        } else {
                            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                        }
                        result.success(null)
                    } catch (e: ActivityNotFoundException) {
                        try {
                            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                            result.success(null)
                        } catch (_: ActivityNotFoundException) {
                            result.error("NO_ACTIVITY","无法打开系统电池优化设置",null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
    private fun startReception() {
        ReceptionService.ensureChannels(this)
        getSharedPreferences("tongyu-alerts", MODE_PRIVATE).edit().putBoolean("backgroundOff", false).apply()
        val intent = Intent(this, ReceptionService::class.java)
        if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)
        askBatteryExemption()
    }
    private fun askBatteryExemption() {
        if (batteryAsked || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        batteryAsked = true
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (pm.isIgnoringBatteryOptimizations(packageName)) return
        try {
            startActivity(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                    .setData(Uri.parse("package:$packageName"))
            )
        } catch (_: ActivityNotFoundException) {
        }
    }
    override fun onNewIntent(intent:Intent){super.onNewIntent(intent);setIntent(intent);intent.getStringExtra("conversationId")?.let{alertChannel?.invokeMethod("conversation",it)}}
    override fun onRequestPermissionsResult(code:Int,permissions:Array<out String>,grants:IntArray){
        super.onRequestPermissionsResult(code,permissions,grants)
        if(code==927){val result=pending;pending=null
            if (grants.isNotEmpty() && grants[0] == PackageManager.PERMISSION_GRANTED) {
                startReception()
                result?.success("安卓本机消息提醒已开启（进程内轮询/角标，非云推送）")
            } else {
                result?.success("通知权限未允许，请在系统设置中允许 KeenChat 通知后重试")
            }
        }
    }
}
