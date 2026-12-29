import {
  BufferAttribute, BufferGeometry, CanvasTexture, DoubleSide, DynamicDrawUsage, Mesh, PerspectiveCamera, Scene, ShaderMaterial, WebGLRenderer,
} from 'three'

// The thief: the logo as a real piece of paper, in the air next to the headline. His mask is always flat; only the paper under
// it bends. Every frame a mesh is laid along his middle line, with folds, a turn towards the pointer, and light. Pull him down
// far enough and let go: a piece comes off, and that is the download.

const WIDE = 150, K = WIDE / 27 // the logo is 27 × 34
const FACE = 21 * K, LONG = 34 * K, BITE = 2.6 * K
const JOINTS = 34, ACROSS = 6, STEP = 1 / 120
const PRINT = { w: 450, h: 354, scale: 3 }
const TEAR = 34 // how far he has to be pulled, in his own units

const clamp = (x: number, a = 0, b = 1) => Math.min(Math.max(x, a), b)
const soft = (d: number, most: number) => Math.sign(d) * most * (1 - Math.exp(-Math.abs(d) / most)) // follows, less and less
const mix = (a: number, b: number, p: number) => a + (b - a) * p

export type Events = { ready(): void; pull(state: 'idle' | 'pulling' | 'armed'): void; torn(): void }

// ---------- how he looks

const vertex = /* glsl */ `
  attribute vec2 place; varying vec2 p; varying vec3 n;
  void main() { p = place; n = normal; gl_Position = projectionMatrix * viewMatrix * vec4(position, 1.); }`

// p: across (-75..75) and down from the top of his head, in his own units
const shape = /* glsl */ `
  varying vec2 p; varying vec3 n;
  uniform float len, blink, face;
  float box(vec2 q, vec2 h, float r) { vec2 d = abs(q) - h + r; return length(max(d, 0.)) + min(max(d.x, d.y), 0.) - r; }
  float teeth(float x) { return ${BITE.toFixed(2)} * abs(fract(x / 37.5 + .5) - .5) * 2.; }`

const paper = /* glsl */ `
  ${shape}
  uniform sampler2D print;
  void main() {
    float d = box(p - vec2(0., len * .5 + 40.), vec2(75., len * .5 + 40.), face > .5 ? ${(3.4 * K).toFixed(2)} : 1.);
    d = max(d, (p.y - len + teeth(p.x)) * .79);
    d = max(d, 6.9 - length(vec2(abs(p.x) - 75., p.y - len + ${(8 * K).toFixed(2)})) * face - (1. - face) * 99.);
    if (face > .5) {
      float open = 6.7 * (1. - .86 * blink);
      d = max(d, -box(vec2(abs(p.x) - 29.4, p.y - 58.9), vec2(27.2, open), min(6.7, open)));
      d = max(d, -box(vec2(p.x, p.y - 100.), vec2(27.2, 11.7), 8.9));
    } else d = max(d, (teeth(p.x + 18.75) - p.y) * .79);
    float a = clamp(.5 - d / fwidth(d), 0., 1.);
    if (a < .01) discard;
    vec3 m = normalize(gl_FrontFacing ? n : -n);
    float lit = dot(m, normalize(vec3(-.5, .55, .68)));
    vec3 c = gl_FrontFacing ? vec3(.969, .918, .847) : vec3(.9, .84, .78);
    float ink = texture2D(print, vec2(p.x / 150. + .5, 1. - p.y / ${(PRINT.h / PRINT.scale).toFixed(1)})).a * (gl_FrontFacing ? 1. : .1) * (1. - face); // only the torn piece has words on it
    c = mix(c, vec3(.11, 0., .792), ink);
    c *= mix(vec3(.8, .75, .88), vec3(1.), smoothstep(-.1, .66, lit)); // his shadows take a little of the page's blue
    c += .07 * smoothstep(.86, 1., lit);
    gl_FragColor = vec4(c * a, a);
  }`

