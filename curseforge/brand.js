// Polestar Arcade's brand art for its CurseForge kit: the avatar, the banner
// and the gallery frames. Polestar's own look (tools/readme/brand.js in the
// Polestar repository): the Dusk night sky, the gold of the emblem, Cinzel for
// the wordmark and Marcellus for the line under it, every word drawn as
// outlines so the SVGs need no fonts.
//
// It borrows Polestar's outliner, fonts and emblem code, so it runs inside a
// Polestar checkout, where this repository is the addon/Polestar_Arcade
// submodule (POLESTAR=<a Polestar checkout> for any other place):
//   node addon/Polestar_Arcade/curseforge/brand.js
// It reads the game renders in shots/ (Polestar's Feature Studio) and writes
// images/, media/banner.png, gallery/ and src/. rsvg-convert (librsvg)
// renders the PNGs; magick (ImageMagick) the JPGs.

const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

const POLESTAR = process.env.POLESTAR || path.resolve(__dirname, '..', '..', '..');
const OUT = process.env.OUT || __dirname;
const SHOTS = process.env.SHOTS || path.join(OUT, 'shots');
const { Outliner } = require(path.join(POLESTAR, 'tools', 'readme', 'outline'));
const { emblemPath, prng, C } = require(path.join(POLESTAR, 'tools', 'readme', 'brand'));

const f2 = (v) => String(Math.round(v * 100) / 100);

// The Arcade mark on Polestar's 128 grid, centred at (64, 64): a gold
// gamepad with Polestar's four-point star where its brand would sit, the
// d-pad and the four face buttons cut out of it. Returns path data scaled by
// k about the 128 grid's origin, moved to (ox, oy); fill-rule evenodd.
function padPath(k = 1, ox = 0, oy = 0) {
	const P = (x, y) => `${f2(ox + x * k)} ${f2(oy + y * k)}`;
	const R = (r) => f2(r * k);
	let d = '';
	// The body: a wide top edge, rounded shoulders and two grips.
	d += `M${P(42, 42)}L${P(86, 42)}`;
	d += `C${P(99, 42)} ${P(105, 48)} ${P(108, 60)}`;
	d += `L${P(113, 81)}C${P(115.5, 91)} ${P(108, 97)} ${P(100.5, 94)}`;
	d += `C${P(96, 92.2)} ${P(93, 88)} ${P(89.5, 83)}L${P(86.5, 79)}`;
	d += `L${P(41.5, 79)}L${P(38.5, 83)}`;
	d += `C${P(35, 88)} ${P(32, 92.2)} ${P(27.5, 94)}`;
	d += `C${P(20, 97)} ${P(12.5, 91)} ${P(15, 81)}`;
	d += `L${P(20, 60)}C${P(23, 48)} ${P(29, 42)} ${P(42, 42)}Z`;
	// The d-pad: a plus centred at (39, 60), arms 4.6 wide, 15 across.
	const dx = 39, dy = 60, a = 2.3, l = 7.5;
	d += `M${P(dx - a, dy - l)}L${P(dx + a, dy - l)}L${P(dx + a, dy - a)}L${P(dx + l, dy - a)}L${P(dx + l, dy + a)}L${P(dx + a, dy + a)}`;
	d += `L${P(dx + a, dy + l)}L${P(dx - a, dy + l)}L${P(dx - a, dy + a)}L${P(dx - l, dy + a)}L${P(dx - l, dy - a)}L${P(dx - a, dy - a)}Z`;
	// The face buttons: a diamond of four round holes about (89, 60).
	for (const [x, y] of [[89, 53.4], [95.6, 60], [89, 66.6], [82.4, 60]]) {
		d += `M${P(x - 3.1, y)}A${R(3.1)} ${R(3.1)} 0 1 0 ${P(x + 3.1, y)}A${R(3.1)} ${R(3.1)} 0 1 0 ${P(x - 3.1, y)}Z`;
	}
	return d;
}

// The star at the pad's centre (64, 61): Polestar's four-point star, its long
// rays up and down, in the emblem's light gold.
function padStar(k = 1, ox = 0, oy = 0, s = 1) {
	const P = (x, y) => `${f2(ox + x * k)} ${f2(oy + y * k)}`;
	const c = [64, 61], ry = 13 * s, rx = 8 * s, w = 2.4 * s;
	const pts = [[0, -ry], [w, -w], [rx, 0], [w, w], [0, ry], [-w, w], [-rx, 0], [-w, -w]];
	return `M${pts.map(([x, y]) => P(c[0] + x, c[1] + y)).join('L')}Z`;
}

