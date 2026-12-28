// Draws Media/*.tga. Needs the npm package "sharp" (NODE_PATH=<a folder with it>).
// Usage: node docs/brand/make-tga.cjs
const fs = require("fs"), path = require("path"), sharp = require("sharp");
const root = path.join(__dirname, "../..");
const logo = fs.readFileSync(path.join(__dirname, "logo.svg"));
const rivet = Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><circle cx="8" cy="8" r="7" fill="#7a5c2f"/><circle cx="7" cy="7" r="4.5" fill="#e3b765"/></svg>');
async function tga(svg, size, name) {
  const px = await sharp(svg, { density: 600 }).resize(size, size).ensureAlpha().raw().toBuffer();
  for (let i = 0; i < px.length; i += 4) [px[i], px[i + 2]] = [px[i + 2], px[i]]; // BGRA
  const head = Buffer.alloc(18);
  head[2] = 2; head.writeUInt16LE(size, 12); head.writeUInt16LE(size, 14); head[16] = 32; head[17] = 0x28;
  fs.writeFileSync(path.join(root, "Media", name + ".tga"), Buffer.concat([head, px]));
}
(async () => {
  await tga(logo, 64, "logo");
  await tga(rivet, 16, "rivet");
  await sharp(logo, { density: 600 }).resize(400, 400).png().toFile(path.join(__dirname, "logo-400.png")); // CurseForge avatar
})();
