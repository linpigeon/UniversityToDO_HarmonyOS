import { fileIo } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import {
  registerHotfixSchoolsProvider,
  SchoolAdapterCategory,
  SchoolAdapterEntry,
  SchoolIndexEntry
} from './SchoolIndexService';

export const DEFAULT_RULES_BASE_URL: string = 'https://feeback.pigeon-lin.top';
export const HOTFIX_REPO_SLUG: string = 'hotfix';
const BUILTIN_RULES_VERSION: string = '2026.04.1-builtin';
const PACK_FILE_NAME: string = 'academic-rules-pack.json';

export class RemoteSchoolAdapter {
  adapterId: string = '';
  adapterName: string = '';
  category: number = 2;
  assetJsPath: string = '';
  importUrl: string = '';
  description: string = '';
  maintainer: string = '';
  repo: string = HOTFIX_REPO_SLUG;
  inlineScript: string = '';
}

export class RemoteSchoolEntry {
  id: string = '';
  name: string = '';
  initial: string = '';
  resourceFolder: string = '';
  adapters: RemoteSchoolAdapter[] = [];
}

export class SchoolAcademicScriptRule {
  id: string = '';
  name: string = '';
  hostPattern: string = '';
  examPagePath: string = '';
  gradePagePath: string = '';
  examScript: string = '';
  gradeScript: string = '';
}

export class AcademicRulesPack {
  schemaVersion: number = 1;
  rulesVersion: string = BUILTIN_RULES_VERSION;
  updatedAt: string = '';
  extraSchools: RemoteSchoolEntry[] = [];
  examHeaderAliases: Record<string, string[]> = {};
  gradeHeaderAliases: Record<string, string[]> = {};
  schoolAcademicScripts: SchoolAcademicScriptRule[] = [];
}

export class AcademicRulesManifest {
  rulesVersion: string = '';
  updatedAt: string = '';
  sha256: string = '';
  downloadUrl: string = '';
  changelog: string = '';
}

export class AcademicRulesUpdateResult {
  ok: boolean = false;
  updated: boolean = false;
  rulesVersion: string = BUILTIN_RULES_VERSION;
  message: string = '';
}

interface RawRemoteAdapterJson {
  adapterId?: string;
  adapterName?: string;
  category?: number;
  assetJsPath?: string;
  importUrl?: string;
  description?: string;
  maintainer?: string;
  repo?: string;
  inlineScript?: string;
}

interface RawRemoteSchoolJson {
  id?: string;
  name?: string;
  initial?: string;
  resourceFolder?: string;
  adapters?: RawRemoteAdapterJson[];
}

interface RawSchoolScriptRuleJson {
  id?: string;
  name?: string;
  hostPattern?: string;
  examPagePath?: string;
  gradePagePath?: string;
  examScript?: string;
  gradeScript?: string;
}

interface RawAcademicRulesPackJson {
  schemaVersion?: number;
  rulesVersion?: string;
  updatedAt?: string;
  extraSchools?: RawRemoteSchoolJson[];
  examHeaderAliases?: Record<string, string[]>;
  gradeHeaderAliases?: Record<string, string[]>;
  schoolAcademicScripts?: RawSchoolScriptRuleJson[];
}

interface RawAcademicRulesManifestJson {
  rulesVersion?: string;
  updatedAt?: string;
  sha256?: string;
  downloadUrl?: string;
  changelog?: string;
}

const SHA256_K: number[] = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
];