function stars(seed, W, H, n, keep, opts = {}) {
	const out = [];
	const rnd = prng(seed);
	for (let i = 0; i < n; i++) {
		const x = rnd() * W, y = Math.pow(rnd(), opts.thin ?? 1.4) * H, b = rnd();
		if (keep && !keep(x, y)) continue;
		const r = (0.45 + b * b * 0.95) * (opts.size ?? 1.15);
		const a = (0.18 + b * 0.62) * (1 - y / (H + 20));
		out.push(`<circle cx="${f2(x)}" cy="${f2(y)}" r="${f2(r)}" fill-opacity="${f2(a)}"/>`);
		if (b > 0.93) out.push(`<circle cx="${f2(x)}" cy="${f2(y)}" r="${f2(9 * (opts.size ?? 1.15))}" fill="url(#halo)" opacity="${f2(a)}"/>`);
	}
	return out.join('');
}

const GOLD = (id, y1, y2) => `<linearGradient id="${id}" x1="0" y1="${f2(y1)}" x2="0" y2="${f2(y2)}" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#f5d898"/><stop offset="0.5" stop-color="${C.accent}"/><stop offset="1" stop-color="#d6a24f"/></linearGradient>`;
const HALO = `<radialGradient id="halo"><stop offset="0" stop-color="${C.star}" stop-opacity="0.35"/><stop offset="1" stop-color="${C.star}" stop-opacity="0"/></radialGradient>`;

// The avatar: Polestar's avatar tile (night ground, a gold glow, faint stars)
// with the Arcade mark in it. Shown down to 64px, so the mark is large.
function avatarSvg() {
	const S = 512, c = S / 2, k = 3.6;
	const o = c - 64 * k;
	const keep = (x, y) => Math.hypot(x - c, y - c) > 200;
	return `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 ${S} ${S}" role="img" aria-label="Polestar Arcade">
<title>Polestar Arcade</title>
<defs>
<linearGradient id="ground" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${C.sky}"/><stop offset="0.55" stop-color="${C.bg}"/><stop offset="1" stop-color="${C.sidebar}"/></linearGradient>
<radialGradient id="glow" cx="${c}" cy="${c}" r="${f2(c * 0.92)}" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="${C.accent}" stop-opacity="0.26"/><stop offset="0.45" stop-color="${C.accent}" stop-opacity="0.1"/><stop offset="1" stop-color="${C.accent}" stop-opacity="0"/></radialGradient>
${HALO}
${GOLD('gold', o + 42 * k, o + 97 * k)}
</defs>
<rect width="${S}" height="${S}" fill="url(#ground)"/>
<g fill="${C.star}">${stars(0xa4cade, S, S, 90, keep, { size: 1.6, thin: 1 })}</g>
<rect width="${S}" height="${S}" fill="url(#glow)"/>
<path fill="url(#gold)" fill-rule="evenodd" d="${padPath(k, o, o)}"/>
<path fill="${C.navy}" fill-opacity="0.55" d="${padStar(k, o, o, 1.18)}"/>
<path fill="${C.accentLight}" d="${padStar(k, o, o)}"/>
</svg>
`;
}

