import { useEffect, useRef, useState } from 'react'
import gmail from '../../docs/gmail-setup.md'
import privacy from '../../docs/privacy.md'

const REPO = 'https://github.com/yucesoymert/filch'
// On this Mac the DMG from ./make-dmg.sh; on the built site always the newest release.
const DMG = import.meta.env.DEV ? '/Filch.dmg' : `${REPO}/releases/latest/download/Filch.dmg`
// There is no signed release yet. Once Filch.dmg is on GitHub Releases, make this false: the download is back, everywhere.
const SOON: boolean = true
const ON_ITS_WAY = SOON ? 'That’s all he has for now. The app is coming soon.' : 'Filch.dmg is on its way. Open it and drag Filch onto Applications.'

const DOCS: Record<string, string> = { privacy, gmail } // opened by #privacy and #gmail

type Grip = { tear(): void; stop(): void }

function save() {
  const a = Object.assign(document.createElement('a'), { href: DMG, download: 'Filch.dmg' })
  document.body.append(a); a.click(); a.remove()
}

/** Scrolls to a place on the receipt. The browser can't aim at it while the paper is still coming out; `offsetTop` ignores that move. */
function reveal(place: HTMLElement) {
  let y = -120
  for (let at: Element | null = place; at instanceof HTMLElement; at = at.offsetParent) y += at.offsetTop
  scrollTo({ top: y })
}

