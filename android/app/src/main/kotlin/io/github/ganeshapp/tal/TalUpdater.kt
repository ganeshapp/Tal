package io.github.ganeshapp.tal

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executor

class UpdateProvider : FileProvider()

/** Android owns both the per-source grant and the installation confirmation. */
class TalUpdater(private val activity: Activity, private val worker: Executor) {
    private var pending: MethodChannel.Result? = null

    // Android terminates the previous process on a successful install,
    // before its Dart finally block can remove the downloaded APK.
    @Suppress("DEPRECATION")
    fun removeInstalledApk() {
        worker.execute {
            val root = File(activity.cacheDir, "tal-updates")
            val jobs = root.listFiles() ?: return@execute
            val installed = activity.packageManager.getPackageInfo(activity.packageName, 0).versionName
            for (job in jobs) {
                if (job.name.startsWith("job-") && job.isDirectory) {
                    val apk = File(job, "Tal-$installed-android-arm64.apk")
                    if (apk.delete()) job.delete()
                }
            }
        }
    }

    private fun allowed() = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
        activity.packageManager.canRequestPackageInstalls()

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "Another update is in progress.", null)
            return
        }
        when (call.method) {
            "canInstallUpdate" -> result.success(allowed())
            "allowUpdates" -> {
                if (allowed()) return result.success(true)
                pending = result
                launch(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.fromParts("package", activity.packageName, null)), PERMISSION)
            }
            "installUpdate" -> {
                if (!allowed()) {
                    result.error("permission", "Allow installs from Tal before updating.", null)
                    return
                }
                val path = call.argument<String>("path")
                val version = call.argument<String>("version")
                pending = result
                worker.execute {
                    val uri = runCatching {
                        verifiedUri(File(requireNotNull(path)), requireNotNull(version))
                    }.getOrNull()
                    activity.runOnUiThread {
                        if (activity.isFinishing || activity.isDestroyed || uri == null) {
                            fail("The APK must be a newer version of Tal signed by the same developer.")
                        } else {
                            launch(Intent(Intent.ACTION_VIEW)
                                .setDataAndType(uri, "application/vnd.android.package-archive")
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                .putExtra(Intent.EXTRA_RETURN_RESULT, true), INSTALL)
                        }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    @Suppress("DEPRECATION")
    private fun launch(intent: Intent, request: Int) {
        try {
            activity.startActivityForResult(intent, request)
        } catch (_: RuntimeException) {
            fail("Android couldn’t open the update screen.")
        }
    }

    private fun fail(message: String) {
        pending?.error("installer", message, null)
        pending = null
    }

    fun onResult(request: Int, status: Int): Boolean {
        if (request != PERMISSION && request != INSTALL) return false
        val result = pending
        pending = null
        result?.success(if (request == PERMISSION) allowed() else status == Activity.RESULT_OK)
        return true
    }

    // Check the archive as installed on this Android version. An APK signed
    // for key rotation exposes the legacy signer on Android 7–8.
    @Suppress("DEPRECATION")
    private fun verifiedUri(file: File, version: String): Uri {
        val root = File(activity.cacheDir, "tal-updates").canonicalFile
        val apk = file.canonicalFile
        require(apk.parentFile?.parentFile == root && apk.parentFile?.name?.startsWith("job-") == true &&
            apk.name == "Tal-$version-android-arm64.apk" && apk.isFile)
        val manager = activity.packageManager
        val modern = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P
        val flags = if (modern) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        val installed = manager.getPackageInfo(activity.packageName, flags)
        val candidate = requireNotNull(manager.getPackageArchiveInfo(apk.path, flags))
        fun code(info: PackageInfo) = if (modern) info.longVersionCode else info.versionCode.toLong()
        fun signers(info: PackageInfo) =
            (if (modern) info.signingInfo?.apkContentsSigners else info.signatures)?.toSet().orEmpty()
        require(candidate.packageName == activity.packageName && candidate.versionName == version)
        require(code(candidate) > code(installed))
        val trusted = signers(installed)
        require(trusted.isNotEmpty() && trusted == signers(candidate))
        return FileProvider.getUriForFile(activity, "${activity.packageName}.updates", apk)
    }

    private companion object {
        const val PERMISSION = 73
        const val INSTALL = 74
    }
}
