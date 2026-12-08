const fs = require('fs');
const path = require('path');
const assert = require('assert');

const ROOT = path.resolve(__dirname, '..');

function readText(relPath) {
  return fs.readFileSync(path.join(ROOT, relPath), 'utf8');
}

function parseColor(hex) {
  const s = hex.trim().replace(/^#/, '');
  let a = 1;
  let r;
  let g;
  let b;
  if (s.length === 8) {
    a = parseInt(s.slice(0, 2), 16) / 255;
    r = parseInt(s.slice(2, 4), 16);
    g = parseInt(s.slice(4, 6), 16);
    b = parseInt(s.slice(6, 8), 16);
  } else if (s.length === 6) {
    r = parseInt(s.slice(0, 2), 16);
    g = parseInt(s.slice(2, 4), 16);
    b = parseInt(s.slice(4, 6), 16);
  } else {
    throw new Error(`Unsupported color format: ${hex}`);
  }
  return { r, g, b, a };
}

function compositeOver(fg, bg) {
  const a = fg.a;
  return {
    r: fg.r * a + bg.r * (1 - a),
    g: fg.g * a + bg.g * (1 - a),
    b: fg.b * a + bg.b * (1 - a),
    a: 1
  };
}

function compHex(fgHex, bgHex) {
  const fg = parseColor(fgHex);
  const bg = parseColor(bgHex);
  assert.strictEqual(bg.a, 1, `Background must be opaque when compositing: ${bgHex}`);
  const out = compositeOver(fg, bg);
  const toHex = (n) => Math.round(n).toString(16).padStart(2, '0').toUpperCase();
  return `#${toHex(out.r)}${toHex(out.g)}${toHex(out.b)}`;
}

function toLinear(channel) {
  const v = channel / 255;
  return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
}

function relativeLuminance(color) {
  return 0.2126 * toLinear(color.r) + 0.7152 * toLinear(color.g) + 0.0722 * toLinear(color.b);
}

function contrastRatio(fgHex, bgHex, extraOpacity = 1) {
  const bg = parseColor(bgHex);
  assert.strictEqual(bg.a, 1, `Effective background must be opaque: ${bgHex}`);
  const fg = parseColor(fgHex);
  fg.a *= extraOpacity;
  const effectiveFg = compositeOver(fg, bg);
  const l1 = relativeLuminance(effectiveFg);
  const l2 = relativeLuminance(bg);
  return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
}

function extractThemeColors(themeSrc) {
  const colors = {};
  const re = /static\s+readonly\s+(\w+)\s*:\s*string\s*=\s*'(#[0-9A-Fa-f]{6,8})'/g;
  let m;
  while ((m = re.exec(themeSrc)) !== null) {
    colors[m[1]] = m[2];
  }
  return colors;
}

function extractGlassHexPair(glassSrc, fnName) {
  const re = new RegExp(`export\\s+function\\s+${fnName}\\([^)]*\\)[\\s\\S]*?if\\s*\\(immersive\\)\\s*\\{\\s*return\\s+dark\\s*\\?\\s*'(#[0-9A-Fa-f]{6,8})'\\s*:\\s*'(#[0-9A-Fa-f]{6,8})'`, 'm');
  const m = re.exec(glassSrc);
  assert.ok(m, `Could not parse ${fnName} immersive colors from Glass.ets`);
  return { dark: m[1], light: m[2] };
}

function extractSoftAccentSolid(glassSrc) {
  const re = /export\s+function\s+softAccentGlassBg\([^)]*\)[\s\S]*?\}\s*return\s+dark\s*\?\s*'(#[0-9A-Fa-f]{6,8})'\s*:\s*'(#[0-9A-Fa-f]{6,8})'/m;
  const m = re.exec(glassSrc);
  assert.ok(m, 'Could not parse softAccentGlassBg solid colors from Glass.ets');
  return { dark: m[1], light: m[2] };
}

