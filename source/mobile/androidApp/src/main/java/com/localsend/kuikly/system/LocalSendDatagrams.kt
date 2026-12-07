package com.localsend.kuikly.system

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Handler
import android.os.Looper
import org.json.JSONObject
import java.net.DatagramPacket
import java.net.InetAddress
import java.net.MulticastSocket
import java.net.NetworkInterface
import java.net.Inet4Address
import java.net.InetSocketAddress
import java.util.concurrent.ExecutorService
import java.util.concurrent.RejectedExecutionException

/** UDP multicast transport only; shared owns discovery payload and peer policy. */
class LocalSendDatagrams(context: Context, private val executor: ExecutorService,
    private val event: (Map<String, Any?>) -> Unit) {
    private val wifi = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
    private val main = Handler(Looper.getMainLooper())
    private var lock: WifiManager.MulticastLock? = null
    @Volatile private var socket: MulticastSocket? = null
    private var group = ""
    private var port = 0
    private var interfaces = emptyList<NetworkInterface>()

    @Synchronized fun start(data: JSONObject): Map<String, Any?> {
        stop()
        group = data.optString("group")
        port = data.optInt("port")
        require(port in 1..65535)
        val address = InetAddress.getByName(group)
        require(address.isMulticastAddress)
        val next = MulticastSocket(null).apply {
            reuseAddress = true
            bind(InetSocketAddress(this@LocalSendDatagrams.port))
            timeToLive = 255
        }
        var joined = false
        interfaces = selectedInterfaces(data)
        interfaces.forEach { network ->
            if (runCatching { network.isUp && !network.isLoopback && network.supportsMulticast() }.getOrDefault(false)) {
                runCatching { next.joinGroup(InetSocketAddress(address, port), network); joined = true }
            }
        }
        if (!joined) {
            require(!hasFilters(data)) { "no_multicast_interface_matches_filters" }
            @Suppress("DEPRECATION")
            next.joinGroup(address)
        }
        socket = next
        lock = wifi?.createMulticastLock("NetAreaSendDiscovery")?.apply { setReferenceCounted(false); acquire() }
        executor.execute {
            val buffer = ByteArray(65507)
            while (socket === next && !next.isClosed) {
                try {
                    val packet = DatagramPacket(buffer, buffer.size)
                    next.receive(packet)
                    event(mapOf("type" to "discovered", "ip" to packet.address.hostAddress,
                        "message" to String(packet.data, packet.offset, packet.length, Charsets.UTF_8)))
                } catch (error: Exception) {
                    if (!next.isClosed) event(mapOf("type" to "transportError", "code" to "udp_error", "message" to error.message))
                }
            }
        }
        if (data.optString("message").isNotEmpty()) {
            scheduleAnnouncementRetries(data, next)
            announce(data)
        }
        return mapOf("ok" to true)
    }

    @Synchronized fun announce(data: JSONObject): Map<String, Any?> {
        val bytes = data.optString("message").toByteArray(Charsets.UTF_8)
        require(bytes.size <= 65507)
        val active = socket ?: throw IllegalStateException("udp_not_started")
        val address = InetAddress.getByName(data.optString("group", group))
        val destinationPort = data.optInt("port", port)
        if (interfaces.isEmpty()) active.send(DatagramPacket(bytes, bytes.size, address, destinationPort))
        else {
            var sent = false
            interfaces.forEach { network ->
                runCatching { active.networkInterface = network; active.send(DatagramPacket(bytes, bytes.size, address, destinationPort)); sent = true }
            }
            require(sent) { "multicast_send_failed" }
        }
        return mapOf("ok" to true)
    }

    private fun scheduleAnnouncementRetries(data: JSONObject, owner: MulticastSocket) {
        val delays = data.optJSONArray("retryDelaysMs") ?: return
        (0 until minOf(delays.length(), 3)).map { delays.optInt(it) }.distinct()
            .filter { it in 250..3000 }.forEach { delay ->
                main.postDelayed({
                    try {
                        executor.execute {
                            synchronized(this) {
                                if (socket === owner && !owner.isClosed) runCatching { announce(data) }
                            }
                        }
                    } catch (_: RejectedExecutionException) { }
                }, delay.toLong())
            }
    }

    @Synchronized fun stop() {
        socket?.close(); socket = null
        lock?.let { if (it.isHeld) it.release() }; lock = null
        interfaces = emptyList()
    }

    companion object {
        fun localIps(data: JSONObject? = null): List<String> = selectedInterfaces(data)
            .flatMap { it.inetAddresses.toList() }.filterIsInstance<Inet4Address>()
            .mapNotNull { it.hostAddress }.distinct()

        fun networkInterfaces(): List<Map<String, Any?>> = NetworkInterface.getNetworkInterfaces()?.toList().orEmpty().map { network ->
            mapOf("id" to network.name, "name" to network.displayName,
                "addresses" to network.inetAddresses.toList().mapNotNull { it.hostAddress },
                "up" to runCatching { network.isUp }.getOrDefault(false),
                "multicast" to runCatching { network.supportsMulticast() }.getOrDefault(false))
        }

        private fun values(data: JSONObject?, key: String): List<String> {
            val list = data?.optJSONArray(key) ?: return emptyList()
            return (0 until list.length()).map { list.optString(it) }.filter { it.isNotBlank() }
        }
        private fun hasFilters(data: JSONObject): Boolean = values(data, "interfaceWhitelist").isNotEmpty() || values(data, "interfaceBlacklist").isNotEmpty()
        private fun selectedInterfaces(data: JSONObject?): List<NetworkInterface> {
            val allow = values(data, "interfaceWhitelist")
            val deny = values(data, "interfaceBlacklist")
            return NetworkInterface.getNetworkInterfaces()?.toList().orEmpty().filter { network ->
                runCatching { network.isUp && !network.isLoopback }.getOrDefault(false) &&
                    (allow.isEmpty() || network.name in allow || network.displayName in allow) &&
                    network.name !in deny && network.displayName !in deny
            }
        }
    }
}
