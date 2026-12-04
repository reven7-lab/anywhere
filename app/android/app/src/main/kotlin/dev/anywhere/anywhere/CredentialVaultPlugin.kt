package dev.anywhere.anywhere

import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Hardware-backed Android Keystore AES-256-GCM credential vault storing encrypted SSH private keys,
 * passphrases, certificates and saved login passwords inside `noBackupFilesDir`. Never logs secret payloads.
 */
class CredentialVaultPlugin(
    private val activity: FragmentActivity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val vaultDir: File = File(activity.noBackupFilesDir, "anywhere_vault").apply { mkdirs() }

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "writeSecret" -> handleWriteSecret(call, result)
            "readSecret" -> handleReadSecret(call, result)
            "deleteSecret" -> handleDeleteSecret(call, result)
            "hasSecret" -> handleHasSecret(call, result)
            "listSlotIds" -> handleListSlotIds(result)
            "isBiometricAvailable" -> result.success(canUseBiometric())
            else -> result.notImplemented()
        }
    }

    private fun handleWriteSecret(call: MethodCall, result: MethodChannel.Result) {
        val slotId = call.argument<String>("slotId")?.trim().orEmpty()
        val payloadMap = call.argument<Map<String, Any?>>("payload")
        val requireBiometric = call.argument<Boolean>("requireBiometric") ?: false
        if (slotId.isEmpty() || payloadMap == null) {
            result.error("invalid_args", "slotId and payload are required", null)
            return
        }
        try {
            val plaintext = JSONObject().apply {
                put("slotId", slotId)
                put("privateKeyPem", payloadMap["privateKeyPem"] as? String ?: "")
                val pass = payloadMap["passphrase"] as? String
                if (!pass.isNullOrEmpty()) put("passphrase", pass)
                val cert = payloadMap["certificateOpenssh"] as? String
                if (!cert.isNullOrEmpty()) put("certificateOpenssh", cert)
                val password = payloadMap["password"] as? String
                if (!password.isNullOrEmpty()) put("password", password)
            }.toString().toByteArray(Charsets.UTF_8)

            val cipher = Cipher.getInstance(AES_GCM_TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, getOrCreateMasterKey())
            cipher.updateAAD("$slotId|$requireBiometric".toByteArray(Charsets.UTF_8))
            val iv = cipher.iv
            val ciphertext = cipher.doFinal(plaintext)
            plaintext.fill(0)

            val envelope = JSONObject().apply {
                put("v", 2)
                put("slotId", slotId)
                put("requireBiometric", requireBiometric)
                put("iv", android.util.Base64.encodeToString(iv, android.util.Base64.NO_WRAP))
                put("ct", android.util.Base64.encodeToString(ciphertext, android.util.Base64.NO_WRAP))
            }
            val target = slotFile(slotId)
            val tmp = File(target.parentFile, "${target.name}.tmp")
            tmp.writeText(envelope.toString(), Charsets.UTF_8)
            if (!tmp.renameTo(target)) {
                tmp.copyTo(target, overwrite = true)
                tmp.delete()
            }
            result.success(null)
        } catch (e: Exception) {
            result.error("vault_write_failed", e.message ?: "failed to encrypt credential", null)
        }
    }

    private fun handleReadSecret(call: MethodCall, result: MethodChannel.Result) {
        val slotId = call.argument<String>("slotId")?.trim().orEmpty()
        val promptTitle = call.argument<String>("biometricPromptTitle") ?: "Unlock SSH Credential"
        if (slotId.isEmpty()) {
            result.error("invalid_args", "slotId is required", null)
            return
        }
        val file = slotFile(slotId)
        if (!file.isFile) {
            result.success(null)
            return
        }
        try {
            val envelope = JSONObject(file.readText(Charsets.UTF_8))
            val requireBiometric = envelope.optBoolean("requireBiometric", false)
            if (requireBiometric) {
                if (!canUseBiometric()) {
                    result.error(
                        "biometric_unavailable",
                        "Biometric or device credential authentication is required for this slot",
                        null,
                    )
                    return
                }
                authenticateBiometric(promptTitle, onSuccess = {
                    decryptAndReply(slotId, envelope, result)
                }, onFailure = { code, msg ->
                    result.error(code, msg, null)
                })
            } else {
                decryptAndReply(slotId, envelope, result)
            }
        } catch (e: Exception) {
            result.error("vault_read_failed", e.message ?: "failed to read credential", null)
        }
    }

    private fun decryptAndReply(
        expectedSlotId: String,
        envelope: JSONObject,
        result: MethodChannel.Result,
    ) {
        try {
            val version = envelope.optInt("v", 1)
            val requireBiometric = envelope.optBoolean("requireBiometric", false)
            val iv = android.util.Base64.decode(envelope.getString("iv"), android.util.Base64.NO_WRAP)
            val ct = android.util.Base64.decode(envelope.getString("ct"), android.util.Base64.NO_WRAP)
            val cipher = Cipher.getInstance(AES_GCM_TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateMasterKey(), GCMParameterSpec(128, iv))
            if (version >= 2) {
                cipher.updateAAD("$expectedSlotId|$requireBiometric".toByteArray(Charsets.UTF_8))
            }
            val plaintext = cipher.doFinal(ct)
            val json = JSONObject(String(plaintext, Charsets.UTF_8))
            plaintext.fill(0)
            if (json.optString("slotId", "") != expectedSlotId) {
                result.error("vault_slot_mismatch", "decrypted credential slot mismatch", null)
                return
            }

            val out = hashMapOf<String, Any?>(
                "privateKeyPem" to json.optString("privateKeyPem", ""),
                "passphrase" to if (json.has("passphrase")) json.optString("passphrase") else null,
                "certificateOpenssh" to if (json.has("certificateOpenssh")) json.optString("certificateOpenssh") else null,
                "password" to if (json.has("password")) json.optString("password") else null,
            )
            result.success(out)
        } catch (e: Exception) {
            result.error("vault_decrypt_failed", e.message ?: "failed to decrypt credential", null)
        }
    }

    private fun handleDeleteSecret(call: MethodCall, result: MethodChannel.Result) {
        val slotId = call.argument<String>("slotId")?.trim().orEmpty()
        if (slotId.isNotEmpty()) {
            slotFile(slotId).delete()
        }
        result.success(null)
    }

    private fun handleHasSecret(call: MethodCall, result: MethodChannel.Result) {
        val slotId = call.argument<String>("slotId")?.trim().orEmpty()
        result.success(slotId.isNotEmpty() && slotFile(slotId).isFile)
    }

    private fun handleListSlotIds(result: MethodChannel.Result) {
        val ids = mutableListOf<String>()
        vaultDir.listFiles()?.forEach { file ->
            if (file.isFile && file.name.endsWith(".enc")) {
                runCatching {
                    val obj = JSONObject(file.readText(Charsets.UTF_8))
                    val id = obj.optString("slotId", "")
                    if (id.isNotEmpty()) ids.add(id)
                }
            }
        }
        ids.sort()
        result.success(ids)
    }

    private fun canUseBiometric(): Boolean {
        val manager = BiometricManager.from(activity)
        val authenticators = BiometricManager.Authenticators.BIOMETRIC_STRONG or
            BiometricManager.Authenticators.DEVICE_CREDENTIAL
        return manager.canAuthenticate(authenticators) == BiometricManager.BIOMETRIC_SUCCESS
    }

    private fun authenticateBiometric(
        title: String,
        onSuccess: () -> Unit,
        onFailure: (String, String) -> Unit,
    ) {
        val executor = ContextCompat.getMainExecutor(activity)
        val prompt = BiometricPrompt(
            activity,
            executor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
                    onSuccess()
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    onFailure("biometric_cancelled", errString.toString())
                }
            },
        )
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setAllowedAuthenticators(
                BiometricManager.Authenticators.BIOMETRIC_STRONG or
                    BiometricManager.Authenticators.DEVICE_CREDENTIAL,
            )
            .build()
        activity.runOnUiThread { prompt.authenticate(info) }
    }

    private fun getOrCreateMasterKey(): SecretKey {
        val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        (ks.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }

        val keyGen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                keyGen.init(buildKeySpec(strongBox = true))
                return keyGen.generateKey()
            } catch (_: Exception) {
                // Automatic fallback to TEE hardware keystore when StrongBox is unavailable.
            }
        }
        keyGen.init(buildKeySpec(strongBox = false))
        return keyGen.generateKey()
    }

    private fun buildKeySpec(strongBox: Boolean): KeyGenParameterSpec {
        val builder = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setRandomizedEncryptionRequired(true)
        if (strongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            builder.setIsStrongBoxBacked(true)
        }
        return builder.build()
    }

    private fun slotFile(slotId: String): File {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(slotId.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }
        return File(vaultDir, "$digest.enc")
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val CHANNEL_NAME = "dev.anywhere/credential_vault"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "anywhere_vault_aes256_gcm_v1"
        private const val AES_GCM_TRANSFORMATION = "AES/GCM/NoPadding"
    }
}
