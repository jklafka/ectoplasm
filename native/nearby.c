// Finds other copies of the player on the local network and moves bytes to and
// from them. Every call returns at once. The bytes are encrypted before they
// come here, in src/channel.blood. macOS and iOS find devices with their own
// Bonjour, and Linux with Avahi's library of the same shape, if it is there.
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#ifdef __APPLE__
#include <TargetConditionals.h>
#include <dns_sd.h>
static bool bonjour(void) { return true; }
#else
#include <dlfcn.h>
typedef struct _DNSServiceRef_t *DNSServiceRef;
typedef uint32_t DNSServiceFlags;
typedef int32_t DNSServiceErrorType;
typedef void (*DNSServiceBrowseReply)(DNSServiceRef, DNSServiceFlags, uint32_t, DNSServiceErrorType, const char *,
                                      const char *, const char *, void *);
typedef void (*DNSServiceResolveReply)(DNSServiceRef, DNSServiceFlags, uint32_t, DNSServiceErrorType, const char *,
                                       const char *, uint16_t, uint16_t, const unsigned char *, void *);
typedef void (*DNSServiceRegisterReply)(DNSServiceRef, DNSServiceFlags, DNSServiceErrorType, const char *, const char *,
                                        const char *, void *);
enum { kDNSServiceErr_NoError = 0, kDNSServiceFlagsAdd = 2 };
static DNSServiceErrorType (*DNSServiceBrowse)(DNSServiceRef *, DNSServiceFlags, uint32_t, const char *, const char *,
                                               DNSServiceBrowseReply, void *);
static DNSServiceErrorType (*DNSServiceResolve)(DNSServiceRef *, DNSServiceFlags, uint32_t, const char *, const char *,
                                                const char *, DNSServiceResolveReply, void *);
static DNSServiceErrorType (*DNSServiceRegister)(DNSServiceRef *, DNSServiceFlags, uint32_t, const char *, const char *,
                                                 const char *, const char *, uint16_t, uint16_t, const void *,
                                                 DNSServiceRegisterReply, void *);
static DNSServiceErrorType (*DNSServiceProcessResult)(DNSServiceRef);
static int (*DNSServiceRefSockFD)(DNSServiceRef);
static void (*DNSServiceRefDeallocate)(DNSServiceRef);

static bool bonjour(void) {
    static void *library;
    if (library) return true;
    setenv("AVAHI_COMPAT_NOWARN", "1", 0);
    library = dlopen("libdns_sd.so.1", RTLD_NOW);
    if (!library) return false;
#define FIND(name) if (!(*(void **)&name = dlsym(library, #name))) return library = NULL, false
    FIND(DNSServiceBrowse);
    FIND(DNSServiceResolve);
    FIND(DNSServiceRegister);
    FIND(DNSServiceProcessResult);
    FIND(DNSServiceRefSockFD);
    FIND(DNSServiceRefDeallocate);
    return true;
}
#endif

#define SERVICE "_ectoplasm._tcp"
enum { places = 16, nameSize = 64, addressSize = 128 };
#define CLOSED UINT64_MAX

typedef struct {
    bool used;
    char name[nameSize], addresses[addressSize]; // Separated by commas. Empty until known.
    uint16_t port;
    DNSServiceRef resolving;
} Found;

static int listener = -1;
static uint16_t ownPort;
static DNSServiceRef browsing, registered;
static char ownName[nameSize], ownAddresses[addressSize];
static Found found[places];

static void drop(DNSServiceRef *ref) {
    if (*ref) DNSServiceRefDeallocate(*ref);
    *ref = NULL;
}

static void forget(Found *place) {
    drop(&place->resolving);
    memset(place, 0, sizeof *place);
}

// Handle one service's news without waiting. Bounded, so a chatty network
// cannot hold up a frame.
static bool pump(DNSServiceRef ref) {
    for (int i = 0; ref && i < 8; ++i) {
        struct pollfd ready = {.fd = DNSServiceRefSockFD(ref), .events = POLLIN};
        if (poll(&ready, 1, 0) <= 0) return true;
        if (DNSServiceProcessResult(ref) != kDNSServiceErr_NoError) return false;
    }
    return true;
}

