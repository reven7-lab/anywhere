package dev.anywhere.anywhere

import android.content.Intent
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    private var credentialVault: CredentialVaultPlugin? = null
    private var networkMonitor: NetworkMonitorPlugin? = null
    private var mediaClipboard: MediaClipboardPlugin? = null
    private var soundAlert: SoundAlertPlugin? = null
    private var nativeTerminalInput: NativeTerminalInputFactory? = null
    private var speechDictation: SpeechDictationPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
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

    override fun onDestroy() {
        credentialVault?.dispose()
        networkMonitor?.dispose()
        mediaClipboard?.dispose()
        soundAlert?.dispose()
        nativeTerminalInput?.dispose()
        speechDictation?.dispose()
        super.onDestroy()
    }
}
