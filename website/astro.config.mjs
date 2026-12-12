// The site is served by GitHub Pages next to the app's web preview:
//   https://adriantulabut5747.github.io/parchord/       -> web preview (Flutter)
//   https://adriantulabut5747.github.io/parchord/site/  -> this website
import { defineConfig } from 'astro/config';

export default defineConfig({
  site: 'https://adriantulabut5747.github.io',
  base: '/parchord/site',
  trailingSlash: 'always',
  build: { inlineStylesheets: 'always', format: 'directory' },
  compressHTML: true,
});
