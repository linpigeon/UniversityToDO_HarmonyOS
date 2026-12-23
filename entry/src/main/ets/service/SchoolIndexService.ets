import { common } from '@kit.AbilityKit';

export enum SchoolAdapterCategory {
  Unknown = 0,
  GeneralTool = 1,
  BachelorAndAssociate = 2,
  Postgraduate = 3
}

export class SchoolAdapterEntry {
  adapterId: string = '';
  adapterName: string = '';
  category: SchoolAdapterCategory = SchoolAdapterCategory.Unknown;
  assetJsPath: string = '';
  importUrl: string = '';
  description: string = '';
  maintainer: string = '';
  schoolId: string = '';
  schoolName: string = '';
  resourceFolder: string = '';
  repoSlug: string = 'ShiGuangSchedule/shiguang_warehouse';
  inlineScript: string = '';

  isUniversalParserAdapter(): boolean {
    return this.assetJsPath.trim().length === 0 && this.inlineScript.trim().length === 0;
  }

  hasImportUrl(): boolean {
    return this.importUrl.trim().length > 0;
  }

  categoryLabel(): string {
    switch (this.category) {
      case SchoolAdapterCategory.BachelorAndAssociate:
        return '本科/专科';
      case SchoolAdapterCategory.Postgraduate:
        return '研究生';
      case SchoolAdapterCategory.GeneralTool:
        return '通用工具';
      default:
        return '教务适配';
    }
  }

  sourceBadge(): string {
    if (this.inlineScript.trim().length > 0) {
      return '热更新适配';
    }
    if (this.isUniversalParserAdapter()) {
      return '内置通用解析';
    }
    const repo = this.repoSlug.trim().toLowerCase();
    if (repo === 'builtin') {
      return '内置专属适配';
    }
    if (repo === 'mutx163/qingyu_warehouse') {
      return '轻屿适配';
    }
    return '拾光适配';
  }
}

export class SchoolIndexEntry {
  id: string = '';
  name: string = '';
  initial: string = '';
  resourceFolder: string = '';
  adapters: SchoolAdapterEntry[] = [];

  initialBadge(): string {
    const trimmed = this.initial.trim().toUpperCase();
    return trimmed.length > 0 ? trimmed.substring(0, 1) : '#';
  }

  isGeneralGroup(): boolean {
    const lowerId = this.id.trim().toLowerCase();
    if (lowerId === 'global_tools' || lowerId.endsWith('_jiaowu')) {
      return true;
    }
    return this.adapters.length > 0 &&
      this.adapters.every((a: SchoolAdapterEntry) => a.category === SchoolAdapterCategory.GeneralTool);
  }
}

export class SchoolIndexData {
  protocolVersion: number = 0;
  versionId: string = '';
  schools: SchoolIndexEntry[] = [];
  isFromOnlineCache: boolean = false;
}

class WireReadResult {
  ok: boolean = false;
  value: number = 0;
  nextPos: number = 0;
}

class WireSliceResult {
  ok: boolean = false;
  start: number = 0;
  end: number = 0;
  nextPos: number = 0;
}

interface ExtraAdapterJson {
  adapterId?: string;
  adapterName?: string;
  category?: string;
  assetJsPath?: string;
  importUrl?: string;
  description?: string;
  maintainer?: string;
  repo?: string;
}

interface ExtraSchoolJson {
  id?: string;
  name?: string;
  initial?: string;
  resourceFolder?: string;
  adapters?: ExtraAdapterJson[];
}

interface ExtraDirectoryRootJson {
  schools?: ExtraSchoolJson[];
}

let cachedBasePrimary: SchoolIndexData | null = null;
let cachedBaseExtras: SchoolIndexEntry[] = [];
let hotfixSchoolsProvider: () => SchoolIndexEntry[] = (): SchoolIndexEntry[] => [];

export function registerHotfixSchoolsProvider(provider: () => SchoolIndexEntry[]): void {
  hotfixSchoolsProvider = provider;
}

