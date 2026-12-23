export class JpegHeaderInfo {
  width: number = 0;
  height: number = 0;
  components: number = 3;
}

export class PngHeaderInfo {
  width: number = 0;
  height: number = 0;
}

class PreparedPdfPage {
  width: number = 0;
  height: number = 0;
  colorSpace: string = '/DeviceRGB';
  streamData: Uint8Array = new Uint8Array(0);
  isCmyk: boolean = false;
}

class PreparedPptxSlide {
  bytes: Uint8Array = new Uint8Array(0);
  extension: string = 'jpg';
  width: number = 0;
  height: number = 0;
}

class ZipEntryRecord {
  nameBytes: Uint8Array = new Uint8Array(0);
  dataBytes: Uint8Array = new Uint8Array(0);
  crc32: number = 0;
  localOffset: number = 0;
}

class PictureBox {
  offX: number = 0;
  offY: number = 0;
  cx: number = 0;
  cy: number = 0;
}

const PDF_TARGET_WIDTH_PT: number = 720;
const PPTX_DEFAULT_HEIGHT_EMU: number = 6858000;
const PPTX_DEFAULT_WIDTH_EMU: number = 12192000;
const PPTX_MIN_WIDTH_EMU: number = 6858000;
const PPTX_MAX_WIDTH_EMU: number = 18288000;

