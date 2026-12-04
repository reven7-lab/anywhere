package dev.anywhere.anywhere

import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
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
import java.io.FileOutputStream
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Hardware-backed Android Keystore AES-256-GCM credential vault storing encrypted SSH private keys,
 * passphrases, certificates and saved login passwords inside `noBackupFilesDir`. Never logs secret payloads.
 *
 * - Slots with `requireBiometric = false` use `anywhere_vault_aes256_gcm_v1` (envelope v2).
 * - Slots with `requireBiometric = true` use a dedicated `setUserAuthenticationRequired(true)` key
 *   (`anywhere_vault_aes256_gcm_bio_v1`, envelope v3) cryptographically bound to
 *   `BiometricPrompt.CryptoObject` on both encryption and decryption.
 * - Existing v1/v2 slots remain readable for seamless upgrades.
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

        if (requireBiometric) {
            if (!canUseBiometric()) {
                plaintext.fill(0)
                result.error(
                    "biometric_unavailable",
                    "Biometric or device credential authentication is required to protect this slot",
                    null,
                )
                return
            }
            try {
                val cipher = Cipher.getInstance(AES_GCM_TRANSFORMATION)
                cipher.init(Cipher.ENCRYPT_MODE, getOrCreateBiometricKey())
                authenticateBiometricWithCrypto(
                    title = "Protect SSH Credential",
                    cipher = cipher,
                    onSuccess = { authedCipher ->
                        persistEncryptedSlot(
                            slotId = slotId,
                            plaintext = plaintext,
                            requireBiometric = true,
                            version = 3,
                            cipher = authedCipher,
                            result = result,
                        )
                    },
                    onFailure = { code, msg ->
                        plaintext.fill(0)
                        result.error(code, msg, null)
                    },
                )
            } catch (e: KeyPermanentlyInvalidatedException) {
                plaintext.fill(0)
                result.error(
                    "biometric_key_invalidated",
                    "Biometric keystore key was invalidated after biometric changes",
                    null,
                )
            } catch (e: Exception) {
                plaintext.fill(0)
                result.error("vault_write_failed", e.message ?: "failed to initialize biometric cipher", null)
            }
            return
        }

        try {
            val cipher = Cipher.getInstance(AES_GCM_TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, getOrCreateMasterKey())
            persistEncryptedSlot(
                slotId = slotId,
                plaintext = plaintext,
                requireBiometric = false,
                version = 2,
                cipher = cipher,
                result = result,
            )
        } catch (e: Exception) {
            plaintext.fill(0)
            result.error("vault_write_failed", e.message ?: "failed to encrypt credential", null)
        }
    }

    private fun persistEncryptedSlot(
        slotId: String,
        plaintext: ByteArray,
        requireBiometric: Boolean,
        version: Int,
        cipher: Cipher,
        result: MethodChannel.Result,
    ) {
        try {
            cipher.updateAAD("$slotId|$requireBiometric".toByteArray(Charsets.UTF_8))
            val iv = cipher.iv
            val ciphertext = cipher.doFinal(plaintext)

            val envelope = JSONObject().apply {
                put("v", version)
                put("slotId", slotId)
                put("requireBiometric", requireBiometric)
                put("iv", android.util.Base64.encodeToString(iv, android.util.Base64.NO_WRAP))
                put("ct", android.util.Base64.encodeToString(ciphertext, android.util.Base64.NO_WRAP))
            }
            val target = slotFile(slotId)
            val tmp = File(target.parentFile, "${target.name}.${System.nanoTime()}.tmp")
            FileOutputStream(tmp).use { fos ->
                fos.write(envelope.toString().toByteArray(Charsets.UTF_8))
                fos.flush()
                fos.fd.sync()
            }
            if (!tmp.renameTo(target)) {
                tmp.copyTo(target, overwrite = true)
                tmp.delete()
            }
            result.success(null)
        } catch (e: Exception) {
            result.error("vault_write_failed", e.message ?: "failed to encrypt credential", null)
        } finally {
            plaintext.fill(0)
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
            val version = envelope.optInt("v", 1)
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
                if (version >= 3) {
                    val iv = android.util.Base64.decode(envelope.getString("iv"), android.util.Base64.NO_WRAP)
                    val cipher = Cipher.getInstance(AES_GCM_TRANSFORMATION)
                    cipher.init(Cipher.DECRYPT_MODE, getOrCreateBiometricKey(), GCMParameterSpec(128, iv))
                    authenticateBiometricWithCrypto(
                        title = promptTitle,
                        cipher = cipher,
                        onSuccess = { authedCipher ->
                            decryptWithCipherAndReply(slotId, envelope, authedCipher, result)
                        },
                        onFailure = { code, msg ->
                            result.error(code, msg, null)
                        },
                    )
                } else {
                    // Legacy v1/v2 slot encrypted with non-biometric master key.
                    authenticateBiometricLegacy(
                        title = promptTitle,
                        onSuccess = {
                            decryptLegacyAndReply(slotId, envelope, result)
                        },
                        onFailure = { code, msg ->
                            result.error(code, msg, null)
                        },
                    )
                }
            } else {
                decryptLegacyAndReply(slotId, envelope, result)
            }
        } catch (e: KeyPermanentlyInvalidatedException) {
            result.error(
                "biometric_key_invalidated",
                "Biometric keystore key was invalidated; please re-save this credential",
                null,
            )
        } catch (e: Exception) {
            result.error("vault_read_failed", e.message ?: "failed to read credential", null)
        }
    }

    private fun decryptLegacyAndReply(
        expectedSlotId: String,
        envelope: JSONObject,
        result: MethodChannel.Result,
    ) {
        try {
            val iv = android.util.Base64.decode(envelope.getString("iv"), android.util.Base64.NO_WRAP)
            val cipher = Cipher.getInstance(AES_GCM_TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateMasterKey(), GCMParameterSpec(128, iv))
            decryptWithCipherAndReply(expectedSlotId, envelope, cipher, result)
        } catch (e: Exception) {
            result.error("vault_decrypt_failed", e.message ?: "failed to decrypt credential", null)
        }
    }

    private fun decryptWithCipherAndReply(
        expectedSlotId: String,
        envelope: JSONObject,
        cipher: Cipher,
        result: MethodChannel.Result,
    ) {
        try {
            val version = envelope.optInt("v", 1)
            val requireBiometric = envelope.optBoolean("requireBiometric", false)
            val ct = android.util.Base64.decode(envelope.getString("ct"), android.util.Base64.NO_WRAP)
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
                "requireBiometric" to requireBiometric,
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

    private fun allowedBiometricAuthenticators(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            BiometricManager.Authenticators.BIOMETRIC_STRONG or
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
        } else {
            // Prior to API 30, CryptoObject only supports BIOMETRIC_STRONG.
            BiometricManager.Authenticators.BIOMETRIC_STRONG
        }
    }

    private fun canUseBiometric(): Boolean {
        val manager = BiometricManager.from(activity)
        return manager.canAuthenticate(allowedBiometricAuthenticators()) == BiometricManager.BIOMETRIC_SUCCESS
    }

    private fun buildPromptInfo(title: String, allowDeviceCredential: Boolean): BiometricPrompt.PromptInfo {
        val builder = BiometricPrompt.PromptInfo.Builder().setTitle(title)
        if (allowDeviceCredential && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            builder.setAllowedAuthenticators(
                BiometricManager.Authenticators.BIOMETRIC_STRONG or
                    BiometricManager.Authenticators.DEVICE_CREDENTIAL,
            )
        } else {
            builder
                .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                .setNegativeButtonText("Cancel")
        }
        return builder.build()
    }

    private fun authenticateBiometricWithCrypto(
        title: String,
        cipher: Cipher,
        onSuccess: (Cipher) -> Unit,
        onFailure: (String, String) -> Unit,
    ) {
        val executor = ContextCompat.getMainExecutor(activity)
        val prompt = BiometricPrompt(
            activity,
            executor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
                    val authedCipher = authResult.cryptoObject?.cipher
                    if (authedCipher != null) {
                        onSuccess(authedCipher)
                    } else {
                        onFailure("biometric_crypto_missing", "Authenticated cipher was not returned")
                    }
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    onFailure("biometric_cancelled", errString.toString())
                }
            },
        )
        val info = buildPromptInfo(title, allowDeviceCredential = true)
        activity.runOnUiThread {
            prompt.authenticate(info, BiometricPrompt.CryptoObject(cipher))
        }
    }

    private fun authenticateBiometricLegacy(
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
        val info = buildPromptInfo(title, allowDeviceCredential = true)
        activity.runOnUiThread { prompt.authenticate(info) }
    }

    private fun getOrCreateMasterKey(): SecretKey {
        return getOrCreateKey(KEY_ALIAS, requireUserAuth = false)
    }

    private fun getOrCreateBiometricKey(): SecretKey {
        return getOrCreateKey(BIO_KEY_ALIAS, requireUserAuth = true)
    }

    private fun getOrCreateKey(alias: String, requireUserAuth: Boolean): SecretKey {
        val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        (ks.getKey(alias, null) as? SecretKey)?.let { return it }

        val keyGen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                keyGen.init(buildKeySpec(alias, strongBox = true, requireUserAuth = requireUserAuth))
                return keyGen.generateKey()
            } catch (_: Exception) {
                // Automatic fallback to TEE hardware keystore when StrongBox is unavailable.
            }
        }
        keyGen.init(buildKeySpec(alias, strongBox = false, requireUserAuth = requireUserAuth))
        return keyGen.generateKey()
    }

    private fun buildKeySpec(
        alias: String,
        strongBox: Boolean,
        requireUserAuth: Boolean,
    ): KeyGenParameterSpec {
        val builder = KeyGenParameterSpec.Builder(
            alias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setRandomizedEncryptionRequired(true)
        if (requireUserAuth) {
            builder.setUserAuthenticationRequired(true)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                builder.setUserAuthenticationParameters(
                    0,
                    KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL,
                )
            } else {
                @Suppress("DEPRECATION")
                builder.setUserAuthenticationValidityDurationSeconds(-1)
            }
        }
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
        private const val BIO_KEY_ALIAS = "anywhere_vault_aes256_gcm_bio_v1"
        private const val AES_GCM_TRANSFORMATION = "AES/GCM/NoPadding"
    }
}
