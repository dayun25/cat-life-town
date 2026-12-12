# 港湾橘猫图标

角色透明原画由内置 imagegen 生成，海面、天空和星光由本目录的 SVG 绘制。原画和制作脚本留在 docs 下。正常运行和打包使用已导出的图标，不需要安装图形工具。

- `assets/ui/app_icon.png` · Godot 项目图标、Android 普通图标，192 × 192。
- `assets/ui/app_foreground.png` 和 `assets/ui/app_background.png` · Android 自适应图标，分别为透明前景和不透明背景，均为 432 × 432。
- `icon.svg` · Pages 页签和页头使用的内嵌 PNG 图标。

在仓库根目录按需重新导出。命令使用 Node.js 与 sharp 0.34.5，工具安装到忽略的 build 目录。最后一个参数可省略，它额外生成一份高清预览。

```powershell
npm.cmd install --prefix build/icon-harbor --no-save --no-audit --no-fund sharp@0.34.5
$env:NODE_PATH = (Resolve-Path build/icon-harbor/node_modules).Path
node docs/branding/export-icons.cjs build/icon-harbor/harbor-kitten-1024.png
```

## 原画生成提示词

Create an original illustrated mascot cutout as the FOREGROUND of a cozy seaside cat town mobile game launcher icon, square composition. A single extremely charming round ginger tabby kitten head, big squishy cheeks, cream-white muzzle and chin, three bold darker tangerine forehead stripes, soft fluffy ear tufts, salmon pink inner ears, two wide open glossy deep espresso oval eyes each with two bright catchlights, rosy cheek marks, tiny coral triangle nose, an open happy cat smile with a little pink tongue. The cat faces us with a subtle playful tilt. The distinctive detail is a tiny puffy white and navy sailor cap perched at a jaunty angle between the ears, a small golden fish emblem centered on its dark blue band, and a short vermilion red knotted neckerchief right below the chin. Keep the cap SMALL so BOTH orange ears and stripes are clearly visible. Head and neckerchief only, no body. Hero silhouette should be compact and nearly circular, very large, centered and fully contained with a small amount of clear padding all around. Match the visual spirit of warm, hand-painted Japanese storybook game illustration, crisp dark cocoa outer contour of varied thickness, polished rounded shapes and simple cel shading with subtle gouache highlights, warm soft rimlight from top left. Professional cute game app mascot with immediate readability even at 48px. No text, no letters, no sticker border, no frame, no badge, no tiles, no drop shadow around the outside shape. Completely transparent background, no floor or scenery, no floating decorations.