static void onResolve(DNSServiceRef ref, DNSServiceFlags flags, uint32_t interface, DNSServiceErrorType error,
                      const char *full, const char *host, uint16_t port, uint16_t length, const unsigned char *text,
                      void *context) {
    (void)ref, (void)flags, (void)interface, (void)full, (void)host;
    Found *place = context;
    if (error) return;
    // The text is a list of strings, each after its length.
    for (int at = 0; at < length && at + text[at] < length; at += text[at] + 1) {
        int size = text[at] - 2;
        if (size < 1 || size >= addressSize || memcmp(text + at + 1, "a=", 2)) continue;
        memcpy(place->addresses, text + at + 3, (size_t)size);
        place->addresses[size] = 0;
        place->port = ntohs(port);
    }
}

static void onBrowse(DNSServiceRef ref, DNSServiceFlags flags, uint32_t interface, DNSServiceErrorType error,
                     const char *name, const char *type, const char *domain, void *context) {
    (void)ref, (void)context;
    if (error || strlen(name) >= nameSize) return;
    Found *place = NULL, *empty = NULL;
    for (int i = 0; i < places; ++i) {
        if (found[i].used && !strcmp(found[i].name, name)) place = &found[i];
        if (!found[i].used && !empty) empty = &found[i];
    }
    if (!(flags & kDNSServiceFlagsAdd)) {
        // It may still be there on another interface. Then it comes up again.
        if (place) forget(place);
        return;
    }
    if (place || !empty) return;
    empty->used = true;
    strcpy(empty->name, name);
    if (DNSServiceResolve(&empty->resolving, 0, interface, name, type, domain, onResolve, empty)) forget(empty);
}

static void onRegister(DNSServiceRef ref, DNSServiceFlags flags, DNSServiceErrorType error, const char *name,
                       const char *type, const char *domain, void *context) {
    (void)ref, (void)flags, (void)name, (void)type, (void)domain, (void)context;
    if (error) fprintf(stderr, "This device cannot be found by others: %d\n", (int)error);
}

// This device's addresses on local networks. Loopback only when there is no other.
static void localAddresses(char *out) {
    struct ifaddrs *all = NULL;
    out[0] = 0;
    if (!getifaddrs(&all)) {
        for (struct ifaddrs *one = all; one; one = one->ifa_next) {
            if (!one->ifa_addr || one->ifa_addr->sa_family != AF_INET) continue;
            if (!(one->ifa_flags & IFF_UP) || one->ifa_flags & (IFF_LOOPBACK | IFF_POINTOPOINT)) continue;
            char text[INET_ADDRSTRLEN];
            inet_ntop(AF_INET, &((struct sockaddr_in *)one->ifa_addr)->sin_addr, text, sizeof text);
            if (strlen(out) + strlen(text) + 2 > addressSize) break;
            if (out[0]) strcat(out, ",");
            strcat(out, text);
        }
        freeifaddrs(all);
    }
    if (!out[0]) strcpy(out, "127.0.0.1");
}

static void announce(void) {
    drop(&registered);
    if (!ownName[0]) return;
    unsigned char text[addressSize + 3];
    size_t length = strlen(ownAddresses) + 2;
    text[0] = (unsigned char)length;
    memcpy(text + 1, "a=", 2);
    memcpy(text + 3, ownAddresses, length - 2);
    DNSServiceErrorType error = DNSServiceRegister(&registered, 0, 0, ownName, SERVICE, NULL, NULL, htons(ownPort),
                                                   (uint16_t)(length + 1), text, onRegister, NULL);
    if (error) onRegister(NULL, 0, error, NULL, NULL, NULL, NULL);
}

static void prepare(int fd) {
    int on = 1;
    fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
    fcntl(fd, F_SETFD, FD_CLOEXEC);
    setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &on, sizeof on);
#ifdef SO_NOSIGPIPE
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
#endif
}

void gba_window_net_stop(void) {
    for (int i = 0; i < places; ++i) forget(&found[i]);
    drop(&browsing);
    drop(&registered);
    ownName[0] = 0;
    if (listener >= 0) close(listener);
    listener = -1;
}

// Listen for other devices and look for them. Zero when that is impossible.
uint64_t gba_window_net_start(void) {
    if (listener >= 0) return 1;
    if (!bonjour()) {
        fputs("Other devices cannot be found. Install libavahi-compat-libdnssd1 and avahi-daemon.\n", stderr);
        return 0;
    }
    struct sockaddr_in any = {.sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_ANY)};
    socklen_t size = sizeof any;
    listener = socket(AF_INET, SOCK_STREAM, 0);
    if (listener < 0) return 0;
    prepare(listener);
    if (bind(listener, (struct sockaddr *)&any, sizeof any) || listen(listener, 4) ||
        getsockname(listener, (struct sockaddr *)&any, &size) ||
        DNSServiceBrowse(&browsing, 0, 0, SERVICE, NULL, onBrowse, NULL)) {
        gba_window_net_stop();
        return 0;
    }
    ownPort = ntohs(any.sin_port);
    return 1;
}