const shade = /* glsl */ `
  ${shape}
  void main() {
    float d = box(p - vec2(0., len * .5), vec2(72., len * .5), 20.);
    gl_FragColor = vec4(.03, 0., .22, 1.) * .42 * (1. - smoothstep(-22., 24., d)) * (1. + 0. * (n.x + blink + face));
  }`

function ticket(title: string) {
  const canvas = Object.assign(document.createElement('canvas'), { width: PRINT.w, height: PRINT.h }), c = canvas.getContext('2d')!
  c.scale(PRINT.scale, PRINT.scale); c.textAlign = 'center'; c.textBaseline = 'middle'
  for (const [s, y, font] of [[title, 52, '800 25px'], ['for your Mac', 78, '500 14px']] as const) { c.font = `${font} -apple-system, "Mona Sans Variable", sans-serif`; c.fillText(s, WIDE / 2, y, WIDE - 28) }
  const t = new CanvasTexture(canvas); t.anisotropy = 4
  return t
}

// ---------- a strip of paper

class Strip {
  x = new Float32Array(JOINTS + 1); y = new Float32Array(JOINTS + 1)
  px = new Float32Array(JOINTS + 1); py = new Float32Array(JOINTS + 1)
  len: number; scale = 1; turn = 0; stir = 0
  uniforms
  meshes: Mesh[]
  constructor(len: number, print: CanvasTexture, face: number) {
    this.len = len
    this.uniforms = { len: { value: len }, blink: { value: 0 }, face: { value: face }, print: { value: print } }
    const make = (fragmentShader: string, order: number) => {
      const g = new BufferGeometry(), count = (JOINTS + 1) * (ACROSS + 1), index: number[] = []
      for (const [name, size] of [['position', 3], ['normal', 3], ['place', 2]] as const) g.setAttribute(name, new BufferAttribute(new Float32Array(count * size), size).setUsage(DynamicDrawUsage))
      for (let i = JOINTS - 1; i >= 0; i--) for (let j = 0; j < ACROSS; j++) { // the head last: his face is never under his own paper
        const a = i * (ACROSS + 1) + j, b = a + ACROSS + 1
        index.push(a, b, a + 1, a + 1, b, b + 1)
      }
      g.setIndex(index)
      const m = new Mesh(g, new ShaderMaterial({ vertexShader: vertex, fragmentShader, uniforms: this.uniforms, side: DoubleSide, transparent: true, premultipliedAlpha: true, depthTest: false }))
      m.frustumCulled = false; m.renderOrder = order
      return m
    }
    this.meshes = [make(shade, 0), make(paper, 1)]
  }
  put(x: number, y: number) {
    for (let i = 0; i <= JOINTS; i++) { this.x[i] = this.px[i] = x; this.y[i] = this.py[i] = y + (i / JOINTS) * this.len * this.scale }
  }
  /** In the air: the middle of the logo at x, y, leaning by `tilt`; `bend` curves only what is under the mask. */
  pose(x: number, y: number, tilt: number, bend: number) {
    const ds = (this.len * this.scale) / JOINTS
    x -= (Math.sin(tilt) * LONG * this.scale) / 2; y -= (Math.cos(tilt) * LONG * this.scale) / 2
    for (let i = 0; i <= JOINTS; i++) {
      this.x[i] = x; this.y[i] = y
      const a = tilt + bend * clamp((((i + 0.5) / JOINTS) * this.len - FACE) / (LONG - FACE))
      x += Math.sin(a) * ds; y += Math.cos(a) * ds
    }
  }
  /** Falling: a chain of points (Verlet) that keeps its length and never bends too tightly. */
  fall(t: number) {
    const { x, y, px, py } = this, n = JOINTS, rest = (this.len * this.scale) / n
    for (let i = 0; i <= n; i++) {
      const s = i / n, vx = (x[i] - px[i]) * 0.974, vy = (y[i] - py[i]) * 0.974
      px[i] = x[i]; py[i] = y[i]
      x[i] += vx + (1500 * s * (Math.sin(t * 1.3 + s * 2.2) + 0.6 * Math.sin(t * 3.1 - s * 5)) + 260 * Math.sin(t * 2.6)) * STEP * STEP
      y[i] += vy + 1000 * STEP * STEP
    }
    const span = 14, bend = (span * this.len) / n / 125 / 2, least = (rest * span * Math.sin(bend)) / bend // a bend of 125
    const spread = (a: number, b: number, d0: number, only: boolean, k: number) => {
      const dx = x[b] - x[a], dy = y[b] - y[a], d = Math.hypot(dx, dy) || 1e-3
      if (only && d >= d0) return
      const f = ((d - d0) / d) * k; x[a] += dx * f; y[a] += dy * f; x[b] -= dx * f; y[b] -= dy * f
    }
    for (let k = 0; k < 14; k++) {
      for (let i = 0; i < n; i++) spread(i, i + 1, rest, false, 0.5)
      for (let i = 0; i + span <= n; i++) spread(i, i + span, least, true, 0.3)
    }
  }
  /** Lay the meshes along the chain. */
  lay(t: number, w: number, h: number) {
    this.uniforms.len.value = this.len
    const { x, y } = this, k = this.scale
    for (const mesh of this.meshes) {
      const shadow = mesh === this.meshes[0], pad = shadow ? 34 : 2, half = shadow ? 104 : 77
      const at = mesh.geometry.attributes, pos = at.position.array, nor = at.normal.array, place = at.place.array
      for (let i = 0, v = 0; i <= JOINTS; i++) {
        const s = mix(-pad, this.len + pad, i / JOINTS), f = clamp((s / this.len) * JOINTS, 0, JOINTS), a = Math.min(Math.floor(f), JOINTS - 1), u = f - a, over = s < 0 ? s : Math.max(s - this.len, 0)
        const a0 = Math.max(a - 1, 0), b1 = Math.min(a + 2, JOINTS)
        let tx = mix(x[a + 1] - x[a0], x[b1] - x[a], u), ty = mix(y[a + 1] - y[a0], y[b1] - y[a], u)
        const d = Math.hypot(tx, ty) || 1; tx /= d; ty /= d
        const cx = mix(x[a], x[a + 1], u) + tx * over * k, cy = mix(y[a], y[a + 1], u) + ty * over * k
        // out of the plane: folds that travel down him, and the turn of the strip about its own middle line
        const loose = this.uniforms.face.value ? clamp((s - FACE) / 150) : clamp((s - 40) / 260), fold = (9 + 16 * this.stir) * loose, phase = s * 0.017 - t * 2.3
        const z = fold * Math.sin(phase), dz = fold * 0.017 * Math.cos(phase)
        const roll = this.turn * (1 - 0.6 * loose) + (0.1 + 0.5 * this.stir) * loose * Math.sin(s * 0.011 - t * 1.6 + 1)
        const cos = Math.cos(roll), sin = Math.sin(roll), sx = -ty * -1, sy = tx // to his right, with y down
        for (let j = 0; j <= ACROSS; j++, v++) {
          const c = (j / ACROSS) * 2 - 1, m = c * half, cup = 0.16 * c
          let wx = cx + sx * m * cos * k, wy = cy - sy * m * cos * k
          const wz = (z + m * sin + 5 * c * c) * k
          if (shadow) { wx += (13 + wz * 0.2) * k; wy += (20 + wz * 0.35) * k }
          pos[v * 3] = wx - w / 2; pos[v * 3 + 1] = h / 2 - wy; pos[v * 3 + 2] = shadow ? 0 : wz
          // normal: across × towards the head, in the world's axes (y up)
          const ax = sx * cos, ay = sy * cos, az = sin, ux = -tx, uy = ty, uz = -dz
          let nx = ay * uz - az * uy, ny = az * ux - ax * uz, nz = ax * uy - ay * ux
          nx -= ax * cup; ny -= ay * cup; nz -= az * cup
          nor[v * 3] = nx; nor[v * 3 + 1] = ny; nor[v * 3 + 2] = nz
          place[v * 2] = m; place[v * 2 + 1] = s
        }
      }
      at.position.needsUpdate = at.normal.needsUpdate = at.place.needsUpdate = true
    }
  }
}

