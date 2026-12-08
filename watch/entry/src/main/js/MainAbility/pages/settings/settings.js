import router from '@ohos.router';
import storage from '@system.storage';
import { P2pClient, Message, Builder, validFingerprint } from '../wear-lite.js';

const BUNDLE_KEY = 'university_phone_bundle';
const FINGERPRINT_KEY = 'university_phone_fingerprint';
const SNAPSHOT_KEY = 'university_watch_snapshot';
const DEFAULT_BUNDLE = 'com.example.universityreminder.merged';

export default {
    data: {
        phoneBundle: DEFAULT_BUNDLE,
        phoneFingerprint: '',
        status: '请填写手机端连接信息',
        sending: false
    },

    onInit() {
        this.p2p = null;
        this.registered = false;
        this.receiver = null;
        this.waitTimer = null;
        this.loadSettings();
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
        }, 15000);
    },

    openCourses() {
        router.replaceUrl({ uri: 'pages/index/index' });
    },

    openTodos() {
        router.replaceUrl({ uri: 'pages/todos/todos' });
    },

    onBundleChange(event) {
        this.phoneBundle = event && typeof event.value === 'string' ? event.value : '';
    },

    onFingerprintChange(event) {
        this.phoneFingerprint = event && typeof event.value === 'string' ? event.value : '';
    },

    loadSettings() {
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

    saveSettings() {
        this.phoneBundle = this.phoneBundle.trim();
        this.phoneFingerprint = this.phoneFingerprint.trim().toUpperCase();
        if (this.phoneBundle.length === 0) {
            this.status = '手机端包名不能为空';
            return;
        }
        if (!validFingerprint(this.phoneFingerprint)) {
            this.status = '请输入完整的 64 位证书指纹';
            return;
        }
        storage.set({ key: BUNDLE_KEY, value: this.phoneBundle });
        storage.set({ key: FINGERPRINT_KEY, value: this.phoneFingerprint });
        this.configurePeer();
    },

    configurePeer() {
        if (!validFingerprint(this.phoneFingerprint)) {
            return;
        }
        const self = this;
        if (this.p2p && this.registered && this.receiver) {
            this.p2p.unregisterReceiver(this.receiver);
            this.registered = false;
            this.receiver = null;
        }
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
        if (!this.registered || !this.p2p || this.sending) {
            return;
        }
        const self = this;
        this.sending = true;
        this.status = '正在从手机同步…';
        this.startWaitTimer();
        try {
            const builder = new Builder();
            builder.setDescription(JSON.stringify({ v: 1, type: 'refresh' }));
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
                    if (result.code === 207) {
                        self.status = '请求已发送，等待手机数据…';
                    } else {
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
            storage.set({ key: SNAPSHOT_KEY, value: raw });
            this.sending = false;
            this.status = '同步完成，可返回课程或待办';
        } catch (error) {
            this.clearWaitTimer();
            this.sending = false;
            this.status = '手机数据格式无效';
        }
    }
};
