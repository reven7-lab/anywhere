package dev.anywhere.anywhere

import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var appPathsChannel: MethodChannel? = null
    private var credentialVault: CredentialVaultPlugin? = null
    private var networkMonitor: NetworkMonitorPlugin? = null
    private var mediaClipboard: MediaClipboardPlugin? = null
    private var soundAlert: SoundAlertPlugin? = null
    private var nativeTerminalInput: NativeTerminalInputFactory? = null
    private var speechDictation: SpeechDictationPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        appPathsChannel = MethodChannel(messenger, "dev.anywhere/app_paths").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "getFilesDir" -> result.success(applicationContext.filesDir.absolutePath)
                    "getAppVersion" -> result.success(readAppVersionName())
                    else -> result.notImplemented()
                }
            }
        }
        credentialVault = CredentialVaultPlugin(this, messenger)
        networkMonitor = NetworkMonitorPlugin(applicationContext, messenger)
        mediaClipboard = MediaClipboardPlugin(this, messenger)
        soundAlert = SoundAlertPlugin(applicationContext, messenger)
        speechDictation = SpeechDictationPlugin(this, messenger)

        val inputFactory = NativeTerminalInputFactory(messenger)
        nativeTerminalInput = inputFactory
        flutterEngine.platformViewsController.registry.registerViewFactory(
            NativeTerminalInputFactory.VIEW_TYPE,
            inputFactory,
        )
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (mediaClipboard?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (speechDictation?.onRequestPermissionsResult(requestCode, grantResults) == true) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    private fun readAppVersionName(): String? = runCatching {
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(
                packageName,
                PackageManager.PackageInfoFlags.of(0),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, 0)
        }
        info.versionName
    }.getOrNull()

    override fun onDestroy() {
        appPathsChannel?.setMethodCallHandler(null)
        appPathsChannel = null
        credentialVault?.dispose()
        networkMonitor?.dispose()
        mediaClipboard?.dispose()
        soundAlert?.dispose()
        nativeTerminalInput?.dispose()
        speechDictation?.dispose()
        super.onDestroy()
    }
}
