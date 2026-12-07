import wearengine from '@system.wearengine';

let activeListener = null;
let subscribed = false;
let subscribing = false;
let pendingChunks = {};
const CHUNK_TTL_MS = 30000;

function pruneChunks(now) {
    const keys = Object.keys(pendingChunks);
    for (let index = 0; index < keys.length; index++) {
        const key = keys[index];
        if (!pendingChunks[key] || now - pendingChunks[key].at > CHUNK_TTL_MS) {
            delete pendingChunks[key];
        }
    }
}

export function reassembleMessage(raw) {
    if (typeof raw !== 'string' || raw.indexOf('"chunk"') < 0) {
        return raw;
    }
    let parsed = null;
    try {
        parsed = JSON.parse(raw);
    } catch (_) {
        return raw;
    }
    if (!parsed || typeof parsed !== 'object' || parsed.type !== 'chunk') {
        return raw;
    }
    const id = typeof parsed.id === 'string' ? parsed.id : '';
    const index = typeof parsed.i === 'number' ? parsed.i : -1;
    const total = typeof parsed.n === 'number' ? parsed.n : 0;
    const chunk = typeof parsed.d === 'string' ? parsed.d : null;
    if (!id || total <= 0 || total > 32 || index < 0 || index >= total || chunk === null) {
        return null;
    }
    const now = Date.now();
    pruneChunks(now);
    let entry = pendingChunks[id];
    if (!entry || entry.total !== total) {
        entry = { total: total, parts: {}, count: 0, at: now };
        pendingChunks[id] = entry;
    }
    entry.at = now;
    if (entry.parts[index] === undefined) {
        entry.count++;
    }
    entry.parts[index] = chunk;
    if (entry.count < total) {
        return null;
    }
    let full = '';
    for (let idx = 0; idx < total; idx++) {
        if (entry.parts[idx] === undefined) {
            return null;
        }
        full += entry.parts[idx];
    }
    delete pendingChunks[id];
    return full;
}

export function validFingerprint(value) {
    if (typeof value !== 'string' || value.length !== 64) {
        return false;
    }
    for (let index = 0; index < value.length; index++) {
        const code = value.charCodeAt(index);
        const digit = code >= 48 && code <= 57;
        const upper = code >= 65 && code <= 70;
        const lower = code >= 97 && code <= 102;
        if (!digit && !upper && !lower) {
            return false;
        }
    }
    return true;
}

export function P2pClient() {}

P2pClient.prototype.setPeerPkgName = function (bundle) {
    this.peerPkgName = bundle;
    wearengine.setPackageName({ appName: bundle });
};

P2pClient.prototype.setPeerFingerPrint = function (fingerprint) {
    this.peerFingerPrint = fingerprint;
    wearengine.setFingerprint({ appName: this.peerPkgName, appCert: fingerprint });
};

P2pClient.prototype.registerReceiver = function (receiver) {
    activeListener = receiver;
    if (subscribed) {
        if (receiver && typeof receiver.onSuccess === 'function') {
            receiver.onSuccess();
        }
        return;
    }
    if (subscribing) {
        return;
    }
    subscribing = true;
    wearengine.subscribeMsg({
        success: function (data) {
            if (!data || data.isRegister) {
                subscribing = false;
                subscribed = true;
                if (activeListener && typeof activeListener.onSuccess === 'function') {
                    activeListener.onSuccess();
                }
            } else if (data.isFileType) {
                if (activeListener && typeof activeListener.onReceiveMessage === 'function') {
                    activeListener.onReceiveMessage({ isFileType: true, name: data.file });
                }
            } else {
                const message = reassembleMessage(data.message);
                if (message !== null && activeListener && typeof activeListener.onReceiveMessage === 'function') {
                    activeListener.onReceiveMessage(message);
                }
            }
        },
        fail: function () {
            subscribing = false;
            subscribed = false;
            if (activeListener && typeof activeListener.onFailure === 'function') {
                activeListener.onFailure();
            }
        }
    });
};

P2pClient.prototype.unregisterReceiver = function (listener) {
    if (activeListener === listener) {
        activeListener = null;
    }
    if (listener && typeof listener.onSuccess === 'function') {
        listener.onSuccess();
    }
};

P2pClient.prototype.send = function (message, callback) {
    wearengine.sendMsg({
        deviceId: 'remote',
        bundleName: this.peerPkgName,
        abilityName: '',
        message: message.getData(),
        success: function () {
            if (callback && typeof callback.onSuccess === 'function') {
                callback.onSuccess();
            }
            if (callback && typeof callback.onSendResult === 'function') {
                callback.onSendResult({ code: 207, data: 'ERROR_CODE_COMM_SUCCESS' });
            }
        },
        fail: function (data, code) {
            if (callback && typeof callback.onSendResult === 'function') {
                callback.onSendResult({
                    code: typeof code === 'number' ? code : 206,
                    data: data
                });
            }
        }
    });
};

export function Builder() {}

Builder.prototype.setDescription = function (description) {
    this.messageInfo = description;
};

export function Message() {}

Message.prototype.getData = function () {
    return this.builder.messageInfo;
};