function decodeUtf8Slice(bytes: Uint8Array, start: number, end: number): string {
  const chunks: string[] = [];
  let i = start;
  while (i < end) {
    const b0 = bytes[i++];
    if (b0 < 0x80) {
      chunks.push(String.fromCharCode(b0));
    } else if ((b0 & 0xe0) === 0xc0 && i < end) {
      const b1 = bytes[i++];
      const code = ((b0 & 0x1f) << 6) | (b1 & 0x3f);
      chunks.push(String.fromCharCode(code));
    } else if ((b0 & 0xf0) === 0xe0 && i + 1 < end) {
      const b1 = bytes[i++];
      const b2 = bytes[i++];
      const code = ((b0 & 0x0f) << 12) | ((b1 & 0x3f) << 6) | (b2 & 0x3f);
      chunks.push(String.fromCharCode(code));
    } else if ((b0 & 0xf8) === 0xf0 && i + 2 < end) {
      const b1 = bytes[i++];
      const b2 = bytes[i++];
      const b3 = bytes[i++];
      const cp = (((b0 & 0x07) << 18) | ((b1 & 0x3f) << 12) | ((b2 & 0x3f) << 6) | (b3 & 0x3f)) - 0x10000;
      chunks.push(String.fromCharCode(0xd800 + (cp >> 10), 0xdc00 + (cp & 0x3ff)));
    } else {
      chunks.push('\uFFFD');
    }
  }
  return chunks.join('');
}

function readVarint(bytes: Uint8Array, pos: number, end: number): WireReadResult {
  const res = new WireReadResult();
  let value = 0;
  let factor = 1;
  let cursor = pos;
  let count = 0;
  while (cursor < end && count < 10) {
    const b = bytes[cursor++];
    value += (b & 0x7f) * factor;
    if ((b & 0x80) === 0) {
      res.ok = true;
      res.value = value;
      res.nextPos = cursor;
      return res;
    }
    factor *= 128;
    count++;
  }
  return res;
}

function readBytesSlice(bytes: Uint8Array, pos: number, end: number): WireSliceResult {
  const res = new WireSliceResult();
  const lenRes = readVarint(bytes, pos, end);
  if (!lenRes.ok) {
    return res;
  }
  const len = Math.floor(lenRes.value);
  if (len < 0 || len > end - lenRes.nextPos) {
    return res;
  }
  res.ok = true;
  res.start = lenRes.nextPos;
  res.end = lenRes.nextPos + len;
  res.nextPos = res.end;
  return res;
}

function skipWireField(bytes: Uint8Array, pos: number, end: number, wireType: number): number {
  if (wireType === 0) {
    const v = readVarint(bytes, pos, end);
    return v.ok ? v.nextPos : -1;
  }
  if (wireType === 1) {
    return pos + 8 <= end ? pos + 8 : -1;
  }
  if (wireType === 2) {
    const s = readBytesSlice(bytes, pos, end);
    return s.ok ? s.nextPos : -1;
  }
  if (wireType === 5) {
    return pos + 4 <= end ? pos + 4 : -1;
  }
  return -1;
}

function decodeAdapter(bytes: Uint8Array, start: number, end: number): SchoolAdapterEntry {
  const adapter = new SchoolAdapterEntry();
  let pos = start;
  while (pos < end) {
    const tagRes = readVarint(bytes, pos, end);
    if (!tagRes.ok) {
      break;
    }
    pos = tagRes.nextPos;
    const field = Math.floor(tagRes.value / 8);
    const wireType = tagRes.value % 8;

    if (field === 1 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      adapter.adapterId = decodeUtf8Slice(bytes, s.start, s.end);
      pos = s.nextPos;
    } else if (field === 2 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      adapter.adapterName = decodeUtf8Slice(bytes, s.start, s.end);
      pos = s.nextPos;
    } else if (field === 3 && wireType === 0) {
      const v = readVarint(bytes, pos, end);
      if (!v.ok) break;
      const cat = Math.floor(v.value);
      if (cat === SchoolAdapterCategory.GeneralTool ||
        cat === SchoolAdapterCategory.BachelorAndAssociate ||
        cat === SchoolAdapterCategory.Postgraduate) {
        adapter.category = cat;
      } else {
        adapter.category = SchoolAdapterCategory.Unknown;
      }
      pos = v.nextPos;
    } else if (field === 4 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      adapter.assetJsPath = decodeUtf8Slice(bytes, s.start, s.end);
      pos = s.nextPos;
    } else if (field === 5 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      adapter.importUrl = decodeUtf8Slice(bytes, s.start, s.end);
      pos = s.nextPos;
    } else if (field === 6 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      adapter.description = decodeUtf8Slice(bytes, s.start, s.end);
      pos = s.nextPos;
    } else if (field === 7 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      adapter.maintainer = decodeUtf8Slice(bytes, s.start, s.end);
      pos = s.nextPos;
    } else {
      const skipped = skipWireField(bytes, pos, end, wireType);
      if (skipped < 0) break;
      pos = skipped;
    }
  }
  return adapter;
}