// The description's banner: the lockup (the mark, POLESTAR ARCADE over
// "for Polestar"), the pitch under it, edges dissolving into the dark page.
function bannerSvg() {
	const W = 1280, H = 320;
	const o = new Outliner('b');
	const E = 118;
	const capH = 46, tracking = 0.15;
	const word = 'POLESTAR ARCADE';
	const wordW = o.width(word, { font: 'cinzel', size: (capH / 700) * 1000, tracking });
	const gap = 26;
	const lockW = E + gap + wordW;
	const lx = (W - lockW) / 2;
	const cy = 134;
	const wx = lx + E + gap;
	const clear = (x, y) => !((x > lx - 40 && x < lx + lockW + 40 && y > cy - 74 && y < cy + 70) || (x > W / 2 - 360 && x < W / 2 + 360 && y > 218 && y < 272));
	const body = [];
	body.push(`<rect width="${W}" height="${H}" fill="${C.bg}"/>`);
	body.push(`<rect width="${W}" height="${H}" fill="url(#sky)"/>`);
	body.push(`<g fill="${C.star}">${stars(0xa7cade, W, H - 30, 330, clear)}</g>`);
	body.push(`<circle cx="${f2(lx + E / 2)}" cy="${cy}" r="${E * 0.95}" fill="url(#glow)"/>`);
	const k = E / 128, ox = lx, oy = cy - 64 * k;
	body.push(`<path fill="url(#gold)" fill-rule="evenodd" d="${padPath(k, ox, oy)}"/>`);
	body.push(`<path fill="${C.accentLight}" d="${padStar(k, ox, oy)}"/>`);
	body.push(o.text(word, { font: 'cinzel', capHeight: capH, tracking, x: wx, y: cy + 4, fill: C.text, stroke: 0.9 }));
	body.push(o.text('An optional addon for Polestar', { font: 'marcellus', size: 21, x: wx + 2, y: cy + 38, fill: C.textDim, stroke: 0.25 }));
	body.push(o.text('Freedoom Arcade, Sky Jewels and Tetris, to play on a flight in WoW: Forever', { font: 'marcellus', size: 24, x: W / 2, y: 252, anchor: 'middle', fill: C.textDim, stroke: 0.25 }));
	const stops = [];
	for (let i = 0; i <= 12; i++) {
		const t = i / 12, e = t * t * (3 - 2 * t);
		const w = e < 0.5 ? 1 - 0.75 * (e * 2) : 0.25 * (1 - (e - 0.5) * 2);
		stops.push(`<stop offset="${f2(t)}" stop-color="${C.sky}" stop-opacity="${f2(w)}"/>`);
	}
	return `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" role="img" aria-label="Polestar Arcade: Freedoom Arcade, Sky Jewels and Tetris, to play on a flight in WoW: Forever">
<title>Polestar Arcade</title>
<defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">${stops.join('')}</linearGradient>
${HALO}
<radialGradient id="glow"><stop offset="0" stop-color="${C.accent}" stop-opacity="0.18"/><stop offset="1" stop-color="${C.accent}" stop-opacity="0"/></radialGradient>
${GOLD('gold', oy + 42 * k, oy + 97 * k)}
${o.defs()}
</defs>
${body.join('\n')}
</svg>
`;
}

// A gallery picture, 1920x1080: the night sky, the mark, a title and one
// line at the top, and the shots (renders of the real addon) under them with
// a soft shadow. One shot is centred at the width given; several sit side by
// side, bottoms aligned, scaled to one height.
function pngSize(file) {
	const b = fs.readFileSync(file);
	return { b, w: b.readUInt32BE(16), h: b.readUInt32BE(20) };
}
function gallerySvg({ title, line, shots, width }) {
	const W = 1920, H = 1080;
	const o = new Outliner('g');
	const top = 226, room = H - top - 60;
	const imgs = shots.map((f) => pngSize(f));
	const placed = [];
	if (imgs.length === 1) {
		const [i] = imgs;
		let w = width, h = (i.h / i.w) * w;
		if (h > room) { h = room; w = (i.w / i.h) * h; }
		placed.push({ i, x: (W - w) / 2, y: top + (room - h) / 2, w, h });
	} else {
		const gap = 48, maxW = W - 160;
		let hh = room;
		const widthAt = (h) => imgs.reduce((s, i) => s + (i.w / i.h) * h, 0) + gap * (imgs.length - 1);
		if (widthAt(hh) > maxW) hh = hh * (maxW - gap * (imgs.length - 1)) / (widthAt(hh) - gap * (imgs.length - 1));
		let x = (W - widthAt(hh)) / 2;
		for (const i of imgs) {
			const w = (i.w / i.h) * hh;
			placed.push({ i, x, y: top + (room - hh) / 2, w, h: hh });
			x += w + gap;
		}
	}
	const inShot = (sx, sy) => placed.some((p) => sx > p.x - 30 && sx < p.x + p.w + 30 && sy > p.y - 30 && sy < p.y + p.h + 30);
	const keep = (sx, sy) => !inShot(sx, sy) && !(sy < 212 && sx > W / 2 - 640 && sx < W / 2 + 640);
	const k = 0.5, mx = W / 2 - 64 * k, my = 26;
	const titleSvg = o.text(title, { font: 'cinzel', capHeight: 40, tracking: 0.08, x: W / 2, y: 150, anchor: 'middle', fill: C.text, stroke: 0.8 });
	const lineSvg = o.text(line, { font: 'marcellus', size: 30, x: W / 2, y: 198, anchor: 'middle', fill: C.textDim, stroke: 0.3 });
	const images = placed.map((p) => `<image filter="url(#shadow)" x="${f2(p.x)}" y="${f2(p.y)}" width="${f2(p.w)}" height="${f2(p.h)}" xlink:href="data:image/png;base64,${p.i.b.toString('base64')}"/>`).join('\n');
	return `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
<defs>
<linearGradient id="ground" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${C.sky}"/><stop offset="0.6" stop-color="${C.bg}"/><stop offset="1" stop-color="${C.sidebar}"/></linearGradient>
${HALO}
<radialGradient id="lift" cx="0.5" cy="0.62" r="0.62"><stop offset="0" stop-color="${C.accent}" stop-opacity="0.08"/><stop offset="1" stop-color="${C.accent}" stop-opacity="0"/></radialGradient>
${GOLD('gold', my + 42 * k, my + 97 * k)}
<filter id="shadow" x="-10%" y="-10%" width="120%" height="125%"><feGaussianBlur in="SourceAlpha" stdDeviation="18"/><feOffset dy="10"/><feComponentTransfer><feFuncA type="linear" slope="0.6"/></feComponentTransfer><feMerge><feMergeNode/><feMergeNode in="SourceGraphic"/></feMerge></filter>
${o.defs()}
</defs>
<rect width="${W}" height="${H}" fill="url(#ground)"/>
<g fill="${C.star}">${stars(0x9a11e7 ^ title.length, W, H, 420, keep)}</g>
<rect width="${W}" height="${H}" fill="url(#lift)"/>
<path fill="url(#gold)" fill-rule="evenodd" d="${padPath(k, mx, my)}"/>
<path fill="${C.accentLight}" d="${padStar(k, mx, my)}"/>
${titleSvg}
${lineSvg}
${images}
</svg>
`;
}

