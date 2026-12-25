// npm run build            packages the app for Apple silicon and Intel into ./out
// Put your Apple Developer signing in the README's command to remove the first-open warning.
const packager = require('@electron/packager'), pack = packager.packager || packager.default || packager;
pack({ dir: __dirname, name: 'Mensola', platform: 'darwin', arch: process.argv.slice(2).length ? process.argv.slice(2) : ['arm64', 'x64'], out: 'out', overwrite: true, asar: true, prune: true, icon: 'assets/icon.icns',
  appBundleId: 'app.mensola.shelf', appCategoryType: 'public.app-category.productivity', ignore: [/^\/(out|test|dist|scripts|\.github)($|\/)/, /^\/build\.js$/, /^\/README\.md$/],
  extendInfo: { LSUIElement: true, NSAppleEventsUsageDescription: 'Mensola uses this to control your music player, the volume and dark mode.' },
  // Signing: with SIGN_ID set, your Developer ID. Otherwise the release workflow signs ad hoc with codesign.
  ...(process.platform === 'darwin' && process.env.SIGN_ID ? { osxSign: { identity: process.env.SIGN_ID, optionsForFile: () => ({ hardenedRuntime: true, entitlements: 'assets/entitlements.plist' }) } } : {}) }).then(p => console.log(p.join('\n')));
