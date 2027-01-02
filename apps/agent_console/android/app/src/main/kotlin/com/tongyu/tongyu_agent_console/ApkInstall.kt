package com.tongyu.tongyu_agent_console

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

/**
 * 应用内更新：下完的安装包放在应用私有目录，取消安装后下次进入仍可直接安装。
 * 未下完的临时文件在缓存目录，不当作可安装的包。不能静默安装。
 */
object ApkInstall {
    private const val channelName = "tongyu/apk"
    private const val partName = "tongyu-update.apk.part"
    private const val apkName = "tongyu-update.apk"

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "canInstall" -> result.success(canInstall(activity))
                "prepare" -> result.success(prepare(activity))
                "commit" -> result.success(commit(activity))
                "install" -> result.success(install(activity))
                "cachedBytes" -> result.success(cachedBytes(activity))
                "discard" -> {
                    discard(activity)
                    result.success(null)
                }
                "openPermissionSettings" -> {
                    openPermissionSettings(activity)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun canInstall(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return activity.packageManager.canRequestPackageInstalls()
    }

    private fun partFile(activity: Activity) = File(activity.cacheDir, partName)

    private fun apkFile(activity: Activity) = File(activity.filesDir, apkName)

    private fun prepare(activity: Activity): String {
        val part = partFile(activity)
        part.delete()
        apkFile(activity).delete()
        return part.absolutePath
    }

    private fun commit(activity: Activity): String? {
        val part = partFile(activity)
        val dest = apkFile(activity)
        if (!part.isFile || part.length() <= 0L) return null
        if (dest.exists() && !dest.delete()) return null
        if (!part.renameTo(dest)) {
            return try {
                part.copyTo(dest, overwrite = true)
                if (!dest.isFile || dest.length() != part.length()) {
                    dest.delete()
                    null
                } else {
                    part.delete()
                    dest.absolutePath
                }
            } catch (_: IOException) {
                dest.delete()
                null
            }
        }
        return dest.absolutePath
    }

    private fun cachedBytes(activity: Activity): Long {
        val dest = apkFile(activity)
        return if (dest.isFile) dest.length() else 0L
    }

    private fun discard(activity: Activity) {
        partFile(activity).delete()
        apkFile(activity).delete()
    }

    private fun install(activity: Activity): String {
        if (!canInstall(activity)) return "permission"
        val dest = apkFile(activity)
        val target = try {
            dest.canonicalFile
        } catch (_: IOException) {
            return "invalid"
        }
        val files = try {
            activity.filesDir.canonicalFile
        } catch (_: IOException) {
            return "invalid"
        }
        if (target.parentFile?.path != files.path ||
            target.name != apkName ||
            !target.isFile
        ) {
            return "missing"
        }
        val uri = FileProvider.getUriForFile(
            activity,
            "${activity.packageName}.fileprovider",
            target,
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            clipData = ClipData.newRawUri("", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return try {
            activity.startActivity(intent)
            "ok"
        } catch (_: ActivityNotFoundException) {
            "failed"
        }
    }

    private fun openPermissionSettings(activity: Activity) {
        val intent = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:${activity.packageName}"),
        )
        activity.startActivity(intent)
    }
}