export default function App() {
  const canvas = useRef<HTMLCanvasElement>(null), handle = useRef<HTMLDivElement>(null), still = useRef<HTMLImageElement>(null), main = useRef<HTMLAnchorElement>(null), him = useRef<Grip>(null)
  const [loose, setLoose] = useState(false), [gone, setGone] = useState(false), [saved, setSaved] = useState(false)
  const [pull, setPull] = useState<'idle' | 'pulling' | 'armed'>('idle')

  useEffect(() => {
    let left = false
    import('./thief.ts').then(({ start }) => {
      if (left) return
      him.current = start(canvas.current!, handle.current!, still.current!, { ready: () => setLoose(true), pull: setPull, torn: () => { if (!SOON) save(); setSaved(true) } }, SOON ? 'Coming soon' : 'Filch.dmg')
    }).catch(() => {}) // no WebGL: the page works without him
    return () => { left = true; him.current?.stop(); him.current = null }
  }, [])

  useEffect(() => { // the menu bar offers the download only while the big button is out of sight
    const watch = new IntersectionObserver(([e]) => setGone(!e.isIntersecting), { rootMargin: '-56px 0px 0px' })
    watch.observe(main.current!)
    return () => watch.disconnect()
  }, [])

  const hint = pull === 'armed' ? (SOON ? 'Now let go.' : 'Let go to download.') : pull === 'pulling' ? 'Keep pulling.' : saved ? ON_ITS_WAY : loose ? (SOON ? 'Until then, pull him down.' : 'Or pull him down and let go.') : ''

  return (
    <div data-loose={loose ? '' : undefined}>
      <MenuBar gone={gone} />
      <canvas ref={canvas} aria-hidden className="pointer-events-none absolute inset-x-0 top-0 z-30 h-[125svh] w-full" />

      <main>
        <section className="relative grid min-h-svh content-center items-center gap-x-10 gap-y-5 px-5 pt-16 pb-5 md:grid-cols-[auto_1fr] md:px-12">
          <div ref={handle} aria-hidden className="absolute top-0 left-0 z-[32] cursor-grab touch-none active:cursor-grabbing" />
          <div className="relative z-[35]">
            <h1 className="loud fits md:max-w-[5.2em]">There’s a thief in your menu bar.</h1>
            <p className="mt-5 max-w-[34rem] md:mt-[clamp(1.5rem,4svh,2.5rem)] md:max-w-[min(34rem,46vw)] md:text-[1.3rem]">
              Relax, he works for you. Filch takes the amounts from your Gmail receipts and your card statement, and keeps one honest total of the month.
            </p>
            <div className="mt-6 flex flex-wrap items-center gap-x-7 gap-y-3 md:mt-[clamp(1.1rem,3.5svh,2.25rem)]">
              <a ref={main} {...(SOON ? {} : { href: DMG, download: 'Filch.dmg', onClick: () => { him.current?.tear(); setSaved(true) } })} className="button hem">
                {SOON ? 'Coming soon' : <><svg aria-hidden viewBox="3 0 18 24" className="mr-[0.5em] inline-block h-[1.1em] align-[-0.12em]" fill="currentColor"><path d="M12.152 6.896c-.948 0-2.415-1.078-3.96-1.04-2.04.027-3.91 1.183-4.961 3.014-2.117 3.675-.546 9.103 1.519 12.09 1.013 1.454 2.208 3.09 3.792 3.039 1.52-.065 2.09-.987 3.935-.987 1.831 0 2.35.987 3.96.948 1.637-.026 2.676-1.48 3.676-2.948 1.156-1.688 1.636-3.325 1.662-3.415-.039-.013-3.182-1.221-3.22-4.857-.026-3.04 2.48-4.494 2.597-4.559-1.429-2.09-3.623-2.324-4.39-2.376-2-.156-3.675 1.09-4.61 1.09zM15.53 3.83c.843-1.012 1.4-2.427 1.245-3.83-1.207.052-2.662.805-3.532 1.818-.78.896-1.454 2.338-1.273 3.714 1.338.104 2.715-.688 3.559-1.701" /></svg>Download for Mac</>}
              </a>
              <p className="max-w-[19rem] text-base leading-snug"><span role="status" className="block">{hint}</span>{!saved && <span className="block text-cream/75">Free, for macOS 14 or later.</span>}</p>
            </div>
          </div>
          <img ref={still} src="/icon.svg#svgView(viewBox(263,199,662,842))" alt="" className="still aspect-[662/842] max-w-none h-[clamp(6rem,100svh-30.5rem,30svh)] justify-self-center max-md:order-first md:h-[min(44svh,30vw)]" />
        </section>

        {/* The printer: its slot comes up with the page and docks under the menu bar. Then the receipt comes down out of it, as far
            as you scroll, and once his face is out the page goes on as usual: the receipt goes up, and you read on. */}
        <section className="roll px-3 pb-16 md:px-12">
          <div aria-hidden className="slot" />
          <div aria-hidden className="slot lid" />
          <div className="sheet" onFocus={(e) => e.target.matches(':focus-visible') && reveal(e.target)}>
            <div className="paper [--tooth:14px] drop-shadow-[0_24px_40px_rgb(8_0_70/0.4)]">
              <div className="bill hem relative bg-cream px-5 pt-14 pb-12 text-blue md:px-[3.5em] md:pt-[3.4em] md:pb-[2.6em]">
                <div aria-hidden className="mb-[2em] grid justify-items-center gap-[1.3em]">
                  <div className="eyes flex gap-[0.5em]"><i className="h-[1.6em] w-[6.6em] rounded-[0.8em] bg-blue" /><i className="h-[1.6em] w-[6.6em] rounded-[0.8em] bg-blue" /></div>
                  <i className="h-[2.9em] w-[6.8em] rounded-[0.95em] bg-blue" />
                </div>
                <div className="grid gap-8 md:grid-cols-[1fr_15em] md:items-center md:gap-[2em]">
                  <h2 className="loud text-[3.4em] md:text-[5.9em]">Your month, on one receipt.</h2>
                  <div className="panel relative mx-auto w-64 rotate-2 md:w-full"><img src="/panel.webp" width="680" height="964" loading="lazy" alt="The Filch panel with a made-up month: December 2026, ₺4.957,96, and eleven payments under it" className="relative w-full" /></div>
                </div>
                <dl id="safe" className="mt-8 md:mt-[2.2em]">
                  <Line name="Receipts in your Gmail" value="Taken">Found by their subject, then opened and read on your Mac.</Line>
                  <Line name="Purchases on your card statement" value="Taken">Drop in the PDF from your bank. The bakery never emails you.</Line>
                  <Line name="The same payment in both" value="Once">What a mail already had is left out of the statement.</Line>
                  <Line name="Everybody else’s mail" value="Left alone">Google has no “receipts only” permission, so he could look. <a className="plain" href={REPO} target="_blank">The code</a> shows that he doesn’t. He can’t send, change or delete a mail.</Line>
                  <Line name="Servers, accounts, trackers" value="0">He talks to Google, and to the Turkish central bank for rates. <a className="plain" href="#privacy">Privacy policy</a></Line>
                  <div className="loud flex items-baseline justify-between border-t-4 border-blue pt-[0.2em] text-[3.2em]"><dt>Total</dt><dd>Free</dd></div>
                </dl>
                <p className="mt-8 border-t-4 border-dotted border-blue pt-6 text-[0.9em] leading-[1.4] text-pretty md:mt-[0.9em] md:pt-[1em]">
                  Try Sample Data needs nothing connected. Gmail takes <a className="plain" href="#gmail">a Google client of your own</a>: about five minutes, once. Receipts from any shop take macOS 26 with Apple Intelligence; statements are tested with QNB so far.
                </p>
                <div aria-hidden className="under-slot"><div className="shade" /></div>
              </div>
            </div>
          </div>
        </section>
      </main>

      <footer className="mx-5 flex flex-wrap items-center justify-between gap-x-10 gap-y-4 border-t-2 border-cream/25 py-6 text-[0.9375rem] md:mx-12">
        <p className="flex items-center gap-3"><span className="loud text-[2rem]">Filch</span><span className="leading-snug">Free and open source.<br />MIT license.</span></p>
        <nav className="flex flex-wrap gap-x-6 gap-y-2 font-medium">
          <a className="plain" href="#privacy">Privacy policy</a>
          <a className="plain" href="#gmail">Connect Gmail</a>
          <a className="plain" href={REPO} target="_blank">GitHub</a>
          <a className="plain" href={`${REPO}/issues`} target="_blank">Report a problem</a>
        </nav>
      </footer>
      <Reader />
    </div>
  )
}

