package io.github.ganeshapp.tal

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.media.AudioAttributes
import android.media.SoundPool
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Move sounds and the system file picker for backups and game exports. */
class MainActivity : FlutterActivity() {
    private val sounds = mutableMapOf<String, Int>()
    private var pool: SoundPool? = null
    private val files = Executors.newSingleThreadExecutor()
    private val updater = TalUpdater(this, files)
    private var pending: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        updater.removeInstalledApk()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tal/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstallUpdate", "allowUpdates", "installUpdate" -> updater.handle(call, result)
                    "loadSounds" -> {
                        loadSounds(call.arguments<List<String>>() ?: emptyList())
                        result.success(null)
                    }
                    "play" -> {
                        sounds[call.arguments<String>()]?.let { pool?.play(it, 1f, 1f, 1, 0, 1f) }
                        result.success(null)
                    }
                    "saveFile" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("file", "Missing file contents.", null)
                            return@setMethodCallHandler
                        }
                        ask(
                            Intent(Intent.ACTION_CREATE_DOCUMENT)
                                .addCategory(Intent.CATEGORY_OPENABLE)
                                .setType(call.argument<String>("mime"))
                                .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")),
                            SAVE, result, bytes,
                        )
                    }
                    "openText" -> ask(
                        Intent(Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("*/*"),
                        OPEN, result,
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun loadSounds(names: List<String>) {
        if (pool != null) return
        val created = SoundPool.Builder()
            .setMaxStreams(3)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            ).build()
        pool = created
        val loader = FlutterInjector.instance().flutterLoader()
        for (name in names) {
            assets.openFd(loader.getLookupKeyForAsset(name)).use { sounds[name] = created.load(it, 1) }
        }
    }

    private fun ask(intent: Intent, code: Int, result: MethodChannel.Result, bytes: ByteArray? = null) {
        if (pending != null) {
            result.error("busy", "A file is already being chosen.", null)
            return
        }
        pending = result
        pendingBytes = bytes
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, code)
        } catch (e: ActivityNotFoundException) {
            pending = null
            pendingBytes = null
            result.error("unavailable", "This device has no file picker.", null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (updater.onResult(requestCode, resultCode)) return
        if (requestCode != SAVE && requestCode != OPEN) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pending ?: return
        val bytes = pendingBytes
        pending = null
        pendingBytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(if (requestCode == SAVE) false else null)
            return
        }
        files.execute {
            val outcome = runCatching<Any?> {
                if (requestCode == SAVE) {
                    contentResolver.openOutputStream(uri, "wt")!!.use { it.write(checkNotNull(bytes)) }
                    true
                } else {
                    contentResolver.openInputStream(uri)!!.use { it.readBytes().toString(Charsets.UTF_8) }
                }
            }
            runOnUiThread {
                outcome.fold(
                    { result.success(it) },
                    { result.error("file", it.message ?: "The file could not be used.", null) },
                )
            }
        }
    }

    override fun onDestroy() {
        pool?.release()
        pool = null
        sounds.clear()
        files.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val SAVE = 71
        const val OPEN = 72
    }
}