function encodeUtf8Bytes(text: string): Uint8Array {
  const bytes: number[] = [];
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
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

function encodeLatin1Bytes(text: string): Uint8Array {
  const out = new Uint8Array(text.length);
  for (let i = 0; i < text.length; i++) {
    out[i] = text.charCodeAt(i) & 0xff;
  }
  return out;
}

const CRC32_TABLE: Uint32Array = (() => {
  const table = new Uint32Array(256);
  for (let i = 0; i < 256; i++) {
    let c = i;
    for (let k = 0; k < 8; k++) {
      c = (c & 1) !== 0 ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
    table[i] = c >>> 0;
  }
  return table;
})();

function crc32Bytes(data: Uint8Array): number {
  let crc = 0xffffffff;
  for (let i = 0; i < data.length; i++) {
    crc = CRC32_TABLE[(crc ^ data[i]) & 0xff] ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

export function detectImageExtension(bytes: Uint8Array): string {
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return '.jpg';
  }
  if (bytes.length >= 8 &&
    bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47 &&
    bytes[4] === 0x0d && bytes[5] === 0x0a && bytes[6] === 0x1a && bytes[7] === 0x0a) {
    return '.png';
  }
  if (bytes.length >= 12 &&
    bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
    bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) {
    return '.webp';
  }
  return '.jpg';
}

export function tryReadJpegHeader(bytes: Uint8Array): JpegHeaderInfo | null {
  if (bytes.length < 4 || bytes[0] !== 0xff || bytes[1] !== 0xd8) {
    return null;
  }
  let offset = 2;
  while (offset + 1 < bytes.length) {
    if (bytes[offset] !== 0xff) {
      offset++;
      continue;
    }
    while (offset < bytes.length && bytes[offset] === 0xff) {
      offset++;
    }
    if (offset >= bytes.length) {
      break;
    }
    const marker = bytes[offset++];
    if (marker === 0xd9 || marker === 0xda) {
      break;
    }
    if (marker === 0x01 || (marker >= 0xd0 && marker <= 0xd8)) {
      continue;
    }
    if (offset + 2 > bytes.length) {
      break;
    }
    const segLen = (bytes[offset] << 8) | bytes[offset + 1];
    if (segLen < 2 || offset + segLen > bytes.length) {
      break;
    }
    const isSof = marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 && marker !== 0xcc;
    if (isSof && segLen >= 8) {
      const height = (bytes[offset + 3] << 8) | bytes[offset + 4];
      const width = (bytes[offset + 5] << 8) | bytes[offset + 6];
      const components = bytes[offset + 7];
      if (width > 0 && height > 0) {
        const info = new JpegHeaderInfo();
        info.width = width;
        info.height = height;
        info.components = components;
        return info;
      }
      return null;
    }
    offset += segLen;
  }
  return null;
}

export function tryReadPngHeader(bytes: Uint8Array): PngHeaderInfo | null {
  if (bytes.length < 24) {
    return null;
  }
  if (bytes[0] !== 0x89 || bytes[1] !== 0x50 || bytes[2] !== 0x4e || bytes[3] !== 0x47 ||
    bytes[4] !== 0x0d || bytes[5] !== 0x0a || bytes[6] !== 0x1a || bytes[7] !== 0x0a) {
    return null;
  }
  if (bytes[12] !== 0x49 || bytes[13] !== 0x48 || bytes[14] !== 0x44 || bytes[15] !== 0x52) {
    return null;
  }
  const width = ((bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19]) >>> 0;
  const height = ((bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23]) >>> 0;
  if (width <= 0 || height <= 0) {
    return null;
  }
  const info = new PngHeaderInfo();
  info.width = width;
  info.height = height;
  return info;
}

function concatChunks(chunks: Uint8Array[]): Uint8Array {
  let total = 0;
  for (let i = 0; i < chunks.length; i++) {
    total += chunks[i].length;
  }
  const out = new Uint8Array(total);
  let pos = 0;
  for (let i = 0; i < chunks.length; i++) {
    out.set(chunks[i], pos);
    pos += chunks[i].length;
  }
  return out;
}

function formatPt(value: number): string {
  const rounded = Math.round(value * 100) / 100;
  return `${rounded}`;
}

export function buildPdfBytes(pages: Uint8Array[]): Uint8Array {
  const prepared: PreparedPdfPage[] = [];
  for (let i = 0; i < pages.length; i++) {
    const raw = pages[i];
    if (raw === undefined || raw === null || raw.length === 0) {
      continue;
    }
    const jpg = tryReadJpegHeader(raw);
    if (jpg !== null) {
      const p = new PreparedPdfPage();
      p.width = jpg.width;
      p.height = jpg.height;
      p.colorSpace = jpg.components === 1 ? '/DeviceGray' : (jpg.components === 4 ? '/DeviceCMYK' : '/DeviceRGB');
      p.streamData = raw;
      p.isCmyk = jpg.components === 4;
      prepared.push(p);
    }
  }
  if (prepared.length === 0) {
    throw new Error('没有可写入 PDF 的有效 JPEG 幻灯片图片');
  }

  const totalObjects = 2 + prepared.length * 3;
  const offsets: number[] = new Array<number>(totalObjects + 1).fill(0);
  const chunks: Uint8Array[] = [];
  let cursor = 0;

  const pushBytes = (b: Uint8Array): void => {
    chunks.push(b);
    cursor += b.length;
  };
  const pushAscii = (text: string): void => {
    pushBytes(encodeLatin1Bytes(text));
  };

  pushAscii('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n');

  offsets[1] = cursor;
  pushAscii('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');

  offsets[2] = cursor;
  const kidRefs: string[] = [];
  for (let i = 0; i < prepared.length; i++) {
    kidRefs.push(`${5 + i * 3} 0 R`);
  }
  pushAscii(`2 0 obj\n<< /Type /Pages /Count ${prepared.length} /Kids [${kidRefs.join(' ')}] >>\nendobj\n`);

  for (let i = 0; i < prepared.length; i++) {
    const page = prepared[i];
    const imgObj = 3 + i * 3;
    const contentObj = 4 + i * 3;
    const pageObj = 5 + i * 3;
    const wStr = formatPt(PDF_TARGET_WIDTH_PT);
    const hStr = formatPt((PDF_TARGET_WIDTH_PT * page.height) / page.width);

    offsets[imgObj] = cursor;
    const decodeEntry = page.isCmyk ? ' /Decode [1 0 1 0 1 0 1 0]' : '';
    pushAscii(
      `${imgObj} 0 obj\n` +
      `<< /Type /XObject /Subtype /Image /Width ${page.width} /Height ${page.height} ` +
      `/ColorSpace ${page.colorSpace} /BitsPerComponent 8 /Filter /DCTDecode${decodeEntry} ` +
      `/Length ${page.streamData.length} >>\nstream\n`
    );
    pushBytes(page.streamData);
    pushAscii('\nendstream\nendobj\n');

    const contentText = `q\n${wStr} 0 0 ${hStr} 0 0 cm\n/Im0 Do\nQ\n`;
    const contentBytes = encodeLatin1Bytes(contentText);
    offsets[contentObj] = cursor;
    pushAscii(`${contentObj} 0 obj\n<< /Length ${contentBytes.length} >>\nstream\n`);
    pushBytes(contentBytes);
    pushAscii('endstream\nendobj\n');

    offsets[pageObj] = cursor;
    pushAscii(
      `${pageObj} 0 obj\n` +
      `<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${wStr} ${hStr}] ` +
      `/Resources << /ProcSet [/PDF /ImageB /ImageC /ImageI] /XObject << /Im0 ${imgObj} 0 R >> >> ` +
      `/Contents ${contentObj} 0 R >>\nendobj\n`
    );
  }

  const xrefOffset = cursor;
  pushAscii(`xref\n0 ${totalObjects + 1}\n`);
  pushAscii('0000000000 65535 f \n');
  for (let obj = 1; obj <= totalObjects; obj++) {
    pushAscii(`${`${offsets[obj]}`.padStart(10, '0')} 00000 n \n`);
  }
  pushAscii(`trailer\n<< /Size ${totalObjects + 1} /Root 1 0 R >>\nstartxref\n${xrefOffset}\n%%EOF\n`);

  return concatChunks(chunks);
}

function escapeXml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}

function clampNumber(val: number, min: number, max: number): number {
  if (val < min) return min;
  if (val > max) return max;
  return val;
}

function fitPicture(imgW: number, imgH: number, canvasCx: number, canvasCy: number): PictureBox {
  const box = new PictureBox();
  if (imgW <= 0 || imgH <= 0) {
    box.cx = canvasCx;
    box.cy = canvasCy;
    return box;
  }
  const imgAspect = imgW / imgH;
  const canvasAspect = canvasCx / canvasCy;
  if (Math.abs(imgAspect - canvasAspect) <= 0.005) {
    box.cx = canvasCx;
    box.cy = canvasCy;
    return box;
  }
  if (imgAspect > canvasAspect) {
    box.cx = canvasCx;
    box.cy = clampNumber(Math.round(canvasCx / imgAspect), 1, canvasCy);
    box.offY = Math.floor((canvasCy - box.cy) / 2);
    return box;
  }
  box.cx = clampNumber(Math.round(canvasCy * imgAspect), 1, canvasCx);
  box.cy = canvasCy;
  box.offX = Math.floor((canvasCx - box.cx) / 2);
  return box;
}

function buildContentTypesXml(slideCount: number, hasJpg: boolean, hasPng: boolean): string {
  const parts: string[] = [
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">',
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>',
    '<Default Extension="xml" ContentType="application/xml"/>'
  ];
  if (hasJpg) {
    parts.push('<Default Extension="jpg" ContentType="image/jpeg"/>');
  }
  if (hasPng) {
    parts.push('<Default Extension="png" ContentType="image/png"/>');
  }
  parts.push(
    '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>',
    '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>',
    '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>',
    '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>',
    '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>',
    '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
  );
  for (let i = 1; i <= slideCount; i++) {
    parts.push(`<Override PartName="/ppt/slides/slide${i}.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>`);
  }
  parts.push('</Types>');
  return parts.join('');
}

function buildCorePropsXml(safeTitle: string, isoUtc: string): string {
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
    `<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">` +
    `<dc:title>${safeTitle}</dc:title><dc:creator>UniversityToDo</dc:creator>` +
    `<dcterms:created xsi:type="dcterms:W3CDTF">${isoUtc}</dcterms:created>` +
    `<dcterms:modified xsi:type="dcterms:W3CDTF">${isoUtc}</dcterms:modified></cp:coreProperties>`;
}

function buildAppPropsXml(slideCount: number): string {
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
    `<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">` +
    `<Application>UniversityToDo</Application><Slides>${slideCount}</Slides></Properties>`;
}

function buildPresentationXml(slideCount: number, cx: number, cy: number): string {
  const parts: string[] = [
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
    '<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" saveSubsetFonts="1">',
    '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst><p:sldIdLst>'
  ];
  for (let i = 0; i < slideCount; i++) {
    parts.push(`<p:sldId id="${256 + i}" r:id="rId${i + 2}"/>`);
  }
  parts.push(`</p:sldIdLst><p:sldSz cx="${cx}" cy="${cy}"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>`);
  return parts.join('');
}

function buildPresentationRelsXml(slideCount: number): string {
  const parts: string[] = [
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">',
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>'
  ];
  for (let i = 0; i < slideCount; i++) {
    parts.push(`<Relationship Id="rId${i + 2}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide${i + 1}.xml"/>`);
  }
  parts.push('</Relationships>');
  return parts.join('');
}

function buildSlideRelsXml(mediaFile: string): string {
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
    `<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">` +
    `<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>` +
    `<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/${mediaFile}"/>` +
    `</Relationships>`;
}

function buildSlideXml(slideNum: number, box: PictureBox): string {
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
    `<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">` +
    `<p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>` +
    `<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>` +
    `<p:pic><p:nvPicPr><p:cNvPr id="2" name="Slide ${slideNum}"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>` +
    `<p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>` +
    `<p:spPr><a:xfrm><a:off x="${box.offX}" y="${box.offY}"/><a:ext cx="${box.cx}" cy="${box.cy}"/></a:xfrm>` +
    `<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic></p:spTree></p:cSld>` +
    `<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>`;
}

const ROOT_RELS_XML: string =
  '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
  '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' +
  '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>' +
  '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>' +
  '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>' +
  '</Relationships>';

const SLIDE_MASTER_XML: string =
  '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
  '<p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">' +
  '<p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>' +
  '<p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>' +
  '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld>' +
  '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>' +
  '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst></p:sldMaster>';

const SLIDE_MASTER_RELS_XML: string =
  '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
  '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' +
  '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>' +
  '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>' +
  '</Relationships>';

const SLIDE_LAYOUT_XML: string =
  '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
  '<p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="blank" preserve="1">' +
  '<p:cSld name="Blank"><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>' +
  '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld>' +
  '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>';

const SLIDE_LAYOUT_RELS_XML: string =
  '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
  '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' +
  '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>' +
  '</Relationships>';

const THEME_XML: string =
  '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
  '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Office Theme"><a:themeElements>' +
  '<a:clrScheme name="Office"><a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1>' +
  '<a:dk2><a:srgbClr val="1F497D"/></a:dk2><a:lt2><a:srgbClr val="EEECE1"/></a:lt2>' +
  '<a:accent1><a:srgbClr val="4F81BD"/></a:accent1><a:accent2><a:srgbClr val="C0504D"/></a:accent2>' +
  '<a:accent3><a:srgbClr val="9BBB59"/></a:accent3><a:accent4><a:srgbClr val="8064A2"/></a:accent4>' +
  '<a:accent5><a:srgbClr val="4BACC6"/></a:accent5><a:accent6><a:srgbClr val="F79646"/></a:accent6>' +
  '<a:hlink><a:srgbClr val="0000FF"/></a:hlink><a:folHlink><a:srgbClr val="800080"/></a:folHlink></a:clrScheme>' +
  '<a:fontScheme name="Office"><a:majorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>' +
  '<a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme>' +
  '<a:fmtScheme name="Office"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst>' +
  '<a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="25400"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="38100"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst>' +
  '<a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>' +
  '<a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst>' +
  '</a:fmtScheme></a:themeElements></a:theme>';

function writeUint16LE(buf: Uint8Array, offset: number, val: number): void {
  buf[offset] = val & 0xff;
  buf[offset + 1] = (val >>> 8) & 0xff;
}

function writeUint32LE(buf: Uint8Array, offset: number, val: number): void {
  buf[offset] = val & 0xff;
  buf[offset + 1] = (val >>> 8) & 0xff;
  buf[offset + 2] = (val >>> 16) & 0xff;
  buf[offset + 3] = (val >>> 24) & 0xff;
}

function buildStoredZip(entries: ZipEntryRecord[]): Uint8Array {
  const chunks: Uint8Array[] = [];
  let cursor = 0;

  for (let i = 0; i < entries.length; i++) {
    const e = entries[i];
    e.localOffset = cursor;
    const localHeader = new Uint8Array(30);
    writeUint32LE(localHeader, 0, 0x04034b50);
    writeUint16LE(localHeader, 4, 20);
    writeUint16LE(localHeader, 6, 0x0800);
    writeUint16LE(localHeader, 8, 0);
    writeUint16LE(localHeader, 10, 0);
    writeUint16LE(localHeader, 12, 0);
    writeUint32LE(localHeader, 14, e.crc32);
    writeUint32LE(localHeader, 18, e.dataBytes.length);
    writeUint32LE(localHeader, 22, e.dataBytes.length);
    writeUint16LE(localHeader, 26, e.nameBytes.length);
    writeUint16LE(localHeader, 28, 0);

    chunks.push(localHeader, e.nameBytes, e.dataBytes);
    cursor += localHeader.length + e.nameBytes.length + e.dataBytes.length;
  }

  const centralStart = cursor;
  let centralSize = 0;
  for (let i = 0; i < entries.length; i++) {
    const e = entries[i];
    const cd = new Uint8Array(46);
    writeUint32LE(cd, 0, 0x02014b50);
    writeUint16LE(cd, 4, 20);
    writeUint16LE(cd, 6, 20);
    writeUint16LE(cd, 8, 0x0800);
    writeUint16LE(cd, 10, 0);
    writeUint16LE(cd, 12, 0);
    writeUint16LE(cd, 14, 0);
    writeUint32LE(cd, 16, e.crc32);
    writeUint32LE(cd, 20, e.dataBytes.length);
    writeUint32LE(cd, 24, e.dataBytes.length);
    writeUint16LE(cd, 28, e.nameBytes.length);
    writeUint16LE(cd, 30, 0);
    writeUint16LE(cd, 32, 0);
    writeUint16LE(cd, 34, 0);
    writeUint16LE(cd, 36, 0);
    writeUint32LE(cd, 38, 0);
    writeUint32LE(cd, 42, e.localOffset);

    chunks.push(cd, e.nameBytes);
    centralSize += cd.length + e.nameBytes.length;
  }

  const eocd = new Uint8Array(22);
  writeUint32LE(eocd, 0, 0x06054b50);
  writeUint16LE(eocd, 4, 0);
  writeUint16LE(eocd, 6, 0);
  writeUint16LE(eocd, 8, entries.length);
  writeUint16LE(eocd, 10, entries.length);
  writeUint32LE(eocd, 12, centralSize);
  writeUint32LE(eocd, 16, centralStart);
  writeUint16LE(eocd, 20, 0);
  chunks.push(eocd);

  return concatChunks(chunks);
}

export function buildPptxBytes(pages: Uint8Array[], title: string = '雨课堂历史课件'): Uint8Array {
  const prepared: PreparedPptxSlide[] = [];
  for (let i = 0; i < pages.length; i++) {
    const raw = pages[i];
    if (raw === undefined || raw === null || raw.length === 0) {
      continue;
    }
    const jpg = tryReadJpegHeader(raw);
    if (jpg !== null) {
      const s = new PreparedPptxSlide();
      s.bytes = raw;
      s.extension = 'jpg';
      s.width = jpg.width;
      s.height = jpg.height;
      prepared.push(s);
      continue;
    }
    const png = tryReadPngHeader(raw);
    if (png !== null) {
      const s = new PreparedPptxSlide();
      s.bytes = raw;
      s.extension = 'png';
      s.width = png.width;
      s.height = png.height;
      prepared.push(s);
    }
  }
  if (prepared.length === 0) {
    throw new Error('没有可写入 PPTX 的有效幻灯片图片');
  }

  const first = prepared[0];
  const slideCy = PPTX_DEFAULT_HEIGHT_EMU;
  const slideCx = first.width > 0 && first.height > 0
    ? clampNumber(Math.round((slideCy * first.width) / first.height), PPTX_MIN_WIDTH_EMU, PPTX_MAX_WIDTH_EMU)
    : PPTX_DEFAULT_WIDTH_EMU;

  const safeTitle = escapeXml(title.trim().length > 0 ? title.trim() : '雨课堂历史课件');
  const isoUtc = new Date().toISOString().replace(/\.\d{3}Z$/, 'Z');

  let hasJpg = false;
  let hasPng = false;
  for (let i = 0; i < prepared.length; i++) {
    if (prepared[i].extension === 'jpg') hasJpg = true;
    else if (prepared[i].extension === 'png') hasPng = true;
  }

  const entries: ZipEntryRecord[] = [];
  const addText = (path: string, content: string): void => {
    const rec = new ZipEntryRecord();
    rec.nameBytes = encodeUtf8Bytes(path);
    rec.dataBytes = encodeUtf8Bytes(content);
    rec.crc32 = crc32Bytes(rec.dataBytes);
    entries.push(rec);
  };
  const addBinary = (path: string, data: Uint8Array): void => {
    const rec = new ZipEntryRecord();
    rec.nameBytes = encodeUtf8Bytes(path);
    rec.dataBytes = data;
    rec.crc32 = crc32Bytes(data);
    entries.push(rec);
  };

  addText('[Content_Types].xml', buildContentTypesXml(prepared.length, hasJpg, hasPng));
  addText('_rels/.rels', ROOT_RELS_XML);
  addText('docProps/core.xml', buildCorePropsXml(safeTitle, isoUtc));
  addText('docProps/app.xml', buildAppPropsXml(prepared.length));
  addText('ppt/presentation.xml', buildPresentationXml(prepared.length, slideCx, slideCy));
  addText('ppt/_rels/presentation.xml.rels', buildPresentationRelsXml(prepared.length));
  addText('ppt/slideMasters/slideMaster1.xml', SLIDE_MASTER_XML);
  addText('ppt/slideMasters/_rels/slideMaster1.xml.rels', SLIDE_MASTER_RELS_XML);
  addText('ppt/slideLayouts/slideLayout1.xml', SLIDE_LAYOUT_XML);
  addText('ppt/slideLayouts/_rels/slideLayout1.xml.rels', SLIDE_LAYOUT_RELS_XML);
  addText('ppt/theme/theme1.xml', THEME_XML);

  for (let i = 0; i < prepared.length; i++) {
    const num = i + 1;
    const slide = prepared[i];
    const mediaFile = `image${num}.${slide.extension}`;
    addBinary(`ppt/media/${mediaFile}`, slide.bytes);
    addText(`ppt/slides/_rels/slide${num}.xml.rels`, buildSlideRelsXml(mediaFile));
    const box = fitPicture(slide.width, slide.height, slideCx, slideCy);
    addText(`ppt/slides/slide${num}.xml`, buildSlideXml(num, box));
  }

  return buildStoredZip(entries);
}
