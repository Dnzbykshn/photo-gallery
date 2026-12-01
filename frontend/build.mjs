// Builds the static site into dist/: bundles src/app.js (with MSAL) and copies
// public/. With --serve it also starts a local dev server on port 5173.
import { cpSync, existsSync, mkdirSync, rmSync } from 'node:fs';
import * as esbuild from 'esbuild';

const serve = process.argv.includes('--serve');

rmSync('dist', { recursive: true, force: true });
mkdirSync('dist', { recursive: true });
cpSync('public', 'dist', {
  recursive: true,
  filter: (src) => !src.endsWith('config.example.js'),
});
if (serve && !existsSync('dist/config.js')) {
  console.warn('No public/config.js found: copy public/config.example.js and fill it in.');
}

const options = {
  entryPoints: ['src/app.js'],
  outfile: 'dist/app.js',
  bundle: true,
  format: 'iife',
  target: ['es2022'],
  minify: !serve,
  sourcemap: serve,
  logLevel: 'info',
};

if (serve) {
  const ctx = await esbuild.context(options);
  await ctx.watch();
  const { port } = await ctx.serve({ servedir: 'dist', port: 5173 });
  console.log(`Dev server: http://localhost:${port}`);
} else {
  await esbuild.build(options);
}
