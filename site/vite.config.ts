import { createReadStream } from 'node:fs'
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { marked } from 'marked'
import { createElement } from 'react'
import { renderToString } from 'react-dom/server'
import { createServer, defineConfig } from 'vite'

export default defineConfig({
  plugins: [
    react(),
    tailwindcss(),
    { // the repo's own docs/*.md, as HTML: links between them stay on the page, all others open in a new tab
      name: 'docs',
      transform: (text, id) => id.endsWith('.md') ? `export default ${JSON.stringify((marked.parse(text.replace(/<!--.*?-->/gs, '')) as string)
        .replaceAll('href="privacy.md"', 'href="#privacy"').replaceAll('href="http', 'target="_blank" href="http'))}` : undefined,
    },
    { // the built page is there before its script: React only takes over the HTML that this puts in
      name: 'prerender',
      apply: 'build',
      async transformIndexHtml(html) {
        const vite = await createServer({ mode: 'production', appType: 'custom', server: { middlewareMode: true, ws: false } })
        try {
          const { default: App } = await vite.ssrLoadModule('/src/App.tsx')
          return html.replace('<div id="root">', (root) => root + renderToString(createElement(App)))
        } finally { await vite.close() }
      },
    },
    { // on this Mac the button gives the DMG that ./make-dmg.sh left in build/; the built site links to GitHub Releases
      name: 'local-dmg',
      configureServer: (s) => void s.middlewares.use('/Filch.dmg', (_, res) => {
        res.setHeader('Content-Type', 'application/x-apple-diskimage')
        createReadStream('../build/Filch.dmg').on('error', () => { res.statusCode = 404; res.end('Run ./make-dmg.sh first') }).pipe(res)
      }),
    },
  ],
})