function encodeUtf8Bytes(text: string): Uint8Array {
  const bytes: number[] = [];
  for (let i = 0; i < text.length; i++) {
    let code = text.charCodeAt(i);
    if (code < 0x80) {
      bytes.push(code);
    } else if (code < 0x800) {
      bytes.push(0xc0 | (code >> 6), 0x80 | (code & 0x3f));
    } else if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length) {
      const low = text.charCodeAt(i + 1);
      if (low >= 0xdc00 && low <= 0xdfff) {
        const cp = 0x10000 + ((code - 0xd800) << 10) + (low - 0xdc00);
        bytes.push(
          0xf0 | (cp >> 18),
          0x80 | ((cp >> 12) & 0x3f),
          0x80 | ((cp >> 6) & 0x3f),
          0x80 | (cp & 0x3f)
        );
        i++;
        continue;
      }
      bytes.push(0xe0 | (code >> 12), 0x80 | ((code >> 6) & 0x3f), 0x80 | (code & 0x3f));
    } else {
      bytes.push(0xe0 | (code >> 12), 0x80 | ((code >> 6) & 0x3f), 0x80 | (code & 0x3f));
    }
  }
  return new Uint8Array(bytes);
}

function decodeUtf8Bytes(bytes: Uint8Array, length: number): string {
  const out: string[] = [];
  let i = 0;
  while (i < length) {
    const b0 = bytes[i];
    if (b0 < 0x80) {
      out.push(String.fromCharCode(b0));
      i++;
    } else if ((b0 & 0xe0) === 0xc0 && i + 1 < length) {
      const cp = ((b0 & 0x1f) << 6) | (bytes[i + 1] & 0x3f);
      out.push(String.fromCharCode(cp));
      i += 2;
    } else if ((b0 & 0xf0) === 0xe0 && i + 2 < length) {
      const cp = ((b0 & 0x0f) << 12) | ((bytes[i + 1] & 0x3f) << 6) | (bytes[i + 2] & 0x3f);
      out.push(String.fromCharCode(cp));
      i += 3;
    } else if ((b0 & 0xf8) === 0xf0 && i + 3 < length) {
      const cp =
        ((b0 & 0x07) << 18) |
        ((bytes[i + 1] & 0x3f) << 12) |
        ((bytes[i + 2] & 0x3f) << 6) |
        (bytes[i + 3] & 0x3f);
      const offset = cp - 0x10000;
      out.push(String.fromCharCode(0xd800 + (offset >> 10), 0xdc00 + (offset & 0x3ff)));
      i += 4;
    } else {
      i++;
    }
  }
  return out.join('');
}

function rotr32(x: number, n: number): number {
  return (x >>> n) | (x << (32 - n));
}

export function sha256HexUtf8(text: string): string {
  const msg = encodeUtf8Bytes(text);
  const bitLenHi = Math.floor((msg.length * 8) / 0x100000000);
  const bitLenLo = (msg.length * 8) >>> 0;
  const paddedLen = Math.ceil((msg.length + 9) / 64) * 64;
  const padded = new Uint8Array(paddedLen);
  padded.set(msg, 0);
  padded[msg.length] = 0x80;
  padded[paddedLen - 8] = (bitLenHi >>> 24) & 0xff;
  padded[paddedLen - 7] = (bitLenHi >>> 16) & 0xff;
  padded[paddedLen - 6] = (bitLenHi >>> 8) & 0xff;
  padded[paddedLen - 5] = bitLenHi & 0xff;
  padded[paddedLen - 4] = (bitLenLo >>> 24) & 0xff;
  padded[paddedLen - 3] = (bitLenLo >>> 16) & 0xff;
  padded[paddedLen - 2] = (bitLenLo >>> 8) & 0xff;
  padded[paddedLen - 1] = bitLenLo & 0xff;

  let h0 = 0x6a09e667;
  let h1 = 0xbb67ae85;
  let h2 = 0x3c6ef372;
  let h3 = 0xa54ff53a;
  let h4 = 0x510e527f;
  let h5 = 0x9b05688c;
  let h6 = 0x1f83d9ab;
  let h7 = 0x5be0cd19;

  const w = new Int32Array(64);
  for (let offset = 0; offset < paddedLen; offset += 64) {
    for (let i = 0; i < 16; i++) {
      const idx = offset + i * 4;
      w[i] =
        (padded[idx] << 24) |
        (padded[idx + 1] << 16) |
        (padded[idx + 2] << 8) |
        padded[idx + 3];
    }
    for (let i = 16; i < 64; i++) {
      const s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      const s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) | 0;
    }

    let a = h0;
    let b = h1;
    let c = h2;
    let d = h3;
    let e = h4;
    let f = h5;
    let g = h6;
    let h = h7;

    for (let i = 0; i < 64; i++) {
      const S1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25);
      const ch = (e & f) ^ (~e & g);
      const temp1 = (h + S1 + ch + SHA256_K[i] + w[i]) | 0;
      const S0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22);
      const maj = (a & b) ^ (a & c) ^ (b & c);
      const temp2 = (S0 + maj) | 0;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) | 0;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) | 0;
    }

    h0 = (h0 + a) | 0;
    h1 = (h1 + b) | 0;
    h2 = (h2 + c) | 0;
    h3 = (h3 + d) | 0;
    h4 = (h4 + e) | 0;
    h5 = (h5 + f) | 0;
    h6 = (h6 + g) | 0;
    h7 = (h7 + h) | 0;
  }

  const words = [h0, h1, h2, h3, h4, h5, h6, h7];
  let hex = '';
  for (let i = 0; i < words.length; i++) {
    const val = (words[i] >>> 0).toString(16);
    hex += val.padStart(8, '0');
  }
  return hex;
}