// The name that others find this device by.
void gba_window_net_name(const uint8_t *name, size_t length) {
    if (listener < 0 || length >= nameSize) return;
    if (strlen(ownName) == length && !memcmp(ownName, name, length)) return;
    memcpy(ownName, name, length);
    ownName[length] = 0;
    localAddresses(ownAddresses);
    announce();
}

// Take in news, then list devices as lines of a name, an address and a port.
uint64_t gba_window_net_found(uint8_t *out, size_t capacity) {
    if (listener < 0) return 0;
    char now[addressSize];
    localAddresses(now);
    if (ownName[0] && strcmp(now, ownAddresses)) {
        strcpy(ownAddresses, now); // The device joined another network.
        announce();
    }
    if (!pump(browsing)) {
        gba_window_net_stop();
        return 0;
    }
    if (!pump(registered)) drop(&registered);
    size_t length = 0;
    for (int i = 0; i < places; ++i) {
        if (!found[i].used) continue;
        if (!pump(found[i].resolving)) {
            forget(&found[i]);
            continue;
        }
        if (!strcmp(found[i].name, ownName)) continue;
        char list[addressSize], *rest = list;
        strcpy(list, found[i].addresses);
        for (char *one; (one = strsep(&rest, ","));) {
            if (!one[0]) continue;
            char line[nameSize + addressSize + 16];
            int size = snprintf(line, sizeof line, "%s %s %u\n", found[i].name, one, found[i].port);
            if (length + (size_t)size > capacity) return length;
            memcpy(out + length, line, (size_t)size);
            length += (size_t)size;
        }
    }
    return length;
}

// A connection is its descriptor plus one, so that zero means none.
uint64_t gba_window_net_accept(void) {
    int fd = listener < 0 ? -1 : accept(listener, NULL, NULL);
    if (fd < 0) return 0;
    prepare(fd);
    return (uint64_t)fd + 1;
}

// Others say where they are, so only believe addresses of local networks.
static bool local(uint32_t a) {
    return a >> 24 == 10 || a >> 20 == 0xac1 || a >> 16 == 0xc0a8 || a >> 16 == 0xa9fe || a >> 24 == 127 ||
           a >> 22 == 0x191;
}

uint64_t gba_window_net_connect(const uint8_t *address, size_t length, uint64_t port) {
    char text[INET_ADDRSTRLEN];
    struct sockaddr_in to = {.sin_family = AF_INET, .sin_port = htons((uint16_t)port)};
    if (length >= sizeof text) return 0;
    memcpy(text, address, length);
    text[length] = 0;
    if (inet_pton(AF_INET, text, &to.sin_addr) != 1 || !local(ntohl(to.sin_addr.s_addr))) return 0;
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return 0;
    prepare(fd);
    if (connect(fd, (struct sockaddr *)&to, sizeof to) && errno != EINPROGRESS) {
        close(fd);
        return 0;
    }
    return (uint64_t)fd + 1;
}

static bool later(void) { return errno == EAGAIN || errno == EWOULDBLOCK || errno == ENOTCONN || errno == EINTR; }

// How many bytes moved. Zero means try again later, and all ones that it ended.
uint64_t gba_window_net_receive(uint64_t connection, uint8_t *out, size_t capacity) {
    ssize_t count = recv((int)connection - 1, out, capacity, 0);
    if (count > 0) return (uint64_t)count;
    return count < 0 && later() ? 0 : CLOSED;
}

uint64_t gba_window_net_send(uint64_t connection, const uint8_t *bytes, size_t length) {
#ifdef MSG_NOSIGNAL
    ssize_t count = send((int)connection - 1, bytes, length, MSG_NOSIGNAL);
#else
    ssize_t count = send((int)connection - 1, bytes, length, 0);
#endif
    if (count >= 0) return (uint64_t)count;
    return later() ? 0 : CLOSED;
}

void gba_window_net_close(uint64_t connection) { close((int)connection - 1); }

// What to call this device. The phone's app has its own.
#if !defined(__APPLE__) || !TARGET_OS_IPHONE
uint64_t gba_window_device(uint8_t *out, size_t capacity) {
    char name[256] = "";
    gethostname(name, sizeof name - 1);
    char *end = strstr(name, ".local");
    size_t length = end ? (size_t)(end - name) : strlen(name);
    if (length > capacity) length = capacity;
    memcpy(out, name, length);
    return length;
}
#endif