function decodeSchool(bytes: Uint8Array, start: number, end: number): SchoolIndexEntry {
  const school = new SchoolIndexEntry();
  let pos = start;
  while (pos < end) {
    const tagRes = readVarint(bytes, pos, end);
    if (!tagRes.ok) {
      break;
    }
    pos = tagRes.nextPos;
    const field = Math.floor(tagRes.value / 8);
    const wireType = tagRes.value % 8;

    if (field === 1 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      school.id = decodeUtf8Slice(bytes, s.start, s.end);
      pos = s.nextPos;
    } else if (field === 2 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      school.name = decodeUtf8Slice(bytes, s.start, s.end);
      pos = s.nextPos;
    } else if (field === 3 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      school.initial = decodeUtf8Slice(bytes, s.start, s.end);
      pos = s.nextPos;
    } else if (field === 4 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      school.resourceFolder = decodeUtf8Slice(bytes, s.start, s.end);
      pos = s.nextPos;
    } else if (field === 5 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      const adapter = decodeAdapter(bytes, s.start, s.end);
      school.adapters.push(adapter);
      pos = s.nextPos;
    } else {
      const skipped = skipWireField(bytes, pos, end, wireType);
      if (skipped < 0) break;
      pos = skipped;
    }
  }
  const effectiveFolder = school.resourceFolder.trim().length > 0 ? school.resourceFolder : school.id;
  school.resourceFolder = effectiveFolder;
  for (const adapter of school.adapters) {
    if (adapter.adapterName.trim().length === 0) {
      adapter.adapterName = school.name;
    }
    adapter.schoolId = school.id;
    adapter.schoolName = school.name;
    adapter.resourceFolder = effectiveFolder;
  }
  return school;
}

export function decodeSchoolIndexProtobuf(bytes: Uint8Array, isFromOnlineCache: boolean = false): SchoolIndexData {
  const data = new SchoolIndexData();
  data.isFromOnlineCache = isFromOnlineCache;
  let pos = 0;
  const end = bytes.length;
  while (pos < end) {
    const tagRes = readVarint(bytes, pos, end);
    if (!tagRes.ok) {
      break;
    }
    pos = tagRes.nextPos;
    const field = Math.floor(tagRes.value / 8);
    const wireType = tagRes.value % 8;

    if (field === 1 && wireType === 0) {
      const v = readVarint(bytes, pos, end);
      if (!v.ok) break;
      data.protocolVersion = Math.floor(v.value);
      pos = v.nextPos;
    } else if (field === 2 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      data.versionId = decodeUtf8Slice(bytes, s.start, s.end);
      pos = s.nextPos;
    } else if (field === 3 && wireType === 2) {
      const s = readBytesSlice(bytes, pos, end);
      if (!s.ok) break;
      const school = decodeSchool(bytes, s.start, s.end);
      if (school.name.trim().length > 0) {
        data.schools.push(school);
      }
      pos = s.nextPos;
    } else {
      const skipped = skipWireField(bytes, pos, end, wireType);
      if (skipped < 0) break;
      pos = skipped;
    }
  }
  return data;
}