function buildBaselinePack(): AcademicRulesPack {
  const pack = new AcademicRulesPack();
  pack.schemaVersion = 1;
  pack.rulesVersion = BUILTIN_RULES_VERSION;
  pack.updatedAt = '';
  pack.extraSchools = [];
  pack.examHeaderAliases = {};
  pack.gradeHeaderAliases = {};
  pack.schoolAcademicScripts = [];
  return pack;
}

function cloneAliasMap(raw?: Record<string, string[]>): Record<string, string[]> {
  const result: Record<string, string[]> = {};
  if (raw === undefined || raw === null) {
    return result;
  }
  const keys = Object.keys(raw);
  for (let i = 0; i < keys.length; i++) {
    const key = keys[i];
    const list = raw[key];
    if (!Array.isArray(list)) {
      continue;
    }
    const clean: string[] = [];
    for (let j = 0; j < list.length; j++) {
      const item = typeof list[j] === 'string' ? list[j].trim() : '';
      if (item.length > 0 && !clean.includes(item)) {
        clean.push(item);
      }
    }
    if (clean.length > 0) {
      result[key] = clean;
    }
  }
  return result;
}

function normalizePack(raw: RawAcademicRulesPackJson | AcademicRulesPack): AcademicRulesPack {
  const pack = new AcademicRulesPack();
  pack.schemaVersion = typeof raw.schemaVersion === 'number' && raw.schemaVersion > 0 ? raw.schemaVersion : 1;
  pack.rulesVersion = typeof raw.rulesVersion === 'string' && raw.rulesVersion.trim().length > 0
    ? raw.rulesVersion.trim()
    : BUILTIN_RULES_VERSION;
  pack.updatedAt = typeof raw.updatedAt === 'string' ? raw.updatedAt.trim() : '';
  pack.examHeaderAliases = cloneAliasMap(raw.examHeaderAliases);
  pack.gradeHeaderAliases = cloneAliasMap(raw.gradeHeaderAliases);

  const schools: RemoteSchoolEntry[] = [];
  const rawSchools = Array.isArray(raw.extraSchools) ? raw.extraSchools : [];
  for (let i = 0; i < rawSchools.length; i++) {
    const s = rawSchools[i];
    if (s === undefined || s === null) {
      continue;
    }
    const entry = new RemoteSchoolEntry();
    entry.id = typeof s.id === 'string' ? s.id.trim() : '';
    entry.name = typeof s.name === 'string' ? s.name.trim() : '';
    entry.initial = typeof s.initial === 'string' ? s.initial.trim() : '';
    entry.resourceFolder = typeof s.resourceFolder === 'string' ? s.resourceFolder.trim() : '';
    const adapters = Array.isArray(s.adapters) ? s.adapters : [];
    for (let j = 0; j < adapters.length; j++) {
      const a = adapters[j];
      if (a === undefined || a === null) {
        continue;
      }
      const adapter = new RemoteSchoolAdapter();
      adapter.adapterId = typeof a.adapterId === 'string' ? a.adapterId.trim() : '';
      adapter.adapterName = typeof a.adapterName === 'string' ? a.adapterName.trim() : '';
      adapter.category = typeof a.category === 'number' ? a.category : 2;
      adapter.assetJsPath = typeof a.assetJsPath === 'string' ? a.assetJsPath.trim() : '';
      adapter.importUrl = typeof a.importUrl === 'string' ? a.importUrl.trim() : '';
      adapter.description = typeof a.description === 'string' ? a.description.trim() : '';
      adapter.maintainer = typeof a.maintainer === 'string' ? a.maintainer.trim() : '';
      adapter.repo = typeof a.repo === 'string' && a.repo.trim().length > 0 ? a.repo.trim() : HOTFIX_REPO_SLUG;
      adapter.inlineScript = typeof a.inlineScript === 'string' ? a.inlineScript : '';
      if (adapter.adapterName.length > 0 || adapter.importUrl.length > 0) {
        entry.adapters.push(adapter);
      }
    }
    if (entry.name.length > 0) {
      schools.push(entry);
    }
  }
  pack.extraSchools = schools;

  const scripts: SchoolAcademicScriptRule[] = [];
  const rawScripts = Array.isArray(raw.schoolAcademicScripts) ? raw.schoolAcademicScripts : [];
  for (let i = 0; i < rawScripts.length; i++) {
    const r = rawScripts[i];
    if (r === undefined || r === null) {
      continue;
    }
    const rule = new SchoolAcademicScriptRule();
    rule.id = typeof r.id === 'string' ? r.id.trim() : '';
    rule.name = typeof r.name === 'string' ? r.name.trim() : '';
    rule.hostPattern = typeof r.hostPattern === 'string' ? r.hostPattern.trim() : '';
    rule.examPagePath = typeof r.examPagePath === 'string' ? r.examPagePath.trim() : '';
    rule.gradePagePath = typeof r.gradePagePath === 'string' ? r.gradePagePath.trim() : '';
    rule.examScript = typeof r.examScript === 'string' ? r.examScript : '';
    rule.gradeScript = typeof r.gradeScript === 'string' ? r.gradeScript : '';
    if (rule.hostPattern.length > 0) {
      scripts.push(rule);
    }
  }
  pack.schoolAcademicScripts = scripts;
  return pack;
}

