/*
 * Keep nodes that Mihomo v1.14.5 can validate on this ARMv5 build.
 *
 * The bundled SubConverter exposes its internal node through ProxyInfo on
 * older builds and may expose fields directly on newer builds. Unknown or
 * malformed node metadata is deliberately retained so the authoritative
 * Mihomo pre-import test can reject it without silently deleting a node.
 *
 * Bundled v0.9.7 QuickJS passes filter() directly to std::remove_if:
 * true removes a node and false keeps it, despite the opposite README text.
 */
function filter(node) {
    var info = node;
    var type = "";

    try {
        if (node && node.ProxyInfo) {
            info = JSON.parse(node.ProxyInfo);
        }
    } catch (error) {
        return false;
    }

    if (info && typeof info.Type !== "undefined") {
        type = String(info.Type);
    } else if (info && typeof info.type !== "undefined") {
        type = String(info.type);
    } else if (info && typeof info.Protocol !== "undefined") {
        type = String(info.Protocol);
    } else if (info && typeof info.protocol !== "undefined") {
        type = String(info.protocol);
    } else if (node && typeof node.Type !== "undefined") {
        type = String(node.Type);
    } else if (node && typeof node.type !== "undefined") {
        type = String(node.type);
    }

    type = type.toUpperCase().replace(/[-_ ]/g, "");

    /* Bundled SubConverter v0.9.7: VLESS=10, Hysteria2=12, TUIC=13. */
    if (type === "12" || type === "13") {
        return true;
    }
    if (type === "HYSTERIA2" || type === "HY2" || type === "TUIC") {
        return true;
    }
    return false;
}
