// Bundles the Lambda into a single CommonJS file (dist/index.js) so the
// deployment zip does not need node_modules.
import { build } from 'esbuild';

await build({
  entryPoints: ['src/handler.js'],
  outfile: 'dist/index.js',
  bundle: true,
  platform: 'node',
  target: 'node22',
  format: 'cjs',
  minify: true,
  sourcemap: false,
  legalComments: 'none',
  logLevel: 'info',
});