let activePack: AcademicRulesPack = buildBaselinePack();

function packFilePath(filesDir: string): string {
  const trimmed = filesDir.trim().replace(/[\\/]+$/, '');
  return trimmed.length > 0 ? `${trimmed}/${PACK_FILE_NAME}` : PACK_FILE_NAME;
}

function writeTextAtomic(filePath: string, content: string): void {
  const tmpPath = `${filePath}.tmp`;
  const bytes = encodeUtf8Bytes(content);
  const fd = fileIo.openSync(
    tmpPath,
    fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY
  );
  try {
    fileIo.writeSync(fd.fd, bytes.buffer);
  } finally {
    fileIo.closeSync(fd);
  }
  fileIo.renameSync(tmpPath, filePath);
}

function readTextFileIfExists(filePath: string): string | null {
  try {
    if (!fileIo.accessSync(filePath)) {
      return null;
    }
    const stat = fileIo.statSync(filePath);
    const size = stat.size;
    if (size <= 0) {
      return null;
    }
    const buf = new ArrayBuffer(size);
    const fd = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY);
    try {
      const readBytes = fileIo.readSync(fd.fd, buf);
      return decodeUtf8Bytes(new Uint8Array(buf), readBytes);
    } finally {
      fileIo.closeSync(fd);
    }
  } catch (_) {
    return null;
  }
}

export function getCurrentPack(): AcademicRulesPack {
  return activePack;
}

