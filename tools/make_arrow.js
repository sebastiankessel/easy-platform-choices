// Draws the platform buttons' direction arrow: a straight white arrow pointing right (0 degrees),
// anti-aliased, on a transparent 64x64 canvas. Writes <out>@2x.tga (for the game) and <out>.png
// (to look at). Dev only, not shipped. Usage: node tools/make_arrow.js <out path without extension>
const fs = require("fs");
const zlib = require("zlib");

const N = 64;
const SS = 4; // supersampling per axis
const inside = (x, y) => {
	const cy = N / 2;
	const shaft = x >= 6 && x <= 38 && Math.abs(y - cy) <= 4.5;
	// head: tip at (59, cy), base at x = 34, half-height 17
	const headLen = 59 - 34;
	const head = x >= 34 && x <= 59 && Math.abs(y - cy) <= 17 * (59 - x) / headLen;
	return shaft || head;
};
const alpha = new Uint8Array(N * N);
for (let y = 0; y < N; y++) {
	for (let x = 0; x < N; x++) {
		let hits = 0;
		for (let sy = 0; sy < SS; sy++) for (let sx = 0; sx < SS; sx++) {
			if (inside(x + (sx + 0.5) / SS, y + (sy + 0.5) / SS)) hits++;
		}
		alpha[y * N + x] = Math.round(255 * hits / (SS * SS));
	}
}

const out = process.argv[2];
if (!out) { console.error("usage: node tools/make_arrow.js <out>"); process.exit(1); }

// TGA: uncompressed true colour, 32 bit, top-left origin, BGRA
const tga = Buffer.alloc(18 + N * N * 4);
tga[2] = 2; tga.writeUInt16LE(N, 12); tga.writeUInt16LE(N, 14); tga[16] = 32; tga[17] = 0x28;
for (let i = 0; i < N * N; i++) { const o = 18 + i * 4; tga[o] = 255; tga[o + 1] = 255; tga[o + 2] = 255; tga[o + 3] = alpha[i]; }
fs.writeFileSync(out + "@2x.tga", tga);

// PNG preview: the arrow in white on a dark green tile, so it is visible
const raw = Buffer.alloc(N * (1 + N * 4));
for (let y = 0; y < N; y++) {
	raw[y * (1 + N * 4)] = 0;
	for (let x = 0; x < N; x++) {
		const a = alpha[y * N + x] / 255, o = y * (1 + N * 4) + 1 + x * 4;
		raw[o] = Math.round(13 + a * (255 - 13)); raw[o + 1] = Math.round(110 + a * (255 - 110)); raw[o + 2] = Math.round(91 + a * (255 - 91)); raw[o + 3] = 255;
	}
}
const crcTable = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
const crc = (b) => { let c = 0xffffffff; for (const v of b) c = crcTable[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (type, data) => { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const td = Buffer.concat([Buffer.from(type), data]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([len, td, c]); };
const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(N, 0); ihdr.writeUInt32BE(N, 4); ihdr[8] = 8; ihdr[9] = 6;
fs.writeFileSync(out + ".png", Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ihdr), chunk("IDAT", zlib.deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]));
console.log("wrote " + out + "@2x.tga and " + out + ".png");