export function parseExtraDirectoryJson(jsonText: string): SchoolIndexEntry[] {
  const result: SchoolIndexEntry[] = [];
  if (jsonText.trim().length === 0) {
    return result;
  }
  try {
    const root = JSON.parse(jsonText) as ExtraDirectoryRootJson;
    if (!root || !Array.isArray(root.schools)) {
      return result;
    }
    for (const rawSchool of root.schools) {
      if (!rawSchool || typeof rawSchool.name !== 'string' || rawSchool.name.trim().length === 0) {
        continue;
      }
      const entry = new SchoolIndexEntry();
      entry.id = typeof rawSchool.id === 'string' ? rawSchool.id : '';
      entry.name = rawSchool.name;
      entry.initial = typeof rawSchool.initial === 'string' ? rawSchool.initial : '';
      entry.resourceFolder = typeof rawSchool.resourceFolder === 'string' ? rawSchool.resourceFolder : '';
      const rawAdapters = Array.isArray(rawSchool.adapters) ? rawSchool.adapters : [];
      for (const rawAdapter of rawAdapters) {
        if (!rawAdapter) {
          continue;
        }
        const adapter = new SchoolAdapterEntry();
        adapter.adapterId = typeof rawAdapter.adapterId === 'string' && rawAdapter.adapterId.length > 0
          ? rawAdapter.adapterId : entry.id;
        adapter.adapterName = typeof rawAdapter.adapterName === 'string' && rawAdapter.adapterName.length > 0
          ? rawAdapter.adapterName : entry.name;
        const catStr = typeof rawAdapter.category === 'string' ? rawAdapter.category : '';
        if (catStr === 'GENERAL_TOOL') {
          adapter.category = SchoolAdapterCategory.GeneralTool;
        } else if (catStr === 'POSTGRADUATE') {
          adapter.category = SchoolAdapterCategory.Postgraduate;
        } else {
          adapter.category = SchoolAdapterCategory.BachelorAndAssociate;
        }
        adapter.assetJsPath = typeof rawAdapter.assetJsPath === 'string' ? rawAdapter.assetJsPath : '';
        adapter.importUrl = typeof rawAdapter.importUrl === 'string' ? rawAdapter.importUrl : '';
        adapter.description = typeof rawAdapter.description === 'string' ? rawAdapter.description : '';
        adapter.maintainer = typeof rawAdapter.maintainer === 'string' ? rawAdapter.maintainer : '';
        adapter.repoSlug = typeof rawAdapter.repo === 'string' ? rawAdapter.repo : '';
        adapter.schoolId = entry.id;
        adapter.schoolName = entry.name;
        adapter.resourceFolder = entry.resourceFolder;
        entry.adapters.push(adapter);
      }
      if (entry.adapters.length > 0) {
        result.push(entry);
      }
    }
  } catch (_) {
  }
  return result;
}

export function mergeSchoolIndex(
  primary: SchoolIndexData,
  hotfixSchools: SchoolIndexEntry[] = [],
  extraSchools: SchoolIndexEntry[] = []
): SchoolIndexData {
  if (hotfixSchools.length === 0 && extraSchools.length === 0) {
    return primary;
  }
  const merged: SchoolIndexEntry[] = [];
  const seenIds: Set<string> = new Set<string>();
  const seenNames: Set<string> = new Set<string>();

  const appendUnique = (list: SchoolIndexEntry[]): void => {
    for (const s of list) {
      if (seenNames.has(s.name)) {
        continue;
      }
      const lowerId = s.id.trim().toLowerCase();
      if (lowerId.length > 0 && seenIds.has(lowerId)) {
        continue;
      }
      merged.push(s);
      seenNames.add(s.name);
      if (lowerId.length > 0) {
        seenIds.add(lowerId);
      }
    }
  };

  appendUnique(hotfixSchools);
  appendUnique(primary.schools);
  appendUnique(extraSchools);

  const out = new SchoolIndexData();
  out.protocolVersion = primary.protocolVersion;
  out.versionId = primary.versionId;
  out.schools = merged;
  out.isFromOnlineCache = primary.isFromOnlineCache;
  return out;
}