function extractPageGradients(glassSrc) {
  const re = /if\s*\(immersive\)\s*\{\s*return\s+dark\s*\?\s*(\[[^\n]+\])\s*:\s*(\[[^\n]+\])/m;
  const m = re.exec(glassSrc);
  assert.ok(m, 'Could not parse pageGradientColors from Glass.ets');
  const hexes = (block) => [...block.matchAll(/'(#[0-9A-Fa-f]{6})'/g)].map((x) => x[1]);
  return { dark: hexes(m[1]), light: hexes(m[2]) };
}

function extractCoursePalettes(src) {
  const extractList = (name) => {
    const re = new RegExp(`const\\s+${name}[^=]*=\\s*\\[([\\s\\S]*?)\\];`);
    const m = re.exec(src);
    assert.ok(m, `Could not parse ${name} from CourseColor.ets`);
    const out = [];
    const itemRe = /new\s+CoursePalette\(\s*'(#[0-9A-Fa-f]{6})'\s*,\s*'(#[0-9A-Fa-f]{6})'\s*,\s*'(#[0-9A-Fa-f]{6})'\s*\)/g;
    let im;
    while ((im = itemRe.exec(m[1])) !== null) {
      out.push({ fill: im[1], accent: im[2], text: im[3] });
    }
    assert.strictEqual(out.length, 8, `${name} must contain 8 palettes`);
    return out;
  };
  return { light: extractList('LIGHT_PALETTES'), dark: extractList('DARK_PALETTES') };
}

const themeSrc = readText('entry/src/main/ets/view/Theme.ets');
const glassSrc = readText('entry/src/main/ets/view/Glass.ets');
const courseColorSrc = readText('entry/src/main/ets/service/CourseColor.ets');
const courseWidgetSrc = readText('entry/src/main/ets/form/pages/CourseWidgetCard.ets');
const todoWidgetSrc = readText('entry/src/main/ets/form/pages/TodoWidgetCard.ets');

const T = extractThemeColors(themeSrc);
const G = {
  card: extractGlassHexPair(glassSrc, 'cardBg'),
  nav: extractGlassHexPair(glassSrc, 'navBg'),
  sheet: extractGlassHexPair(glassSrc, 'sheetBg'),
  subSurface: extractGlassHexPair(glassSrc, 'subSurfaceBg'),
  control: extractGlassHexPair(glassSrc, 'controlBg'),
  softAccent: extractGlassHexPair(glassSrc, 'softAccentGlassBg'),
  softAccentSolid: extractSoftAccentSolid(glassSrc),
  toast: extractGlassHexPair(glassSrc, 'toastGlassBg'),
  gradients: extractPageGradients(glassSrc)
};
const C = extractCoursePalettes(courseColorSrc);

let minBodyRatio = Infinity;
let maxBodyRatio = 0;
let checkedCount = 0;

function assertContrast(label, fgHex, bgHex, minRequired, extraOpacity = 1) {
  const ratio = contrastRatio(fgHex, bgHex, extraOpacity);
  checkedCount++;
  if (minRequired >= 4.5) {
    if (ratio < minBodyRatio) minBodyRatio = ratio;
    if (ratio > maxBodyRatio) maxBodyRatio = ratio;
  }
  assert.ok(
    ratio > minRequired,
    `${label}: contrast ${ratio.toFixed(2)}:1 must be > ${minRequired}:1 (fg=${fgHex}, bg=${bgHex})`
  );
}

// 1. Theme.ets Solid Mode (Light & Dark)
for (const bg of [T.surface, T.background, T.surfaceSub, T.pageBg]) {
  assertContrast('Light text', T.text, bg, 4.5);
  assertContrast('Light secondary', T.secondary, bg, 4.5);
  assertContrast('Light tertiary', T.tertiary, bg, 4.5);
  assertContrast('Light accent', T.accent, bg, 4.5);
  assertContrast('Light overdue', T.overdue, bg, 4.5);
  assertContrast('Light success', T.success, bg, 4.5);
  assertContrast('Light water', T.water, bg, 4.5);
  assertContrast('Light star', T.star, bg, 4.5);
}

for (const bg of [T.pageBgDark, T.surfaceDark, T.backgroundDark, T.surfaceSubDark]) {
  assertContrast('Dark text', T.textDark, bg, 4.5);
  assertContrast('Dark secondary', T.secondaryDark, bg, 4.5);
  assertContrast('Dark tertiary', T.tertiaryDark, bg, 4.5);
  assertContrast('Dark accentDark', T.accentDark, bg, 4.5);
  assertContrast('Dark overdueDark', T.overdueDark, bg, 4.5);
  assertContrast('Dark successDark', T.successDark, bg, 4.5);
  assertContrast('Dark waterDark', T.waterDark, bg, 4.5);
  assertContrast('Dark starDark', T.starDark, bg, 4.5);
}

// 2. Solid button fills with White / Dark text
assertContrast('White on accentFill Light', '#FFFFFF', T.accentFill, 4.5);
assertContrast('White on accentFill Dark', '#FFFFFF', T.accentFillDark, 4.5);
assertContrast('White on successFill Light', '#FFFFFF', T.successFill, 4.5);
assertContrast('White on successFill Dark', '#FFFFFF', T.successFillDark, 4.5);
assertContrast('White on overdueFill Light', '#FFFFFF', T.overdueFill, 4.5);
assertContrast('White on overdueFill Dark', '#FFFFFF', T.overdueFillDark, 4.5);
assertContrast('White on waterFill Light', '#FFFFFF', T.waterFill, 4.5);
assertContrast('White on waterFill Dark', '#FFFFFF', T.waterFillDark, 4.5);
assertContrast('White on starFill Light', '#FFFFFF', T.starFill, 4.5);
assertContrast('White on starFill Dark', '#FFFFFF', T.starFillDark, 4.5);
assertContrast('White on warningText Light', '#FFFFFF', T.warningText, 4.5);
assertContrast('Dark ink on warningTextDark', '#1B1B1B', T.warningTextDark, 4.5);

// 3. Soft Badges, Alerts & Platform Chips
assertContrast('Light onAccentSoft on accentSoft', T.onAccentSoft, T.accentSoft, 4.5);
assertContrast('Light accent on accentSoft', T.accent, T.accentSoft, 4.5);
assertContrast('Dark onAccentSoftDark on accentSoftDark', T.onAccentSoftDark, T.accentSoftDark, 4.5);
assertContrast('Dark accentDark on accentSoftDark', T.accentDark, T.accentSoftDark, 4.5);
assertContrast('Light accent on softAccentSolid', T.accent, G.softAccentSolid.light, 4.5);
assertContrast('Dark accentDark on softAccentSolid', T.accentDark, G.softAccentSolid.dark, 4.5);
assertContrast('Light success on successSoft', T.success, T.successSoft, 4.5);
assertContrast('Dark successDark on successSoftDark', T.successDark, T.successSoftDark, 4.5);
assertContrast('Light overdue on overdueSoft', T.overdue, T.overdueSoft, 4.5);
assertContrast('Dark overdueDark on overdueSoftDark', T.overdueDark, T.overdueSoftDark, 4.5);
assertContrast('Light warningText on warningBackground', T.warningText, T.warningBackground, 4.5);
assertContrast('Dark warningTextDark on warningBackgroundDark', T.warningTextDark, T.warningBackgroundDark, 4.5);
assertContrast('Light warningBorder icon/bar', T.warningBorder, T.surface, 3.0);
assertContrast('Dark warningBorderDark icon/bar', T.warningBorderDark, T.surfaceDark, 3.0);

// 4. Immersive Glass & Wallpaper Mode
const lightWallpapers = [...G.gradients.light, '#404040', '#000000'];
for (const wp of lightWallpapers) {
  for (const [layerName, layerHex] of [
    ['card', G.card.light],
    ['nav', G.nav.light],
    ['sheet', G.sheet.light],
    ['subSurface', G.subSurface.light],
    ['control', G.control.light]
  ]) {
    const eff = compHex(layerHex, wp);
    assertContrast(`Immersive Light ${layerName} (${wp}) text`, T.text, eff, 4.5);
    assertContrast(`Immersive Light ${layerName} (${wp}) secondary`, T.secondary, eff, 4.5);
    assertContrast(`Immersive Light ${layerName} (${wp}) tertiary`, T.tertiary, eff, 4.5);
    assertContrast(`Immersive Light ${layerName} (${wp}) accent`, T.accent, eff, 4.5);
    assertContrast(`Immersive Light ${layerName} (${wp}) overdue`, T.overdue, eff, 4.5);
    assertContrast(`Immersive Light ${layerName} (${wp}) success`, T.success, eff, 4.5);
    assertContrast(`Immersive Light ${layerName} (${wp}) water`, T.water, eff, 4.5);
    assertContrast(`Immersive Light ${layerName} (${wp}) star`, T.star, eff, 4.5);
  }
  const cardEff = compHex(G.card.light, wp);
  assertContrast(`Immersive Light ykt (${wp})`, T.yktFg, compHex(T.yktBg, cardEff), 4.5);
  assertContrast(`Immersive Light chaoxing (${wp})`, T.chaoxingFg, compHex(T.chaoxingBg, cardEff), 4.5);
  assertContrast(`Immersive Light pigai (${wp})`, T.pigaiFg, compHex(T.pigaiBg, cardEff), 4.5);
  assertContrast(`Immersive Light manual (${wp})`, T.manualFg, compHex(T.manualBg, cardEff), 4.5);

  const softEff = compHex(G.softAccent.light, wp);
  assertContrast(`Immersive Light softAccent (${wp}) onAccentSoft`, T.onAccentSoft, softEff, 4.5);
  assertContrast(`Immersive Light softAccent (${wp}) accent`, T.accent, softEff, 4.5);
  assertContrast(`Immersive Light softAccent (${wp}) water`, T.water, softEff, 4.5);
  assertContrast(`Immersive Light softAccent (${wp}) star`, T.star, softEff, 4.5);
}

const darkWallpapers = [...G.gradients.dark, '#808080', '#FFFFFF'];
for (const wp of darkWallpapers) {
  for (const [layerName, layerHex] of [
    ['card', G.card.dark],
    ['nav', G.nav.dark],
    ['sheet', G.sheet.dark],
    ['subSurface', G.subSurface.dark],
    ['control', G.control.dark]
  ]) {
    const eff = compHex(layerHex, wp);
    assertContrast(`Immersive Dark ${layerName} (${wp}) text`, T.textDark, eff, 4.5);
    assertContrast(`Immersive Dark ${layerName} (${wp}) secondary`, T.secondaryDark, eff, 4.5);
    assertContrast(`Immersive Dark ${layerName} (${wp}) tertiary`, T.tertiaryDark, eff, 4.5);
    assertContrast(`Immersive Dark ${layerName} (${wp}) accentDark`, T.accentDark, eff, 4.5);
    assertContrast(`Immersive Dark ${layerName} (${wp}) overdueDark`, T.overdueDark, eff, 4.5);
    assertContrast(`Immersive Dark ${layerName} (${wp}) successDark`, T.successDark, eff, 4.5);
    assertContrast(`Immersive Dark ${layerName} (${wp}) waterDark`, T.waterDark, eff, 4.5);
    assertContrast(`Immersive Dark ${layerName} (${wp}) starDark`, T.starDark, eff, 4.5);
  }
  const cardEff = compHex(G.card.dark, wp);
  assertContrast(`Immersive Dark ykt (${wp})`, T.yktFgDark, compHex(T.yktBgDark, cardEff), 4.5);
  assertContrast(`Immersive Dark chaoxing (${wp})`, T.chaoxingFgDark, compHex(T.chaoxingBgDark, cardEff), 4.5);
  assertContrast(`Immersive Dark pigai (${wp})`, T.pigaiFgDark, compHex(T.pigaiBgDark, cardEff), 4.5);
  assertContrast(`Immersive Dark manual (${wp})`, T.manualFgDark, compHex(T.manualBgDark, cardEff), 4.5);

  const softEff = compHex(G.softAccent.dark, wp);
  assertContrast(`Immersive Dark softAccent (${wp}) onAccentSoftDark`, T.onAccentSoftDark, softEff, 4.5);
  assertContrast(`Immersive Dark softAccent (${wp}) accentDark`, T.accentDark, softEff, 4.5);
  assertContrast(`Immersive Dark softAccent (${wp}) waterDark`, T.waterDark, softEff, 4.5);
  assertContrast(`Immersive Dark softAccent (${wp}) starDark`, T.starDark, softEff, 4.5);
}

// Toast
assertContrast('Toast fg on toastBg Light', T.toastFg, compHex(T.toastBg, '#FFFFFF'), 4.5);
assertContrast('Toast fg on toastBg Dark', T.toastFg, compHex(T.toastBgDark, '#000000'), 4.5);
assertContrast('Toast undo on toastGlass Light', T.accentDark, compHex(G.toast.light, '#FFFFFF'), 4.5);
assertContrast('Toast undo on toastGlass Dark', T.accentDark, compHex(G.toast.dark, '#000000'), 4.5);

// 5. CourseColor.ets (Solid & Immersive over worst-case wallpapers)
C.light.forEach((pal, idx) => {
  assertContrast(`Course Light[${idx}] text on fill`, pal.text, pal.fill, 4.5);
  assertContrast(`Course Light[${idx}] accent on fill`, pal.accent, pal.fill, 3.0);
  const immFill = compHex(`#DE${pal.fill.slice(1)}`, '#000000');
  assertContrast(`Course Light[${idx}] text on immersive fill`, pal.text, immFill, 4.5);
});
C.dark.forEach((pal, idx) => {
  assertContrast(`Course Dark[${idx}] text on fill`, pal.text, pal.fill, 4.5);
  assertContrast(`Course Dark[${idx}] accent on fill`, pal.accent, pal.fill, 3.0);
  const immFill = compHex(`#CC${pal.fill.slice(1)}`, '#FFFFFF');
  assertContrast(`Course Dark[${idx}] text on immersive fill`, pal.text, immFill, 4.5);
});

// 6. Desktop Widget Cards (CourseWidgetCard & TodoWidgetCard)
function checkWidgetColors(name, src) {
  const textMatch = /private\s+textColor\(\)[\s\S]*?return\s+this\.dark\s*\?\s*'(#[0-9A-Fa-f]{6})'\s*:\s*'(#[0-9A-Fa-f]{6})'/.exec(src);
  const secMatch = /private\s+secondaryColor\(\)[\s\S]*?return\s+this\.dark\s*\?\s*'(#[0-9A-Fa-f]{6})'\s*:\s*'(#[0-9A-Fa-f]{6})'/.exec(src);
  const accMatch = /private\s+accentColor\(\)[\s\S]*?return\s+this\.dark\s*\?\s*'(#[0-9A-Fa-f]{6})'\s*:\s*'(#[0-9A-Fa-f]{6})'/.exec(src);
  assert.ok(textMatch && secMatch && accMatch, `${name} must define dark/light textColor, secondaryColor, and accentColor helpers`);
  assert.ok(!/fontColor\(['"]#2564CF['"]\)/.test(src), `${name} must not hardcode dark-failing #2564CF`);

  const lightBgs = ['#EAF3FF', '#FAF9F8', '#F6F1FC', compHex('#80FFFFFF', '#EAF3FF'), compHex('#80FFFFFF', '#FAF9F8')];
  const darkBgs = ['#172033', '#232323', '#241E2D', compHex('#18FFFFFF', '#172033'), compHex('#18FFFFFF', '#232323')];
  for (const bg of lightBgs) {
    assertContrast(`${name} Light text`, textMatch[2], bg, 4.5);
    assertContrast(`${name} Light secondary`, secMatch[2], bg, 4.5);
    assertContrast(`${name} Light accent`, accMatch[2], bg, 4.5);
  }
  for (const bg of darkBgs) {
    assertContrast(`${name} Dark text`, textMatch[1], bg, 4.5);
    assertContrast(`${name} Dark secondary`, secMatch[1], bg, 4.5);
    assertContrast(`${name} Dark accent`, accMatch[1], bg, 4.5);
  }
}

checkWidgetColors('CourseWidgetCard', courseWidgetSrc);
checkWidgetColors('TodoWidgetCard', todoWidgetSrc);

console.log(`WCAG 2.1 对比度合规测试通过（共校验 ${checkedCount} 组色彩组合，正文/辅助/按钮对比度范围 ${minBodyRatio.toFixed(2)}:1 – ${maxBodyRatio.toFixed(2)}:1）`);