export function applyPackInMemory(pack: AcademicRulesPack): AcademicRulesPack {
  activePack = normalizePack(pack);
  return activePack;
}

export function loadFromDiskOrBaseline(filesDir: string): AcademicRulesPack {
  const path = packFilePath(filesDir);
  const text = readTextFileIfExists(path);
  if (text !== null && text.trim().length > 0) {
    try {
      const parsed = JSON.parse(text) as RawAcademicRulesPackJson;
      activePack = normalizePack(parsed);
      return activePack;
    } catch (_) {
    }
  }
  activePack = buildBaselinePack();
  return activePack;
}

export function resetToBuiltIn(filesDir: string): AcademicRulesPack {
  const path = packFilePath(filesDir);
  try {
    if (fileIo.accessSync(path)) {
      fileIo.unlinkSync(path);
    }
  } catch (_) {
  }
  activePack = buildBaselinePack();
  return activePack;
}

export function buildStatusSummary(pack?: AcademicRulesPack): string {
  const target = pack !== undefined ? pack : activePack;
  const schoolCount = target.extraSchools.length;
  const scriptCount = target.schoolAcademicScripts.length;
  const isBuiltIn = target.rulesVersion === BUILTIN_RULES_VERSION && schoolCount === 0 && scriptCount === 0;
  if (isBuiltIn) {
    return `当前内置基线（${target.rulesVersion}）`;
  }
  const timeText = target.updatedAt.trim().length > 0 ? ` · ${target.updatedAt.trim()}` : '';
  return `规则版本 ${target.rulesVersion}${timeText}（补充院校 ${schoolCount} 所，专项脚本 ${scriptCount} 条）`;
}

function normalizeRulesBaseUrl(baseUrl?: string): string {
  const candidate = (baseUrl ?? '').trim().replace(/\/+$/, '');
  if (candidate.startsWith('https://') || candidate.startsWith('http://')) {
    return candidate;
  }
  return DEFAULT_RULES_BASE_URL;
}

function decodeResponseText(result: Object | string | ArrayBuffer): string {
  if (typeof result === 'string') {
    return result;
  }
  if (result instanceof ArrayBuffer) {
    const view = new Uint8Array(result);
    return decodeUtf8Bytes(view, view.length);
  }
  try {
    return JSON.stringify(result);
  } catch (_) {
    return '';
  }
}

async function httpGetText(url: string): Promise<string> {
  const client = http.createHttp();
  try {
    const response = await client.request(url, {
      method: http.RequestMethod.GET,
      header: {
        'Accept': 'application/json'
      },
      connectTimeout: 10000,
      readTimeout: 15000
    });
    if (response.responseCode < 200 || response.responseCode >= 300) {
      throw new Error(`HTTP ${response.responseCode}`);
    }
    return decodeResponseText(response.result);
  } finally {
    client.destroy();
  }
}

function resolvePackDownloadUrl(base: string, downloadUrl: string): string {
  const trimmed = downloadUrl.trim();
  if (trimmed.startsWith('https://') || trimmed.startsWith('http://')) {
    return trimmed;
  }
  if (trimmed.startsWith('/')) {
    return `${base}${trimmed}`;
  }
  return `${base}/v1/academic-rules/latest`;
}

