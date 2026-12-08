import router from '@ohos.router';
import storage from '@system.storage';
import { P2pClient, Message, Builder, validFingerprint } from '../wear-lite.js';

const BUNDLE_KEY = 'university_phone_bundle';
const FINGERPRINT_KEY = 'university_phone_fingerprint';
const SNAPSHOT_KEY = 'university_watch_snapshot';
const DEFAULT_BUNDLE = 'com.example.universityreminder.merged';

const WAIT_TIMEOUT_MS = 15000;

function pad(value) {
    return value < 10 ? '0' + value : '' + value;
}

function text(value) {
    return typeof value === 'string' ? value : '';
}

function isSameDay(timestamp, nowDate) {
    if (typeof timestamp !== 'number' || !isFinite(timestamp)) {
        return false;
    }
    const target = new Date(timestamp);
    return target.getFullYear() === nowDate.getFullYear() &&
        target.getMonth() === nowDate.getMonth() &&
        target.getDate() === nowDate.getDate();
}

function parseClockMinutes(clock) {
    if (typeof clock !== 'string') {
        return -1;
    }
    const parts = clock.split(':');
    if (parts.length !== 2) {
        return -1;
    }
    const hour = parseInt(parts[0], 10);
    const minute = parseInt(parts[1], 10);
    if (isNaN(hour) || isNaN(minute) || hour < 0 || hour > 23 || minute < 0 || minute > 59) {
        return -1;
    }
    return hour * 60 + minute;
}