// ---------- the page

/** `canvas` starts at the top of the page and scrolls with it; he floats where `still`, the plain logo, is laid out. */
export function start(canvas: HTMLCanvasElement, handle: HTMLElement, still: HTMLElement, on: Events, title: string) {
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches
  const gl = new WebGLRenderer({ canvas, alpha: true, antialias: true, premultipliedAlpha: true }) // throws without WebGL: the page then keeps the plain logo
  const scene = new Scene(), camera = new PerspectiveCamera(45, 1, 10, 10000), words = ticket(title)
  const him = new Strip(LONG, words, 1), piece = new Strip(118, words, 0)
  scene.add(...him.meshes, ...piece.meshes)
  let w = 0, h = 0, falling = false
  const home = { x: 0, y: 0 }

  const measure = () => {
    w = canvas.clientWidth; h = canvas.clientHeight
    gl.setPixelRatio(Math.min(devicePixelRatio, 2)); gl.setSize(w, h, false)
    camera.aspect = w / h; camera.position.z = h / 2 / Math.tan((camera.fov * Math.PI) / 360); camera.updateProjectionMatrix()
    const r = still.getBoundingClientRect()
    him.scale = r.width / WIDE; home.x = r.x + scrollX + r.width / 2; home.y = r.y + scrollY + r.height / 2
  }

  // How far he is from home, how he leans, how his paper trails, and how much of it is out: each a spring.
  const spring = () => ({ at: 0, speed: 0 }), dx = spring(), dy = spring(), tilt = spring(), bend = spring(), more = spring()
  const pull = (s: { at: number; speed: number }, to: number, stiff: number, damp: number) => { s.speed += ((to - s.at) * stiff - s.speed * damp) * STEP; s.at += s.speed * STEP }

  // ---------- pull him
  const hand = { x: -999, y: -999, fromX: 0, fromY: 0, held: false, arm: false }
  const down = (e: PointerEvent) => {
    if (e.button) return
    e.preventDefault(); handle.setPointerCapture(e.pointerId)
    hand.x = hand.fromX = e.pageX; hand.y = hand.fromY = e.pageY; hand.held = true; on.pull('pulling')
  }
  const move = (e: PointerEvent) => {
    const vx = e.pageX - hand.x, vy = e.pageY - hand.y; hand.x = e.pageX; hand.y = e.pageY
    if (hand.held || calm || Math.abs(vx) + Math.abs(vy) > 200) return
    const near = Math.exp(-(((home.x - hand.x) / (110 * him.scale)) ** 2) - ((home.y - hand.y) / (120 * him.scale)) ** 2) // the pointer going by moves the air
    dx.speed += vx * near * 1.6; dy.speed += vy * near * 1.6; bend.speed += vx * near * 0.03
  }
  const up = () => {
    if (!hand.held) return
    hand.held = false; on.pull('idle')
    if (hand.arm) { hand.arm = false; tear(); on.torn() }
  }
  const drop = () => { hand.arm = false; up() }
  /** A piece comes off his end and falls down the page. */
  const tear = () => {
    piece.scale = him.scale
    piece.put(him.x[JOINTS], Math.min(him.y[JOINTS], home.y + (LONG / 2) * him.scale) - 48 * him.scale); falling = true
    for (let i = 0; i <= JOINTS; i++) { piece.px[i] = piece.x[i] + 2.5 - (i / JOINTS) * 1.3 * him.scale; piece.py[i] = piece.y[i] + 3.5 } // a small hop, never as high as his mouth, then down
    if (!calm) { dy.speed = -260 * him.scale; tilt.speed += 1.2 }
  }
  handle.addEventListener('pointerdown', down); addEventListener('pointermove', move, { passive: true })
  handle.addEventListener('pointerup', up); handle.addEventListener('pointercancel', drop)

  // ---------- the clock
  let here = true, frame = 0, last = performance.now(), left = 0, t = 0, blinkAt = 2.2
  const tick = (now: number) => {
    if (here || falling) frame = requestAnimationFrame(tick) // off the screen he rests, but a falling piece falls to the end
    const dt = Math.min((now - last) / 1000, 0.05); last = now; left += dt
    const k = him.scale, gx = hand.x - hand.fromX, gy = hand.y - hand.fromY
    const toX = hand.held ? soft(gx, 110 * k) : 0, toY = hand.held ? soft(gy, gy > 0 ? 26 * k : clamp(home.y - (LONG * k) / 2 - 64, 1, 110 * k)) : 0 // he comes along, never under the menu bar, and not far down: there his paper gives
    const out = hand.held ? soft(Math.max(gy - toY, 0) / k, 150) : 0
    if (hand.held && out > TEAR !== hand.arm) { hand.arm = out > TEAR; on.pull(hand.arm ? 'armed' : 'pulling') }
    while (left > STEP) {
      left -= STEP; t += STEP
      const air = calm ? 0 : 1, tight = hand.held ? 420 : 46, damp = hand.held ? 38 : 7
      pull(dx, toX, tight, damp); pull(dy, toY, tight, damp)
      pull(more, out, hand.held ? 900 : 210, hand.held ? 55 : 15)
      pull(tilt, hand.held ? soft(gx / (260 * k), 0.4) : air * (0.07 + 0.045 * Math.sin(t * 0.9)), 60, 9)
      pull(bend, air * (hand.held ? 0 : 0.16 * Math.sin(t * 1.5)) - soft(dx.speed / (900 * k), 0.6), 90, 10)
      if (falling) piece.fall(t)
    }
    if (falling && Math.min(piece.y[0], piece.y[JOINTS]) > h + 60) falling = false
    const eye = hand.x > -900 && !calm ? clamp((hand.x - home.x) / 500, -1, 1) : 0
    him.turn += (eye * 0.34 + (calm ? 0 : 0.1 * Math.sin(t * 0.7)) - him.turn) * (1 - Math.exp(-dt * 4))
    if (t > blinkAt + 0.16) blinkAt = t + (Math.random() < 0.25 ? 0.12 : 2 + Math.random() * 3.5)
    him.uniforms.blink.value = hand.held ? 0.75 : calm ? 0 : clamp(1 - Math.abs(t - blinkAt - 0.08) / 0.08)
    piece.turn = Math.sin(t * 2.1) * 0.7; piece.stir = 0.5
    him.len = LONG + Math.max(more.at, -12)
    const bob = calm ? 0 : 5.5 * k * Math.sin(t * 1.15)
    him.pose(home.x + dx.at, home.y + dy.at + bob, tilt.at, bend.at)
    him.lay(t, w, h); if (falling) piece.lay(t, w, h)
    for (const m of piece.meshes) m.visible = falling
    const wide = WIDE * k // the invisible grip that lies on him
    Object.assign(handle.style, { width: `${wide}px`, height: `${him.len * k}px`, transformOrigin: '50% 0', transform: `translate(${him.x[0] - wide / 2}px,${him.y[0]}px) rotate(${-tilt.at}rad)` })
    gl.render(scene, camera)
  }

  measure()
  const sized = new ResizeObserver(measure); sized.observe(canvas); sized.observe(still); addEventListener('resize', measure)
  const awake = () => { cancelAnimationFrame(frame); if (!document.hidden) { last = performance.now(); frame = requestAnimationFrame(tick) } }
  const watch = new IntersectionObserver(([e]) => { here = e.isIntersecting; awake() }, { rootMargin: '-45px 0px 0px' }); watch.observe(handle.parentElement!)
  document.addEventListener('visibilitychange', awake); on.ready()

  return {
    tear,
    stop() {
      cancelAnimationFrame(frame); sized.disconnect(); watch.disconnect(); removeEventListener('resize', measure); removeEventListener('pointermove', move)
      document.removeEventListener('visibilitychange', awake); handle.removeEventListener('pointerdown', down); handle.removeEventListener('pointerup', up)
      handle.removeEventListener('pointercancel', drop); gl.dispose()
    },
  }
}
