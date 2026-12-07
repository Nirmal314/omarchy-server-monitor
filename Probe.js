function validDestination(value) {
    return typeof value === "string" && value.length <= 253
        && /^[a-zA-Z0-9_][a-zA-Z0-9_.-]*@[a-zA-Z0-9_:][a-zA-Z0-9_.:%-]*$/.test(value)
}

function validPort(value) {
    return Number.isInteger(value) && value >= 1 && value <= 65535
}

function parse(output) {
    if (output.length > 512 || !output.startsWith("ok\n")) return null

    var metrics = {}
    var rows = output.trim().split("\n")
    for (var i = 1; i < rows.length; i++) {
        const hostname = /^hostname ([A-Za-z0-9_][A-Za-z0-9_.-]{0,252})$/.exec(rows[i])
        if (hostname) {
            metrics.hostname = hostname[1]
            continue
        }
        const storage = /^storage ([0-9]{1,15}) ([0-9]{1,15}) ([0-9]{1,15})$/.exec(rows[i])
        if (storage) {
            const used = Number(storage[1])
            const total = Number(storage[2])
            const available = Number(storage[3])
            if (total > 0 && used <= total && available <= total - used) {
                metrics.storage = { used, total, available }
            }
            continue
        }
        var match = /^(cpu|ram|uptime) ([0-9]{1,12})$/.exec(rows[i])
        if (!match) continue
        var value = Number(match[2])
        if (match[1] === "uptime" || value <= 100) metrics[match[1]] = value
    }
    return metrics
}

function appendSample(history, metrics, timestamp, windowMs) {
    const recent = history.filter(sample => sample.time <= timestamp && sample.time >= timestamp - windowMs)
    recent.push({
        time: timestamp,
        cpu: metrics && metrics.cpu !== undefined ? metrics.cpu : null,
        ram: metrics && metrics.ram !== undefined ? metrics.ram : null
    })
    return recent.slice(-180)
}