export default {
    data: {
        dateText: '',
        classes: [],
        nextCourse: { name: '', location: '', start: '', end: '' },
        hasClasses: false,
        todoCount: 0,
        status: '正在读取连接配置…',
        syncTime: '',
        sending: false
    },

    onInit() {
        this.phoneBundle = DEFAULT_BUNDLE;
        this.p2p = null;
        this.registered = false;
        this.receiver = null;
        this.waitTimer = null;
        this.hasLiveSnapshot = false;
        this.updateDate();
        this.loadSnapshot();
        this.loadPeer();
    },

    onShow() {
        this.updateDate();
    },

    onDestroy() {
        this.clearWaitTimer();
        if (this.p2p && this.registered && this.receiver) {
            this.p2p.unregisterReceiver(this.receiver);
        }
        this.receiver = null;
        this.registered = false;
    },

    clearWaitTimer() {
        if (this.waitTimer) {
            clearTimeout(this.waitTimer);
            this.waitTimer = null;
        }
    },

    startWaitTimer() {
        const self = this;
        this.clearWaitTimer();
        this.waitTimer = setTimeout(function () {
            self.waitTimer = null;
            self.sending = false;
            self.status = '手机端未响应，请打开手机端应用';
        }, WAIT_TIMEOUT_MS);
    },

    updateDate() {
        const now = new Date();
        const weekdays = ['日', '一', '二', '三', '四', '五', '六'];
        this.dateText = (now.getMonth() + 1) + '月' + now.getDate() + '日 周' + weekdays[now.getDay()];
    },

    openTodos() {
        router.replaceUrl({ uri: 'pages/todos/todos' });
    },

    openSettings() {
        router.replaceUrl({ uri: 'pages/settings/settings' });
    },

    loadPeer() {
        const self = this;
        storage.get({
            key: BUNDLE_KEY,
            default: DEFAULT_BUNDLE,
            success: function (bundle) {
                self.phoneBundle = bundle || DEFAULT_BUNDLE;
                storage.get({
                    key: FINGERPRINT_KEY,
                    default: '',
                    success: function (fingerprint) {
                        self.phoneFingerprint = fingerprint || '';
                        self.configurePeer();
                    },
                    fail: function () {
                        self.status = '读取连接配置失败';
                    }
                });
            },
            fail: function () {
                self.status = '读取连接配置失败';
            }
        });
    },

    configurePeer() {
        if (!validFingerprint(this.phoneFingerprint)) {
            this.status = '请在“连接”页填写手机证书指纹';
            return;
        }
        const self = this;
        try {
            this.p2p = new P2pClient();
            this.p2p.setPeerPkgName(this.phoneBundle);
            this.p2p.setPeerFingerPrint(this.phoneFingerprint.toUpperCase());
            this.receiver = {
                onSuccess: function () {
                    self.registered = true;
                    self.refresh();
                },
                onFailure: function () {
                    self.registered = false;
                    self.status = '接收器注册失败，请检查运动健康连接';
                },
                onReceiveMessage: function (data) {
                    self.receiveSnapshot(data);
                }
            };
            this.p2p.registerReceiver(this.receiver);
        } catch (error) {
            this.status = '当前设备无法启用 Wear Engine';
        }
    },

    refresh() {
        if (this.sending) {
            return;
        }
        if (!this.registered || !this.p2p) {
            this.status = '请先在“连接”页保存配置';
            return;
        }
        this.sendRequest({ v: 1, type: 'refresh' });
    },

    sendRequest(request) {
        const self = this;
        this.sending = true;
        this.status = '正在从手机同步…';
        this.startWaitTimer();
        try {
            const builder = new Builder();
            builder.setDescription(JSON.stringify(request));
            const message = new Message();
            message.builder = builder;
            this.p2p.send(message, {
                onSuccess: function () {},
                onFailure: function () {
                    self.clearWaitTimer();
                    self.sending = false;
                    self.status = '发送失败，请检查手机连接';
                },
                onSendResult: function (result) {
                    if (result.code !== 207) {
                        self.clearWaitTimer();
                        self.sending = false;
                        self.status = result.code === 204 ? '手机端未安装或未连接' : '同步失败（' + result.code + '）';
                    }
                }
            });
        } catch (error) {
            this.clearWaitTimer();
            this.sending = false;
            this.status = '消息发送失败，请稍后重试';
        }
    },

    receiveSnapshot(data) {
        if (data && data.isFileType) {
            return;
        }
        const raw = typeof data === 'string' ? data : (data && typeof data.data === 'string' ? data.data : '');
        try {
            const snapshot = JSON.parse(raw);
            if (snapshot.v !== 1 || snapshot.type !== 'snapshot') {
                return;
            }
            this.clearWaitTimer();
            this.hasLiveSnapshot = true;
            const sameDay = this.applySnapshot(snapshot);
            storage.set({ key: SNAPSHOT_KEY, value: raw });
            this.sending = false;
            this.status = sameDay ? '同步完成' : '非今日缓存，请同步最新内容';
        } catch (error) {
            this.clearWaitTimer();
            this.sending = false;
            this.status = '手机数据格式无效';
        }
    },

    applySnapshot(snapshot) {
        const now = new Date();
        const sameDay = isSameDay(snapshot.at, now);
        const nowMinutes = now.getHours() * 60 + now.getMinutes();
        let upcoming = [];
        if (sameDay) {
            upcoming = (snapshot.classes || []).slice(0, 4).map(function (item) {
                return {
                    name: text(item.name) || '未命名课程',
                    location: text(item.location),
                    start: text(item.start),
                    end: text(item.end)
                };
            }).filter(function (item) {
                const endMinutes = parseClockMinutes(item.end);
                return endMinutes < 0 || endMinutes > nowMinutes;
            });
        }
        this.classes = upcoming;
        this.todoCount = typeof snapshot.totalTodos === 'number'
            ? snapshot.totalTodos
            : (snapshot.todos || []).length;
        this.hasClasses = this.classes.length > 0;
        this.nextCourse = this.hasClasses ? this.classes[0] : { name: '', location: '', start: '', end: '' };
        const synced = new Date(typeof snapshot.at === 'number' ? snapshot.at : Date.now());
        this.syncTime = (sameDay ? '更新于 ' : '非今日缓存 ') +
            pad(synced.getHours()) + ':' + pad(synced.getMinutes());
        return sameDay;
    },

    loadSnapshot() {
        const self = this;
        storage.get({
            key: SNAPSHOT_KEY,
            default: '',
            success: function (raw) {
                if (self.hasLiveSnapshot || !raw) {
                    return;
                }
                try {
                    const snapshot = JSON.parse(raw);
                    if (snapshot.v === 1 && snapshot.type === 'snapshot') {
                        const sameDay = self.applySnapshot(snapshot);
                        self.status = sameDay ? '显示上次同步内容' : '非今日缓存，请同步最新内容';
                    }
                } catch (error) {
                    self.status = '本地缓存无效，请重新同步';
                }
            },
            fail: function () {
                self.status = '读取本地缓存失败';
            }
        });
    }
};
