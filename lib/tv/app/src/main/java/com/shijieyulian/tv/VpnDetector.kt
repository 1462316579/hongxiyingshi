package com.shijieyulian.tv

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import java.net.NetworkInterface

object VpnDetector {
    private val patterns = listOf(
        "tun", "tap", "ppp", "pptp", "l2tp", "ipsec", "vpn",
        "wireguard", "wg", "utun", "tailscale", "zerotier",
        "nordlynx", "proton", "clash", "v2ray", "sing-box",
        "singbox", "openvpn", "warp", "shadowrocket", "psiphon"
    )

    fun isVpnActive(context: Context): Boolean {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                if (cm != null) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        val net = cm.activeNetwork
                        val caps = if (net != null) cm.getNetworkCapabilities(net) else null
                        if (caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) return true
                    } else {
                        @Suppress("DEPRECATION")
                        val nets = cm.allNetworks
                        for (n in nets) {
                            val caps = cm.getNetworkCapabilities(n) ?: continue
                            if (caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) return true
                        }
                    }
                }
            }
        } catch (_: Throwable) {}

        try {
            val ifaces = NetworkInterface.getNetworkInterfaces() ?: return false
            for (iface in java.util.Collections.list(ifaces)) {
                val name = (iface.name ?: "").lowercase()
                if (!iface.isUp) continue
                val addrs = iface.interfaceAddresses
                if (addrs.isNullOrEmpty()) continue
                if (name.startsWith("br-") || name.startsWith("docker") || name.startsWith("veth") ||
                    name.startsWith("virbr") || name.startsWith("vboxnet") || name.startsWith("vmnet")) continue
                for (p in patterns) {
                    if (name.contains(p)) return true
                }
            }
        } catch (_: Throwable) {}
        return false
    }
}
