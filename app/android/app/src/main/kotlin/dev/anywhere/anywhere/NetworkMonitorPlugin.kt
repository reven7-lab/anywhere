package dev.anywhere.anywhere

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Streams Android `ConnectivityManager.NetworkCallback` connectivity & transport transitions
 * (`online`, `isWifi`, `isMetered`, `transport`) to Dart.
 */
class NetworkMonitorPlugin(
    context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private var eventSink: EventChannel.EventSink? = null
    private var callback: ConnectivityManager.NetworkCallback? = null

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getStatus" -> result.success(currentStatusMap())
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        emitCurrentStatus()
        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) = emitCurrentStatus()
            override fun onLost(network: Network) = emitCurrentStatus()
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) =
                emitCurrentStatus()
        }
        callback = cb
        runCatching { cm.registerDefaultNetworkCallback(cb) }
    }

    override fun onCancel(arguments: Any?) {
        unregisterCallback()
        eventSink = null
    }

    private fun unregisterCallback() {
        callback?.let { cb ->
            runCatching { cm.unregisterNetworkCallback(cb) }
        }
        callback = null
    }

    private fun emitCurrentStatus() {
        val snapshot = currentStatusMap()
        mainHandler.post { eventSink?.success(snapshot) }
    }

    private fun currentStatusMap(): Map<String, Any> {
        val active = cm.activeNetwork
        val caps = if (active != null) cm.getNetworkCapabilities(active) else null
        if (caps == null) {
            return mapOf(
                "online" to false,
                "isWifi" to false,
                "isMetered" to true,
                "transport" to "none",
            )
        }
        val hasInternet = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        val isWifi = caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
        val isMetered = !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
        val transport = when {
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellular"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN) -> "vpn"
            else -> "other"
        }
        return mapOf(
            "online" to hasInternet,
            "isWifi" to isWifi,
            "isMetered" to isMetered,
            "transport" to transport,
        )
    }

    fun dispose() {
        unregisterCallback()
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
    }

    companion object {
        const val METHOD_CHANNEL = "dev.anywhere/network_monitor"
        const val EVENT_CHANNEL = "dev.anywhere/network_monitor_events"
    }
}
