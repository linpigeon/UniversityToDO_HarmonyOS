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

export default {
    data: {
        todos: [],
        totalTodos: 0,
        truncated: false,
        status: '正在读取连接配置…',
        syncTime: '',
        sending: false,
        pendingId: ''
    },

    onInit() {
        this.phoneBundle = DEFAULT_BUNDLE;
        this.p2p = null;
        this.registered = false;
        this.receiver = null;
        this.waitTimer = null;
        this.hasLiveSnapshot = false;
        this.loadSnapshot();
        this.loadPeer();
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
            self.pendingId = '';
            self.status = '手机端未响应，请打开手机端应用';
        }, WAIT_TIMEOUT_MS);
    },

    openCourses() {
        router.replaceUrl({ uri: 'pages/index/index' });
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
        this.sendRequest({ v: 1, type: 'refresh' });
    },

    completeTodo(id) {
        if (this.sending || this.pendingId.length > 0) {
            return;
        }
        if (!this.registered || !this.p2p) {
            this.status = '请先在“连接”页保存配置';
            return;
        }
        this.pendingId = id;
        this.sendRequest({ v: 1, type: 'done', id: id });
    },

    sendRequest(request) {
        if (!this.registered || !this.p2p) {
            this.status = '请先在“连接”页保存配置';
            return;
        }
        const self = this;
        this.sending = true;
        this.status = request.type === 'done' ? '正在提交完成操作…' : '正在从手机同步…';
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
                    self.pendingId = '';
                    self.status = '发送失败，请检查手机连接';
                },
                onSendResult: function (result) {
                    if (result.code !== 207) {
                        self.clearWaitTimer();
                        self.sending = false;
                        self.pendingId = '';
                        self.status = result.code === 204 ? '手机端未安装或未连接' : '同步失败（' + result.code + '）';
                    }
                }
            });
        } catch (error) {
            this.clearWaitTimer();
            this.sending = false;
            this.pendingId = '';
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
            this.applySnapshot(snapshot);
            storage.set({ key: SNAPSHOT_KEY, value: raw });
            this.pendingId = '';
            this.sending = false;
            this.status = '同步完成';
        } catch (error) {
            this.clearWaitTimer();
            this.pendingId = '';
            this.sending = false;
            this.status = '手机数据格式无效';
        }
    },

    applySnapshot(snapshot) {
        const self = this;
        this.todos = (snapshot.todos || []).slice(0, 6).map(function (item) {
            const due = typeof item.due === 'number' ? item.due : null;
            return {
                id: text(item.id),
                title: text(item.title) || '未命名事项',
                course: text(item.course),
                dueText: self.formatDue(due)
            };
        });
        this.truncated = snapshot.truncated === true;
        this.totalTodos = typeof snapshot.totalTodos === 'number'
            ? snapshot.totalTodos
            : this.todos.length;
        const synced = new Date(typeof snapshot.at === 'number' ? snapshot.at : Date.now());
        this.syncTime = '更新于 ' + pad(synced.getHours()) + ':' + pad(synced.getMinutes());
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
                        self.applySnapshot(snapshot);
                        self.status = '显示上次同步内容';
                    }
                } catch (error) {
                    self.status = '本地缓存无效，请重新同步';
                }
            },
            fail: function () {
                self.status = '读取本地缓存失败';
            }
        });
    },

    formatDue(timestamp) {
        if (timestamp === null) {
            return '无截止时间';
        }
        const due = new Date(timestamp);
        const now = new Date();
        const time = pad(due.getHours()) + ':' + pad(due.getMinutes());
        const sameDay = due.getFullYear() === now.getFullYear() && due.getMonth() === now.getMonth() &&
            due.getDate() === now.getDate();
        if (due.getTime() < now.getTime()) {
            return (sameDay ? '已逾期 ' : '已逾期 ' + (due.getMonth() + 1) + '月' + due.getDate() + '日 ') + time;
        }
        return (sameDay ? '今天 ' : (due.getMonth() + 1) + '月' + due.getDate() + '日 ') + time;
    }
};
