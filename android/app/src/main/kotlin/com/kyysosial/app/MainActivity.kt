package com.kyysosial.app

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.net.Inet4Address
import java.net.NetworkInterface

class MainActivity : FlutterActivity() {
    private val methodChannelName = "kyy_sosial/lan_nsd"
    private val eventChannelName = "kyy_sosial/lan_nsd_events"

    private var eventSink: EventChannel.EventSink? = null
    private var nsdManager: NsdManager? = null
    private var multicastLock: WifiManager.MulticastLock? = null

    private var discoveryListener: NsdManager.DiscoveryListener? = null
    private var registrationListener: NsdManager.RegistrationListener? = null

    private var localDeviceId: String = ""
    private var localDeviceName: String = "KYY-Android"
    private var registeredServiceName: String? = null
    private val peers = linkedMapOf<String, Map<String, Any>>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        nsdManager = getSystemService(Context.NSD_SERVICE) as NsdManager

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    emitPeers()
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startDiscoveryAndAdvertise" -> {
                        val serviceType = (call.argument<String>("serviceType") ?: "_kyysosial._tcp.")
                            .trimEnd('.')
                        val port = call.argument<Int>("port") ?: 45454
                        localDeviceId = call.argument<String>("deviceId") ?: ""
                        localDeviceName = call.argument<String>("deviceName") ?: "KYY-Android"
                        startNsd(serviceType, port)
                        result.success(null)
                    }
                    "stopDiscoveryAndAdvertise" -> {
                        stopNsd()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun startNsd(serviceType: String, port: Int) {
        stopNsd()
        val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        multicastLock = wifiManager.createMulticastLock("kyy_sosial_lock").apply {
            setReferenceCounted(true)
            acquire()
        }

        val localIps = getLocalIpv4Addresses()
        val serviceInfo = NsdServiceInfo().apply {
            serviceName = "$localDeviceName-${localDeviceId.take(6)}"
            serviceType = "_kyysosial._tcp"
            setPort(port)
        }

        registrationListener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) {
                registeredServiceName = info.serviceName
            }
            override fun onRegistrationFailed(info: NsdServiceInfo, errorCode: Int) {}
            override fun onServiceUnregistered(info: NsdServiceInfo) {
                registeredServiceName = null
            }
            override fun onUnregistrationFailed(info: NsdServiceInfo, errorCode: Int) {}
        }
        nsdManager?.registerService(serviceInfo, NsdManager.PROTOCOL_DNS_SD, registrationListener)

        discoveryListener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(regType: String) {}
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {}
            override fun onDiscoveryStopped(serviceType: String) {}
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {}

            override fun onServiceFound(serviceInfo: NsdServiceInfo) {
                if (serviceInfo.serviceName == registeredServiceName) return
                nsdManager?.resolveService(serviceInfo, object : NsdManager.ResolveListener {
                    override fun onResolveFailed(info: NsdServiceInfo, errorCode: Int) {}
                    override fun onServiceResolved(resolved: NsdServiceInfo) {
                        if (resolved.serviceName == registeredServiceName) return
                        val hostIp = resolved.host?.hostAddress ?: return
                        if (localIps.contains(hostIp)) return
                        val id = "nsd-${resolved.serviceName}-$hostIp"
                        peers[id] = mapOf(
                            "id" to id,
                            "name" to resolved.serviceName,
                            "hostIp" to hostIp,
                            "port" to resolved.port,
                            "signalDbm" to -52
                        )
                        emitPeers()
                    }
                })
            }

            override fun onServiceLost(serviceInfo: NsdServiceInfo) {
                val toRemove = peers.keys.filter { it.contains(serviceInfo.serviceName) }
                toRemove.forEach { peers.remove(it) }
                emitPeers()
            }
        }
        nsdManager?.discoverServices(serviceType, NsdManager.PROTOCOL_DNS_SD, discoveryListener)
    }

    private fun stopNsd() {
        discoveryListener?.let { runCatching { nsdManager?.stopServiceDiscovery(it) } }
        discoveryListener = null
        registrationListener?.let { runCatching { nsdManager?.unregisterService(it) } }
        registrationListener = null
        multicastLock?.let { if (it.isHeld) runCatching { it.release() } }
        multicastLock = null
        peers.clear()
        emitPeers()
    }

    private fun emitPeers() {
        runOnUiThread {
            eventSink?.success(peers.values.toList())
        }
    }

    private fun getLocalIpv4Addresses(): Set<String> {
        val result = mutableSetOf<String>()
        val ifaces = NetworkInterface.getNetworkInterfaces() ?: return result
        for (iface in ifaces) {
            for (addr in iface.inetAddresses) {
                if (!addr.isLoopbackAddress && addr is Inet4Address) {
                    addr.hostAddress?.let { result.add(it) }
                }
            }
        }
        return result
    }

    override fun onDestroy() {
        stopNsd()
        super.onDestroy()
    }
}