/** The repo's docs on a sheet of their own, over the page. The address says which one, so it can be shared, and Back closes it. */
function Reader() {
  const box = useRef<HTMLDialogElement>(null), [doc, setDoc] = useState('privacy')
  useEffect(() => {
    const read = () => {
      const name = location.hash.slice(1)
      if (!Object.hasOwn(DOCS, name)) return box.current!.close()
      setDoc(name)
      if (!box.current!.open) box.current!.showModal()
      const text = box.current!.querySelector<HTMLElement>('.doc')!
      text.scrollTop = 0; text.focus() // so the arrow keys scroll it
    }
    read(); addEventListener('hashchange', read)
    return () => removeEventListener('hashchange', read)
  }, [])
  const close = () => box.current!.close()
  return (
    <dialog ref={box} className="reader" onClick={(e) => e.target === e.currentTarget && close()} onClose={() => history.replaceState(null, '', location.pathname)}>
      <article className="bill hem bg-cream text-blue [--tooth:14px]">
        <button className="close" onClick={close}>Close</button>
        <div className="doc" tabIndex={0} dangerouslySetInnerHTML={{ __html: DOCS[doc] }} />
      </article>
    </dialog>
  )
}

/** Opaque and fixed, so Safari's top bar takes its blue. Once the hero is gone, he comes up from
    below and pushes the name aside, and the download comes in from the window's right edge and pushes the links. */
function MenuBar({ gone }: { gone: boolean }) {
  return (
    <header data-gone={gone || undefined} className="bar fixed inset-x-0 top-0 z-40 flex h-14 overflow-clip items-center bg-blue px-5 font-medium whitespace-nowrap md:px-12">
      <a href="#" className="relative flex items-center">
        <img src="/icon.svg#svgView(viewBox(263,199,662,842))" alt="" className="mark absolute left-0 h-7 w-auto max-w-none" />
        <span className="name loud text-[1.9rem]">Filch</span>
      </a>
      <nav className="links ml-auto flex items-center">
        <a className="asks" aria-label="Is it safe?" href="#safe" onClick={(e) => { e.preventDefault(); reveal(document.getElementById('safe')!) }}>
          <span aria-hidden>I<i className="s">s</i> <i className="i">i</i><i className="t">t</i> safe<span className="inline-grid"><b>?</b><b>!</b></span></span>
        </a>
        <a className="opens relative ml-7 hidden md:inline-block" aria-label="GitHub" href={REPO} target="_blank">
          <span aria-hidden className="half">GitHub</span><span aria-hidden className="half">GitHub</span><span aria-hidden className="inside">open source</span>
        </a>
        <span inert={!gone} className="offer ml-5 md:ml-7">{SOON ? <span className="take text-[0.95rem]">Coming soon</span>
          : <a href={DMG} download="Filch.dmg" aria-label="Download Filch for Mac" className="take"><Letters word="Download" /><Letters word="Steal it" /></a>}</span>
      </nav>
    </header>
  )
}

/** One word in single letters, each a moment behind the one before it. */
const Letters = ({ word }: { word: string }) => (
  <span aria-hidden>{[...word].map((letter, n) => <i key={n} style={{ '--n': n } as React.CSSProperties}>{letter}</i>)}</span>
)

const Line = ({ name, value, children }: { name: string; value: string; children: React.ReactNode }) => (
  <div className="grid grid-cols-[1fr_auto] gap-x-6 border-t-2 border-blue/20 py-3 leading-[1.3] md:py-[0.65em]">
    <dt className="text-[1.15em] leading-[1.25] font-bold">{name}</dt>
    <dd className="text-[1.15em] leading-[1.25] font-bold">{value}</dd>
    <dd className="col-span-2 text-[0.95em]">{children}</dd>
  </div>
)