export async function checkAndApplyUpdate(
  filesDir: string,
  baseUrl?: string,
  forceDownload: boolean = false
): Promise<AcademicRulesUpdateResult> {
  const result = new AcademicRulesUpdateResult();
  const base = normalizeRulesBaseUrl(baseUrl);
  const current = getCurrentPack();
  result.rulesVersion = current.rulesVersion;

  try {
    const manifestText = await httpGetText(`${base}/v1/academic-rules/manifest`);
    const rawManifest = JSON.parse(manifestText) as RawAcademicRulesManifestJson;
    const manifest = new AcademicRulesManifest();
    manifest.rulesVersion = typeof rawManifest.rulesVersion === 'string' ? rawManifest.rulesVersion.trim() : '';
    manifest.updatedAt = typeof rawManifest.updatedAt === 'string' ? rawManifest.updatedAt.trim() : '';
    manifest.sha256 = typeof rawManifest.sha256 === 'string' ? rawManifest.sha256.trim() : '';
    manifest.downloadUrl = typeof rawManifest.downloadUrl === 'string' ? rawManifest.downloadUrl.trim() : '';
    manifest.changelog = typeof rawManifest.changelog === 'string' ? rawManifest.changelog.trim() : '';

    if (manifest.rulesVersion.length === 0) {
      result.ok = false;
      result.message = '规则清单缺少版本号';
      return result;
    }

    if (!forceDownload && manifest.rulesVersion === current.rulesVersion) {
      result.ok = true;
      result.updated = false;
      result.rulesVersion = current.rulesVersion;
      result.message = `已是最新规则（${current.rulesVersion}）`;
      return result;
    }

    const packUrl = resolvePackDownloadUrl(base, manifest.downloadUrl);
    const packText = await httpGetText(packUrl);
    if (manifest.sha256.length > 0) {
      const actualHash = sha256HexUtf8(packText).toLowerCase();
      if (actualHash !== manifest.sha256.toLowerCase()) {
        result.ok = false;
        result.updated = false;
        result.rulesVersion = current.rulesVersion;
        result.message = '规则包 SHA-256 校验失败，已拒绝应用';
        return result;
      }
    }

    const rawPack = JSON.parse(packText) as RawAcademicRulesPackJson;
    if ((rawPack.rulesVersion ?? '').trim().length === 0) {
      rawPack.rulesVersion = manifest.rulesVersion;
    }
    if ((rawPack.updatedAt ?? '').trim().length === 0 && manifest.updatedAt.length > 0) {
      rawPack.updatedAt = manifest.updatedAt;
    }
    const normalized = normalizePack(rawPack);
    if (filesDir.trim().length > 0) {
      writeTextAtomic(packFilePath(filesDir), JSON.stringify(normalized));
    }
    applyPackInMemory(normalized);
    result.ok = true;
    result.updated = true;
    result.rulesVersion = normalized.rulesVersion;
    result.message = manifest.changelog.length > 0
      ? `已更新至 ${normalized.rulesVersion}：${manifest.changelog}`
      : `已更新至 ${normalized.rulesVersion}`;
    return result;
  } catch (error) {
    result.ok = false;
    result.updated = false;
    result.rulesVersion = current.rulesVersion;
    result.message = `规则检查失败：${error instanceof Error ? error.message : String(error)}`;
    return result;
  }
}

export function mergeHeaderKeywords(kind: 'exam' | 'grade', fieldKey: string, builtIn: string[]): string[] {
  const merged: string[] = [];
  const seen = new Set<string>();
  const pack = getCurrentPack();
  const aliasMap = kind === 'exam' ? pack.examHeaderAliases : pack.gradeHeaderAliases;
  const extra = aliasMap[fieldKey] ?? [];
  const combined = extra.concat(builtIn);
  for (let i = 0; i < combined.length; i++) {
    const token = combined[i].trim();
    if (token.length === 0) {
      continue;
    }
    const lower = token.toLowerCase();
    if (!seen.has(lower)) {
      seen.add(lower);
      merged.push(token);
    }
  }
  return merged;
}

function toSchoolAdapterCategory(value: number): SchoolAdapterCategory {
  if (value === 1) {
    return SchoolAdapterCategory.GeneralTool;
  }
  if (value === 3) {
    return SchoolAdapterCategory.Postgraduate;
  }
  if (value === 2) {
    return SchoolAdapterCategory.BachelorAndAssociate;
  }
  return SchoolAdapterCategory.Unknown;
}

