package com.example.zgs_sodnik

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

//**************************************************************************
// MainActivity registers the dedicated 'logscore/wifi_burst' platform     *
// channel (and legacy 'logscore/wifi' alias) backed by WifiBurstHelper.   *
//**************************************************************************
class MainActivity : FlutterActivity() {
    private val burstChannelName = "logscore/wifi_burst"
    private val legacyChannelName = "logscore/wifi"
    private var burstHelper: WifiBurstHelper? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val helper = WifiBurstHelper(applicationContext)
        burstHelper = helper

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, burstChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "connect" -> {
                        val ssid = call.argument<String>("ssid") ?: ""
                        val password = call.argument<String>("password") ?: ""
                        val timeoutMs = call.argument<Int>("timeoutMs") ?: 12000
                        helper.connect(ssid, password, timeoutMs, result)
                    }
                    "bindExistingWifi" -> {
                        result.success(mapOf("bound" to helper.bindExistingWifiInternal()))
                    }
                    "isConnectedToWifi" -> {
                        result.success(helper.isConnectedToWifi())
                    }
                    "disconnect" -> {
                        helper.disconnect()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, legacyChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "connectToHotspot" -> {
                        val ssid = call.argument<String>("ssid") ?: ""
                        val password = call.argument<String>("password") ?: ""
                        helper.connect(ssid, password, 12000, result)
                    }
                    "bindExistingWifi" -> {
                        result.success(mapOf("bound" to helper.bindExistingWifiInternal()))
                    }
                    "disconnectHotspot" -> {
                        helper.disconnect()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        burstHelper?.disconnect()
        super.onDestroy()
    }
}