const GALLERY = [
	['01-featured', 'Polestar Arcade', 'Three games to play on a long flight in WoW: Forever.', ['freedoom-arcade.png', 'sky-jewels-emberforge.png', 'tetris.png']],
	['02-on-a-flight', 'Games for the long flights', 'Polestar asks as you take off, then saves and closes the game before you land.', ['flight-card.png'], 1300],
	['03-freedoom-arcade', 'Freedoom Arcade', "petllama's port of the Doom engine, in a window inside WoW.", ['freedoom-arcade.png'], 1180],
	['04-sky-jewels', 'Sky Jewels', 'A match-three puzzle by RikyZ90: 60 levels across six zones.', ['sky-jewels-emberforge.png'], 900],
	['05-sky-jewels-glade', 'Sixty levels, six zones', 'From the Nightbloom Glade to the Astral Sanctum. Your level is saved per character.', ['sky-jewels-glade.png'], 900],
	['06-tetris', 'Tetris', 'Falling blocks by beemerwt, with Hold and a ghost piece. Plays with a gamepad too.', ['tetris.png'], 760],
];

function render(svg, out, width) {
	const r = spawnSync('rsvg-convert', ['-w', String(width), '-o', out, svg], { encoding: 'utf8' });
	if (r.status !== 0) throw new Error(`rsvg-convert ${svg}: ${r.stderr}`);
}

function main() {
	const src = path.join(OUT, 'src');
	fs.mkdirSync(src, { recursive: true });
	fs.mkdirSync(path.join(OUT, 'images'), { recursive: true });
	fs.mkdirSync(path.join(OUT, 'media'), { recursive: true });
	fs.mkdirSync(path.join(OUT, 'gallery'), { recursive: true });
	fs.writeFileSync(path.join(src, 'avatar.svg'), avatarSvg());
	fs.writeFileSync(path.join(src, 'banner.svg'), bannerSvg());
	render(path.join(src, 'avatar.svg'), path.join(OUT, 'images', 'avatar-1024.png'), 1024);
	render(path.join(src, 'avatar.svg'), path.join(OUT, 'images', 'avatar-400.png'), 400);
	render(path.join(src, 'banner.svg'), path.join(OUT, 'media', 'banner.png'), 1672);
	for (const [name, title, line, shots, width] of GALLERY) {
		const svg = path.join(src, `${name}.svg`);
		fs.writeFileSync(svg, gallerySvg({ title, line, shots: shots.map((f) => path.join(SHOTS, f)), width }));
		const png = path.join(src, `${name}.png`);
		render(svg, png, 1920);
		const jpg = path.join(OUT, 'gallery', `${name}.jpg`);
		const r = spawnSync('magick', [png, '-strip', '-quality', '90', '-sampling-factor', '4:4:4', jpg], { encoding: 'utf8' });
		if (r.status !== 0) throw new Error(`magick ${png}: ${r.stderr}`);
		fs.rmSync(png);
		fs.rmSync(svg);
	}
}

main();