export function getExtraSchoolEntries(): SchoolIndexEntry[] {
  const pack = getCurrentPack();
  const entries: SchoolIndexEntry[] = [];
  for (let i = 0; i < pack.extraSchools.length; i++) {
    const remote = pack.extraSchools[i];
    const school = new SchoolIndexEntry();
    school.id = remote.id.length > 0 ? remote.id : `hotfix_${i}`;
    school.name = remote.name;
    school.initial = remote.initial;
    school.resourceFolder = remote.resourceFolder;
    for (let j = 0; j < remote.adapters.length; j++) {
      const ra = remote.adapters[j];
      const adapter = new SchoolAdapterEntry();
      adapter.adapterId = ra.adapterId;
      adapter.adapterName = ra.adapterName;
      adapter.category = toSchoolAdapterCategory(ra.category);
      adapter.assetJsPath = ra.assetJsPath;
      adapter.importUrl = ra.importUrl;
      adapter.description = ra.description;
      adapter.maintainer = ra.maintainer;
      adapter.schoolId = school.id;
      adapter.schoolName = school.name;
      adapter.resourceFolder = school.resourceFolder;
      adapter.repoSlug = ra.repo.length > 0 ? ra.repo : HOTFIX_REPO_SLUG;
      adapter.inlineScript = ra.inlineScript;
      school.adapters.push(adapter);
    }
    entries.push(school);
  }
  return entries;
}

function extractUrlHost(rawUrl: string): string {
  const match = /^https?:\/\/([^/:?#]+)/i.exec(rawUrl.trim());
  return match === null ? '' : match[1].toLowerCase();
}

function matchHostPattern(host: string, pattern: string): boolean {
  const cleanHost = host.trim().toLowerCase();
  const cleanPattern = pattern.trim().toLowerCase();
  if (cleanHost.length === 0 || cleanPattern.length === 0) {
    return false;
  }
  if (cleanHost === cleanPattern) {
    return true;
  }
  if (cleanPattern.startsWith('*.')) {
    const suffix = cleanPattern.substring(1);
    return cleanHost.endsWith(suffix) && cleanHost.length > suffix.length;
  }
  if (cleanPattern.startsWith('.')) {
    return cleanHost.endsWith(cleanPattern);
  }
  return cleanHost.includes(cleanPattern);
}

export function findAcademicScriptForUrl(pageUrl: string): SchoolAcademicScriptRule | null {
  const host = extractUrlHost(pageUrl);
  if (host.length === 0) {
    return null;
  }
  const scripts = getCurrentPack().schoolAcademicScripts;
  for (let i = 0; i < scripts.length; i++) {
    const rule = scripts[i];
    if (matchHostPattern(host, rule.hostPattern)) {
      return rule;
    }
  }
  return null;
}

registerHotfixSchoolsProvider((): SchoolIndexEntry[] => getExtraSchoolEntries());

export class AcademicRulesService {
  static getCurrentPack(): AcademicRulesPack {
    return getCurrentPack();
  }

  static applyPackInMemory(pack: AcademicRulesPack): AcademicRulesPack {
    return applyPackInMemory(pack);
  }

  static loadFromDiskOrBaseline(filesDir: string): AcademicRulesPack {
    return loadFromDiskOrBaseline(filesDir);
  }

  static resetToBuiltIn(filesDir: string): AcademicRulesPack {
    return resetToBuiltIn(filesDir);
  }

  static buildStatusSummary(pack?: AcademicRulesPack): string {
    return buildStatusSummary(pack);
  }

  static async checkAndApplyUpdate(
    filesDir: string,
    baseUrl?: string,
    forceDownload: boolean = false
  ): Promise<AcademicRulesUpdateResult> {
    return checkAndApplyUpdate(filesDir, baseUrl, forceDownload);
  }

  static mergeHeaderKeywords(kind: 'exam' | 'grade', fieldKey: string, builtIn: string[]): string[] {
    return mergeHeaderKeywords(kind, fieldKey, builtIn);
  }

  static getExtraSchoolEntries(): SchoolIndexEntry[] {
    return getExtraSchoolEntries();
  }

  static findAcademicScriptForUrl(pageUrl: string): SchoolAcademicScriptRule | null {
    return findAcademicScriptForUrl(pageUrl);
  }
}
