#include "LocalSendDiscovery.h"
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <fcntl.h>
#include <cerrno>
#include <cstdio>
#include <unistd.h>
#include <atomic>
#include <map>
#include <memory>
#include <string>
#include <thread>
#include <vector>
#include <algorithm>

namespace {
struct Interface { std::string name; std::vector<std::string> addresses; bool up = false, multicast = false; };
bool IsCellularOrCompatibilityInterface(const std::string &name) {
    // HarmonyOS exposes private compatibility links alongside the actual WLAN and cellular links.
    for (const char *prefix : {"rmnet", "v4-rmnet", "ccmni", "ancormnet", "ancowlan"}) {
        if (name.rfind(prefix, 0) == 0) return true;
    }
    return false;
}
std::vector<Interface> Interfaces() {
    std::map<std::string, Interface> found; ifaddrs *addresses = nullptr;
    if (getifaddrs(&addresses) != 0) return {};
    for (auto *entry = addresses; entry; entry = entry->ifa_next) {
        if (!entry->ifa_addr || entry->ifa_addr->sa_family != AF_INET || (entry->ifa_flags & IFF_LOOPBACK)) continue;
        const std::string name = entry->ifa_name;
        if (IsCellularOrCompatibilityInterface(name)) continue;
        auto &item = found[name]; item.name = name;
        item.up = (entry->ifa_flags & IFF_UP) != 0; item.multicast = (entry->ifa_flags & IFF_MULTICAST) != 0;
        char buffer[INET_ADDRSTRLEN]{}; inet_ntop(AF_INET, &reinterpret_cast<sockaddr_in *>(entry->ifa_addr)->sin_addr, buffer, sizeof(buffer));
        item.addresses.emplace_back(buffer);
    }
    freeifaddrs(addresses); std::vector<Interface> result; for (auto &entry : found) result.push_back(entry.second); return result;
}
std::string String(napi_env env, napi_value value) {
    size_t length = 0; napi_get_value_string_utf8(env, value, nullptr, 0, &length); std::string text(length + 1, '\0');
    napi_get_value_string_utf8(env, value, text.data(), text.size(), &length); text.resize(length); return text;
}
void SetString(napi_env env, napi_value object, const char *key, const std::string &text) {
    napi_value value; napi_create_string_utf8(env, text.c_str(), text.size(), &value); napi_set_named_property(env, object, key, value);
}
std::vector<std::string> Array(napi_env env, napi_value value) {
    uint32_t count = 0; napi_get_array_length(env, value, &count); std::vector<std::string> result;
    for (uint32_t index = 0; index < count; ++index) { napi_value item; napi_get_element(env, value, index, &item); result.push_back(String(env, item)); } return result;
}
struct Datagram { std::string ip, message; };
void Dispatch(napi_env env, napi_value callback, void *, void *raw) {
    std::unique_ptr<Datagram> value(static_cast<Datagram *>(raw)); if (!env || !callback) return;
    napi_value object, receiver, result; napi_create_object(env, &object);
    SetString(env, object, "ip", value->ip); SetString(env, object, "message", value->message);
    napi_get_undefined(env, &receiver); napi_call_function(env, receiver, callback, 1, &object, &result);
}
struct Discovery : std::enable_shared_from_this<Discovery> {
    int fd = -1; std::atomic<bool> running{true};
    std::vector<in_addr> interfaces; napi_threadsafe_function callback = nullptr;
    ~Discovery() { Stop(); }
    void Stop() { if (running.exchange(false) && fd >= 0) { shutdown(fd, SHUT_RDWR); close(fd); } }
    bool Start(int port, const std::string &group, const std::vector<std::string> &allow, const std::vector<std::string> &deny) {
        fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP); if (fd < 0) return false;
        int yes = 1; setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
        timeval timeout{1, 0}; setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
        sockaddr_in address{}; address.sin_family = AF_INET; address.sin_port = htons(port); address.sin_addr.s_addr = INADDR_ANY;
        if (bind(fd, reinterpret_cast<sockaddr *>(&address), sizeof(address)) != 0) return false;
        for (const auto &interface : Interfaces()) {
            if (!interface.up || !interface.multicast) continue;
            for (const auto &ip : interface.addresses) {
                auto matches = [&](const std::vector<std::string> &items) {
                    return std::find(items.begin(), items.end(), interface.name) != items.end() || std::find(items.begin(), items.end(), ip) != items.end();
                };
                if ((!allow.empty() && !matches(allow)) || matches(deny)) continue;
                ip_mreq membership{}; if (inet_pton(AF_INET, group.c_str(), &membership.imr_multiaddr) != 1) return false;
                inet_pton(AF_INET, ip.c_str(), &membership.imr_interface);
                if (setsockopt(fd, IPPROTO_IP, IP_ADD_MEMBERSHIP, &membership, sizeof(membership)) == 0) interfaces.push_back(membership.imr_interface);
            }
        }
        return !interfaces.empty();
    }
    void Receive() {
        std::vector<char> buffer(65536);
        while (running) {
            sockaddr_in address{}; socklen_t length = sizeof(address);
            const auto count = recvfrom(fd, buffer.data(), buffer.size(), 0, reinterpret_cast<sockaddr *>(&address), &length);
            if (count <= 0 || !running) continue;
            char ip[INET_ADDRSTRLEN]{}; inet_ntop(AF_INET, &address.sin_addr, ip, sizeof(ip));
            auto *event = new Datagram{ip, std::string(buffer.data(), count)};
            if (napi_call_threadsafe_function(callback, event, napi_tsfn_nonblocking) != napi_ok) delete event;
        }
        napi_release_threadsafe_function(callback, napi_tsfn_release);
    }
    bool Announce(int port, const std::string &group, const std::string &message) {
        sockaddr_in address{}; address.sin_family = AF_INET; address.sin_port = htons(port);
        if (inet_pton(AF_INET, group.c_str(), &address.sin_addr) != 1) return false;
        bool sent = false;
        for (const auto &interface : interfaces) {
            if (setsockopt(fd, IPPROTO_IP, IP_MULTICAST_IF, &interface, sizeof(interface)) != 0) continue;
            if (sendto(fd, message.data(), message.size(), 0, reinterpret_cast<sockaddr *>(&address), sizeof(address)) == static_cast<ssize_t>(message.size())) sent = true;
        }
        return sent;
    }
};
std::shared_ptr<Discovery> discovery;
napi_value GetInterfaces(napi_env env, napi_callback_info) {
    const auto interfaces = Interfaces(); napi_value array; napi_create_array_with_length(env, interfaces.size(), &array);
    for (size_t index = 0; index < interfaces.size(); ++index) {
        const auto &interface = interfaces[index]; napi_value item, addresses, up, multicast; napi_create_object(env, &item);
        SetString(env, item, "id", interface.name); SetString(env, item, "name", interface.name);
        napi_get_boolean(env, interface.up, &up); napi_set_named_property(env, item, "up", up);
        napi_get_boolean(env, interface.multicast, &multicast); napi_set_named_property(env, item, "multicast", multicast);
        napi_create_array_with_length(env, interface.addresses.size(), &addresses);
        for (size_t offset = 0; offset < interface.addresses.size(); ++offset) {
            napi_value value; napi_create_string_utf8(env, interface.addresses[offset].c_str(), NAPI_AUTO_LENGTH, &value); napi_set_element(env, addresses, offset, value);
        }
        napi_set_named_property(env, item, "addresses", addresses); napi_set_element(env, array, index, item);
    }
    return array;
}
napi_value Start(napi_env env, napi_callback_info info) {
    size_t argc = 5; napi_value args[5]; napi_get_cb_info(env, info, &argc, args, nullptr, nullptr); uint32_t port = 0;
    if (argc != 5 || napi_get_value_uint32(env, args[1], &port) != napi_ok || port < 1 || port > 65535) {
        napi_throw_type_error(env, nullptr, "invalid_discovery_request"); return nullptr;
    }
    if (discovery) discovery->Stop(); auto instance = std::make_shared<Discovery>();
    if (!instance->Start(port, String(env, args[0]), Array(env, args[2]), Array(env, args[3]))) {
        napi_throw_error(env, nullptr, "multicast_interface_unavailable"); return nullptr;
    }
    napi_value name; napi_create_string_utf8(env, "LocalSendDiscovery", NAPI_AUTO_LENGTH, &name);
    if (napi_create_threadsafe_function(env, args[4], nullptr, name, 32, 1, nullptr, nullptr, nullptr, Dispatch, &instance->callback) != napi_ok) {
        napi_throw_error(env, nullptr, "multicast_callback_unavailable"); return nullptr;
    }
    napi_unref_threadsafe_function(env, instance->callback); discovery = instance; std::thread([instance] { instance->Receive(); }).detach();
    napi_value value; napi_get_undefined(env, &value); return value;
}
napi_value Announce(napi_env env, napi_callback_info info) {
    size_t argc = 3; napi_value args[3]; napi_get_cb_info(env, info, &argc, args, nullptr, nullptr); uint32_t port = 0;
    napi_get_value_uint32(env, args[1], &port);
    if (argc != 3 || !discovery || !discovery->Announce(port, String(env, args[0]), String(env, args[2]))) {
        napi_throw_error(env, nullptr, "multicast_send_failed"); return nullptr;
    }
    napi_value value; napi_get_undefined(env, &value); return value;
}
napi_value Stop(napi_env env, napi_callback_info) {
    if (discovery) { discovery->Stop(); discovery.reset(); }
    napi_value value; napi_get_undefined(env, &value); return value;
}
napi_value ApplyTimes(napi_env env, napi_callback_info info) {
    size_t argc = 3; napi_value args[3]; napi_get_cb_info(env, info, &argc, args, nullptr, nullptr); double modified = 0, accessed = 0;
    if (argc != 3 || napi_get_value_double(env, args[1], &modified) != napi_ok || napi_get_value_double(env, args[2], &accessed) != napi_ok) {
        napi_throw_type_error(env, nullptr, "invalid_timestamp"); return nullptr;
    }
    timeval times[2]{{static_cast<time_t>(accessed / 1000), static_cast<suseconds_t>(static_cast<int64_t>(accessed) % 1000 * 1000)},
                     {static_cast<time_t>(modified / 1000), static_cast<suseconds_t>(static_cast<int64_t>(modified) % 1000 * 1000)}};
    if (utimes(String(env, args[0]).c_str(), times) != 0) { napi_throw_error(env, nullptr, "set_timestamp_failed"); return nullptr; }
    napi_value value; napi_get_undefined(env, &value); return value;
}
napi_value ProtectFile(napi_env env, napi_callback_info info) {
    size_t argc = 1; napi_value arg; napi_get_cb_info(env, info, &argc, &arg, nullptr, nullptr);
    if (argc != 1 || chmod(String(env, arg).c_str(), 0600) != 0) { napi_throw_error(env, nullptr, "protect_file_failed"); return nullptr; }
    napi_value value; napi_get_undefined(env, &value); return value;
}
napi_value ReserveFile(napi_env env, napi_callback_info info) {
    size_t argc = 1; napi_value arg; napi_get_cb_info(env, info, &argc, &arg, nullptr, nullptr);
    if (argc != 1) { napi_throw_type_error(env, nullptr, "invalid_reservation"); return nullptr; }
    const int file = open(String(env, arg).c_str(), O_CREAT | O_EXCL | O_WRONLY, 0600);
    if (file < 0) { napi_throw_error(env, nullptr, "file_reservation_failed"); return nullptr; }
    close(file); napi_value value; napi_get_undefined(env, &value); return value;
}
int PublishNoReplace(const std::string &source, const std::string &target) {
#ifdef SYS_renameat2
    constexpr unsigned noReplace = 1;
    const int renamed = static_cast<int>(syscall(SYS_renameat2, AT_FDCWD, source.c_str(), AT_FDCWD, target.c_str(), noReplace));
    if (renamed == 0 || (errno != ENOSYS && errno != EINVAL && errno != EOPNOTSUPP)) return renamed;
#endif
    // Creating a hard link is also atomic and fails if another writer already owns the name.
    if (link(source.c_str(), target.c_str()) != 0) return -1;
    unlink(source.c_str());
    return 0;
}
napi_value PublishFile(napi_env env, napi_callback_info info) {
    size_t argc = 4; napi_value args[4]; napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    bool avoid = true, strict = false;
    if (argc < 3 || napi_get_value_bool(env, args[2], &avoid) != napi_ok ||
        (argc == 4 && napi_get_value_bool(env, args[3], &strict) != napi_ok)) {
        napi_throw_type_error(env, nullptr, "invalid_publish"); return nullptr;
    }
    const auto source = String(env, args[0]), target = String(env, args[1]); std::string candidate = target;
    bool reserved = false, published = false;
    if (avoid || strict) {
        const auto slash = target.find_last_of('/'), dot = target.find_last_of('.');
        const bool extension = dot != std::string::npos && (slash == std::string::npos || dot > slash + 1);
        for (int index = 0; index < 10000; ++index) {
            candidate = index == 0 ? target : (extension ? target.substr(0, dot) : target) + " (" + std::to_string(index) + ")" + (extension ? target.substr(dot) : "");
            if (strict) {
                if (PublishNoReplace(source, candidate) == 0) { published = true; break; }
                if (errno != EEXIST) break;
                continue;
            }
            const int file = open(candidate.c_str(), O_CREAT | O_EXCL | O_WRONLY, 0600);
            if (file >= 0) { close(file); reserved = true; break; }
            if (errno != EEXIST) break;
        }
        if (!reserved && !published) { napi_throw_error(env, nullptr, "target_reservation_failed"); return nullptr; }
    }
    if (!published && rename(source.c_str(), candidate.c_str()) != 0) {
        if (reserved) unlink(candidate.c_str()); napi_throw_error(env, nullptr, "atomic_publish_failed"); return nullptr;
    }
    napi_value result; napi_create_string_utf8(env, candidate.c_str(), candidate.size(), &result); return result;
}
} // namespace
void RegisterLocalSendDiscovery(napi_env env, napi_value exports) {
    napi_property_descriptor properties[] = {
        {"getNativeNetworkInterfaces", nullptr, GetInterfaces, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"startNativeDiscovery", nullptr, Start, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"announceNativeDiscovery", nullptr, Announce, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"stopNativeDiscovery", nullptr, Stop, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"applyNativeTimes", nullptr, ApplyTimes, nullptr, nullptr, nullptr, napi_default, nullptr}
        ,{"protectNativeFile", nullptr, ProtectFile, nullptr, nullptr, nullptr, napi_default, nullptr}
        ,{"publishNativeFile", nullptr, PublishFile, nullptr, nullptr, nullptr, napi_default, nullptr}
        ,{"reserveNativeFile", nullptr, ReserveFile, nullptr, nullptr, nullptr, napi_default, nullptr}
    };
    napi_define_properties(env, exports, sizeof(properties) / sizeof(properties[0]), properties);
}
