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
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

//**************************************************************************
// Native Android Wi-Fi Burst bridge using WifiNetworkSpecifier.Builder +   *
// ConnectivityManager.bindProcessToNetwork for temporary hotspot bursts.   *
// Guarantees immediate release of the hotspot slot on disconnect().        *
//**************************************************************************
class WifiBurstHelper(private val appContext: Context) {
    private var activeCallback: ConnectivityManager.NetworkCallback? = null
    private var activeNetwork: Network? = null
    private var activeSsid: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    private fun connectivityManager(): ConnectivityManager =
        appContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    fun connect(ssid: String, password: String, timeoutMs: Int, result: MethodChannel.Result) {
        val cleanSsid = ssid.trim()
        val cleanPass = password.trim()
        if (cleanSsid.isEmpty()) {
            result.success(mapOf("connected" to false, "bound" to false, "message" to "Manjka SSID omrežja."))
            return
        }

        val cm = connectivityManager()
        val curNet = activeNetwork
        if (activeSsid == cleanSsid && curNet != null) {
            try {
                val caps = cm.getNetworkCapabilities(curNet)
                if (caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                    val bound = cm.bindProcessToNetwork(curNet)
                    result.success(
                        mapOf(
                            "connected" to true,
                            "bound" to bound,
                            "message" to "Že povezano na Wi-Fi $cleanSsid."
                        )
                    )
                    return
                }
            } catch (_: Exception) {
            }
        }

        // Check if system is already manually connected to the target SSID
        try {
            val wm = appContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
            @Suppress("DEPRECATION")
            val currentInfoSsid = wm?.connectionInfo?.ssid?.replace("\"", "")?.trim()
            if (currentInfoSsid == cleanSsid) {
                val bound = bindExistingWifiInternal()
                if (bound) {
                    activeSsid = cleanSsid
                    result.success(
                        mapOf(
                            "connected" to true,
                            "bound" to true,
                            "alreadyConnected" to true,
                            "message" to "Ročno povezano na $cleanSsid."
                        )
                    )
                    return
                }
            }
        } catch (_: Exception) {
        }

        disconnect()

        val replied = AtomicBoolean(false)
        fun replyOnce(payload: Map<String, Any>) {
            if (replied.compareAndSet(false, true)) {
                mainHandler.post { result.success(payload) }
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val specBuilder = WifiNetworkSpecifier.Builder().setSsid(cleanSsid)
            if (cleanPass.isNotEmpty()) {
                specBuilder.setWpa2Passphrase(cleanPass)
            }
            val request = NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                .setNetworkSpecifier(specBuilder.build())
                .build()

            val cb = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    activeNetwork = network
                    activeSsid = cleanSsid
                    val bound = cm.bindProcessToNetwork(network)
                    replyOnce(
                        mapOf(
                            "connected" to true,
                            "bound" to bound,
                            "message" to "Burst povezan na $cleanSsid."
                        )
                    )
                }

                override fun onUnavailable() {
                    activeNetwork = null
                    activeSsid = null
                    try {
                        cm.bindProcessToNetwork(null)
                    } catch (_: Exception) {
                    }
                    replyOnce(
                        mapOf(
                            "connected" to false,
                            "bound" to false,
                            "hotspotFull" to true,
                            "message" to "Dostopna točka $cleanSsid ni dosegljiva ali so vsa mesta zasedena."
                        )
                    )
                }

                override fun onLost(network: Network) {
                    if (activeNetwork == network) {
                        activeNetwork = null
                        activeSsid = null
                    }
                    try {
                        cm.bindProcessToNetwork(null)
                    } catch (_: Exception) {
                    }
                }
            }

            activeCallback = cb
            try {
                cm.requestNetwork(request, cb, timeoutMs.coerceIn(5000, 30000))
            } catch (e: Exception) {
                disconnect()
                replyOnce(
                    mapOf(
                        "connected" to false,
                        "bound" to false,
                        "message" to "Napaka zahteve Wi-Fi Burst: ${e.message ?: e.toString()}"
                    )
                )
            }
        } else {
            @Suppress("DEPRECATION")
            try {
                val wm = appContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                if (!wm.isWifiEnabled) {
                    wm.isWifiEnabled = true
                }
                val conf = WifiConfiguration().apply {
                    SSID = "\"$cleanSsid\""
                    if (cleanPass.isNotEmpty()) {
                        preSharedKey = "\"$cleanPass\""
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
                        activeSsid = cleanSsid
                        val bound = cm.bindProcessToNetwork(network)
                        replyOnce(mapOf("connected" to true, "bound" to bound, "message" to "Povezano na $cleanSsid."))
                    }
                }
                activeCallback = cb
                cm.requestNetwork(request, cb)
                mainHandler.postDelayed({
                    replyOnce(mapOf("connected" to true, "bound" to false, "message" to "Wi-Fi zahteva poslana za $cleanSsid."))
                }, 4000)
            } catch (e: Exception) {
                replyOnce(mapOf("connected" to false, "bound" to false, "message" to (e.message ?: "Napaka Wi-Fi.")))
            }
        }
    }

    fun bindExistingWifiInternal(): Boolean {
        val cm = connectivityManager()
        try {
            val remembered = activeNetwork
            if (remembered != null) {
                val caps = cm.getNetworkCapabilities(remembered)
                if (caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                    return cm.bindProcessToNetwork(remembered)
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val activeNet = cm.activeNetwork
                if (activeNet != null) {
                    val caps = cm.getNetworkCapabilities(activeNet)
                    if (caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                        activeNetwork = activeNet
                        return cm.bindProcessToNetwork(activeNet)
                    }
                }
            }
            @Suppress("DEPRECATION")
            for (net in cm.allNetworks) {
                val caps = cm.getNetworkCapabilities(net) ?: continue
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                    activeNetwork = net
                    return cm.bindProcessToNetwork(net)
                }
            }
        } catch (_: Exception) {
        }
        return false
    }

    fun isConnectedToWifi(): Boolean {
        val cm = connectivityManager()
        try {
            val net = activeNetwork ?: cm.activeNetwork ?: return false
            val caps = cm.getNetworkCapabilities(net) ?: return false
            return caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
        } catch (_: Exception) {
            return false
        }
    }

    fun disconnect() {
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
}
