.pragma library

// What the automation service is doing, from the control helper's status.
// "unknown" is a query that got no answer: never shown as a stopped service.
function of(status) {
    const service = status?.service;
    if (!service || service.known === false)
        return "unknown";
    if (service.active)
        return "running";
    return status?.config?.enabled ? "stopped" : "off";
}