export function searchSchools(
  index: SchoolIndexData,
  query: string = '',
  categoryFilter: string = ''
): SchoolIndexEntry[] {
  const q = query.trim();
  const qLower = q.toLowerCase();
  const results: SchoolIndexEntry[] = [];

  for (const school of index.schools) {
    const usable = school.adapters.filter((a: SchoolAdapterEntry): boolean => {
      const aid = a.adapterId.trim().toUpperCase();
      return aid !== 'GENERAL_TOOL_01' && aid !== 'GENERAL_TOOL_02';
    });
    if (usable.length === 0) {
      continue;
    }

    let filteredAdapters: SchoolAdapterEntry[] = usable;
    if (categoryFilter === 'general') {
      filteredAdapters = usable.filter((a: SchoolAdapterEntry) => a.category === SchoolAdapterCategory.GeneralTool);
    } else if (categoryFilter === 'undergrad') {
      filteredAdapters = usable.filter((a: SchoolAdapterEntry) =>
        a.category === SchoolAdapterCategory.BachelorAndAssociate);
    } else if (categoryFilter === 'postgrad') {
      filteredAdapters = usable.filter((a: SchoolAdapterEntry) => a.category === SchoolAdapterCategory.Postgraduate);
    }
    if (filteredAdapters.length === 0) {
      continue;
    }

    if (qLower.length > 0) {
      const hit = school.name.toLowerCase().indexOf(qLower) >= 0 ||
        school.id.toLowerCase().indexOf(qLower) >= 0 ||
        (qLower.length === 1 && school.initial.trim().toLowerCase() === qLower) ||
        filteredAdapters.some((a: SchoolAdapterEntry): boolean =>
          a.adapterName.toLowerCase().indexOf(qLower) >= 0 ||
          a.description.toLowerCase().indexOf(qLower) >= 0 ||
          a.importUrl.toLowerCase().indexOf(qLower) >= 0);
      if (!hit) {
        continue;
      }
    }

    const item = new SchoolIndexEntry();
    item.id = school.id;
    item.name = school.name;
    item.initial = school.initial;
    item.resourceFolder = school.resourceFolder;
    item.adapters = filteredAdapters;
    results.push(item);
  }

  results.sort((a: SchoolIndexEntry, b: SchoolIndexEntry): number => {
    if (qLower.length === 0) {
      const ag = a.isGeneralGroup() ? 0 : 1;
      const bg = b.isGeneralGroup() ? 0 : 1;
      if (ag !== bg) return ag - bg;
    } else {
      const ap = a.name.toLowerCase().startsWith(qLower) ? 0 : 1;
      const bp = b.name.toLowerCase().startsWith(qLower) ? 0 : 1;
      if (ap !== bp) return ap - bp;

      const ai = a.id.toLowerCase() === qLower ? 0 : 1;
      const bi = b.id.toLowerCase() === qLower ? 0 : 1;
      if (ai !== bi) return ai - bi;
    }
    const badgeA = a.initialBadge();
    const badgeB = b.initialBadge();
    if (badgeA !== badgeB) {
      return badgeA < badgeB ? -1 : 1;
    }
    if (a.name !== b.name) {
      return a.name < b.name ? -1 : 1;
    }
    return 0;
  });

  return results;
}

export function loadBundledSchoolIndex(context?: common.UIAbilityContext): SchoolIndexData {
  if (cachedBasePrimary === null) {
    let primary = new SchoolIndexData();
    primary.protocolVersion = 2;
    primary.versionId = 'empty';
    let extras: SchoolIndexEntry[] = [];
    if (context !== undefined && context !== null) {
      try {
        const pbBytes = context.resourceManager.getRawFileContentSync('shiguang_school_index.pb');
        primary = decodeSchoolIndexProtobuf(pbBytes, false);
      } catch (_) {
      }
      try {
        const extraBytes = context.resourceManager.getRawFileContentSync('extra_schools_directory.json');
        const extraJson = decodeUtf8Slice(extraBytes, 0, extraBytes.length);
        extras = parseExtraDirectoryJson(extraJson);
      } catch (_) {
      }
    }
    if (primary.schools.length > 0 || extras.length > 0) {
      cachedBasePrimary = primary;
      cachedBaseExtras = extras;
    } else {
      return mergeSchoolIndex(primary, hotfixSchoolsProvider(), extras);
    }
  }
  return mergeSchoolIndex(cachedBasePrimary, hotfixSchoolsProvider(), cachedBaseExtras);
}
