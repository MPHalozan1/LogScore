package com.example.zgs_sodnik

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiConfiguration
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    private val channelName = "logscore/wifi"
    private var activeCallback: ConnectivityManager.NetworkCallback? = null
    private var activeNetwork: Network? = null
    private var activeSsid: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "connectToHotspot" -> {
                        val ssid = call.argument<String>("ssid")?.trim() ?: ""
                        val password = call.argument<String>("password")?.trim() ?: ""
                        if (ssid.isEmpty()) {
                            result.success(mapOf("connected" to false, "bound" to false, "message" to "Manjka SSID omrežja."))
                            return@setMethodCallHandler
                        }
                        connectToHotspot(ssid, password, result)
                    }
                    "bindExistingWifi" -> {
                        bindExistingWifi(result)
                    }
                    "disconnectHotspot" -> {
                        disconnectHotspot()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun connectivityManager(): ConnectivityManager =
        applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    private fun clearCallback() {
        val cm = connectivityManager()
        activeCallback?.let {
            try {
                cm.unregisterNetworkCallback(it)
            } catch (_: Exception) {
            }
            activeCallback = null
        }
        try {
            cm.bindProcessToNetwork(null)
        } catch (_: Exception) {
        }
        activeNetwork = null
        activeSsid = null
    }

    private fun connectToHotspot(ssid: String, password: String, result: MethodChannel.Result) {
        val cm = connectivityManager()
        val curNet = activeNetwork
        if (activeSsid == ssid && curNet != null) {
            try {
                val caps = cm.getNetworkCapabilities(curNet)
                if (caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                    val bound = cm.bindProcessToNetwork(curNet)
                    result.success(
                        mapOf(
                            "connected" to true,
                            "bound" to bound,
                            "message" to "Že povezano na Wi-Fi $ssid."
                        )
                    )
                    return
                }
            } catch (_: Exception) {
            }
        }
        clearCallback()

        val replied = AtomicBoolean(false)
        fun replyOnce(payload: Map<String, Any>) {
            if (replied.compareAndSet(false, true)) {
                mainHandler.post { result.success(payload) }
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val specBuilder = WifiNetworkSpecifier.Builder().setSsid(ssid)
            if (password.isNotEmpty()) {
                specBuilder.setWpa2Passphrase(password)
            }
            val request = NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                .setNetworkSpecifier(specBuilder.build())
                .build()

            val cb = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    activeNetwork = network
                    activeSsid = ssid
                    val bound = cm.bindProcessToNetwork(network)
                    replyOnce(
                        mapOf(
                            "connected" to true,
                            "bound" to bound,
                            "message" to "Povezano na Wi-Fi $ssid (brez interneta)."
                        )
                    )
                }

                override fun onUnavailable() {
                    activeNetwork = null
                    activeSsid = null
                    cm.bindProcessToNetwork(null)
                    replyOnce(
                        mapOf(
                            "connected" to false,
                            "bound" to false,
                            "message" to "Povezava na Wi-Fi $ssid ni bila potrjena ali je nedostopna."
                        )
                    )
                }

                override fun onLost(network: Network) {
                    if (activeNetwork == network) {
                        activeNetwork = null
                        activeSsid = null
                    }
                    cm.bindProcessToNetwork(null)
                }
            }
            activeCallback = cb
            try {
                cm.requestNetwork(request, cb, 25000)
            } catch (e: Exception) {
                clearCallback()
                replyOnce(
                    mapOf(
                        "connected" to false,
                        "bound" to false,
                        "message" to "Napaka zahteve Wi-Fi: ${e.message ?: e.toString()}"
                    )
                )
            }
        } else {
            @Suppress("DEPRECATION")
            try {
                val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                if (!wm.isWifiEnabled) {
                    wm.isWifiEnabled = true
                }
                val conf = WifiConfiguration().apply {
                    SSID = "\"$ssid\""
                    if (password.isNotEmpty()) {
                        preSharedKey = "\"$password\""
                    } else {
                        allowedKeyManagement.set(WifiConfiguration.KeyMgmt.NONE)
                    }
                }
                val netId = wm.addNetwork(conf)
                if (netId != -1) {
                    wm.disconnect()
                    wm.enableNetwork(netId, true)
                    wm.reconnect()
                }
                val request = NetworkRequest.Builder()
                    .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                    .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                    .build()
                val cb = object : ConnectivityManager.NetworkCallback() {
                    override fun onAvailable(network: Network) {
                        activeNetwork = network
                        activeSsid = ssid
                        val bound = cm.bindProcessToNetwork(network)
                        replyOnce(mapOf("connected" to true, "bound" to bound, "message" to "Povezano na $ssid."))
                    }
                }
                activeCallback = cb
                cm.requestNetwork(request, cb)
                mainHandler.postDelayed({
                    replyOnce(mapOf("connected" to true, "bound" to false, "message" to "Wi-Fi zahteva poslana za $ssid."))
                }, 4000)
            } catch (e: Exception) {
                replyOnce(mapOf("connected" to false, "bound" to false, "message" to (e.message ?: "Napaka Wi-Fi.")))
            }
        }
    }

    private fun bindExistingWifi(result: MethodChannel.Result) {
        val cm = connectivityManager()
        try {
            val remembered = activeNetwork
            if (remembered != null) {
                val caps = cm.getNetworkCapabilities(remembered)
                if (caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                    val bound = cm.bindProcessToNetwork(remembered)
                    result.success(mapOf("bound" to bound))
                    return
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val activeNet = cm.activeNetwork
                if (activeNet != null) {
                    val caps = cm.getNetworkCapabilities(activeNet)
                    if (caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                        val bound = cm.bindProcessToNetwork(activeNet)
                        result.success(mapOf("bound" to bound))
                        return
                    }
                }
            }
            @Suppress("DEPRECATION")
            val networks = cm.allNetworks
            for (net in networks) {
                val caps = cm.getNetworkCapabilities(net) ?: continue
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                    val bound = cm.bindProcessToNetwork(net)
                    result.success(mapOf("bound" to bound))
                    return
                }
            }
        } catch (_: Exception) {
        }
        result.success(mapOf("bound" to false))
    }

    private fun disconnectHotspot() {
        clearCallback()
    }

    override fun onDestroy() {
        clearCallback()
        super.onDestroy()
    }
}
