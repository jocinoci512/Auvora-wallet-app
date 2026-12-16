import { nextConfig } from '@auvora/config/eslint/next';

export default [
  {
    // tsup writes this file while bundling tsup.config.ts and deletes it immediately.
    // Parallel lint must not open that temporary file. Source files stay linted.
    ignores: ['tsup.config.bundled_*.mjs'],
  },
  ...nextConfig,
];
