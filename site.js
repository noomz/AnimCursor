import { Behavior, Walker, Yarn, play, poseOf } from "./toys/motion.js";
import { BOX, LIFT, Renderer, YARN_BOX } from "./toys/renderer.js";

const page = document.documentElement;
const find = (selector) => document.querySelector(selector);
const seconds = () => performance.now() / 1000;
const calm = matchMedia("(prefers-reduced-motion: reduce)");

/** Where the hand is, in CSS pixels of the window. Null until it moves. */
let pointer = null;
/** Where the text cursor is while someone types in the note, in the same pixels. */
let caret = null;
let typedAt = -Infinity;
let isSoft = true;
/** Drops when the computer cannot keep up. */
let quality = 1;
/** Canvas pixels per CSS pixel. */
const sharpness = () => Math.min(devicePixelRatio, 2) * quality;
let renderer;

/** Zs over a sleeper and stars around a dizzy head. `x` and `y` are the feet, `unit` is one desk unit in pixels. */
function doodle(context, { blend, time, yaw }, x, y, unit) {
  context.save();
  context.translate(x, y);
  context.scale(unit, unit);
  context.lineJoin = "round";
  context.textAlign = "center";
  for (let i = 0; i < 3 && blend.sleep > 0.02; i++) {
    const u = (time * 0.38 + i / 3) % 1;
    context.globalAlpha = blend.sleep * Math.min(1, u * 5, (1 - u) * 3);
    context.font = `900 ${24 * (0.6 + 0.6 * u)}px Nunito, sans-serif`;
    context.lineWidth = 5;
    context.strokeStyle = "#17334a";
    context.fillStyle = "#fff";
    const at = [46 + 26 * u + 5 * Math.sin(u * 7), -(80 + 58 * u)];
    context.strokeText("z", ...at);
    context.fillText("z", ...at);
  }
  for (let i = 0; i < 4 && blend.dizzy > 0.02; i++) {
    const a = time * 4.4 + (i * Math.PI) / 2, size = 1 + 0.28 * Math.sin(a);
    context.save();
    context.globalAlpha = blend.dizzy;
    context.translate(Math.cos(yaw) * 22 + Math.cos(a) * 46, -(118 - Math.sin(a) * 11));
    context.rotate(-a * 0.4);
    context.scale(size, size);
    context.beginPath();
    for (let k = 0; k < 10; k++) {
      const angle = (k * Math.PI) / 5 - Math.PI / 2, r = k % 2 ? 3.25 : 6.5;
      context.lineTo(r * Math.cos(angle), r * Math.sin(angle));
    }
    context.closePath();
    [context.fillStyle, context.strokeStyle, context.lineWidth] = ["#ffd45e", "#7a4a17", 3.5];
    context.stroke();
    context.fill();
    context.restore();
  }
  context.restore();
}

/** Sizes a canvas and clears it. Returns its context. */
function prepare(canvas, width, height) {
  if (canvas.width !== width || canvas.height !== height) [canvas.width, canvas.height] = [width, height];
  const context = canvas.getContext("2d");
  context.clearRect(0, 0, width, height);
  return context;
}

/** What each figure on the page does. A function gets the figure, the time and the time step. */
const acts = {
  watch: (figure, now, dt) => figure.walker.step(figure.towardPointer(), { stays: true, gaze: caret && figure.toward(caret) }, dt),
  sleep(figure, now, dt) {
    const target = figure.towardPointer(), isNear = pointer && Math.hypot(target.x, target.y + 40) < 95;
    figure.walker.step(target, { stays: true, gesture: isNear ? null : "sleep" }, dt);
  },
  wave: (figure, now, dt) => figure.walker.step({ x: 60, y: 20 }, { stays: true, gesture: "wave" }, dt),
  scroll: (figure, now, dt) => figure.walker.step({ x: 60, y: 20 }, { stays: true, gesture: "scroll" }, dt),
  dizzy: (figure, now, dt) => figure.walker.step({ x: 60, y: 20 }, { stays: true, gesture: "dizzy" }, dt),
  drag: (figure, now, dt) => figure.walker.step({ x: 60, y: 45 + 12 * Math.sin(now * 3) }, { stays: true, gesture: "drag" }, dt),
  press(figure, now, dt) {
    if (now > (figure.next ?? 0)) {
      figure.walker.startPat();
      figure.next = now + 1.3;
    }
    figure.walker.step({ x: 80, y: 10 }, { stays: true }, dt);
  },
  /** Follows a pointer that goes from one end of the patch to the other. */
  run(figure, now, dt) {
    const { walker } = figure, end = figure.width / 2 + 10;
    figure.side ??= 1;
    if (walker.speed > 14) figure.next = now + 0.9;
    else if (now > (figure.next ?? 0)) [figure.side, figure.next] = [-figure.side, now + 0.9];
    const goal = (figure.goal ?? 0) + Math.sign(figure.side * end - (figure.goal ?? 0)) * 260 * dt;
    figure.goal = Math.max(-end, Math.min(end, goal));
    walker.step({ x: figure.goal, y: -30 }, { bounds: { left: -1e4, right: 1e4, top: -1e4, bottom: 1e4 } }, dt);
  },
};

/** A character that belongs to a place on the page. */
class Figure {
  /** Desk units from top to bottom, and from the bottom edge to the feet. The still pictures match. */
  static height = 176;
  static footing = 24;
  walker = new Walker(0, 0);
  isVisible = false;
  last = 0;

  constructor(box) {
    this.box = box;
    this.canvas = box.querySelector("canvas");
    this.act = acts[box.dataset.act];
    for (let i = 0; i < 240; i++) this.walker.step({ x: 40, y: 20 }, { stays: true, gesture: box.dataset.act === "sleep" ? "sleep" : null }, 1 / 120);
  }

  towardPointer() { return pointer ? this.toward(pointer) : { x: 40, y: 20 }; }

  toward({ x, y }) {
    const { left, width, bottom, height } = this.area, unit = height / Figure.height;
    return { x: (x - left - width / 2) / unit, y: (y - bottom) / unit + Figure.footing };
  }

  draw(now) {
    const dt = Math.min(now - this.last, 0.05);
    this.last = now;
    this.area = this.box.getBoundingClientRect();
    const { width, height } = this.area, scale = Math.min(sharpness(), 1.6), unit = (height * scale) / Figure.height;
    this.width = width / (height / Figure.height);
    this.act(this, now, dt);
    const { walker, canvas } = this, context = prepare(canvas, Math.round(width * scale), Math.round(height * scale));
    const x = canvas.width / 2 + walker.x * unit, y = canvas.height + (walker.y - Figure.footing) * unit, side = Math.round(BOX * unit);
    renderer.toy(context, this.box.dataset.toy, poseOf(walker, this.box.dataset.toy), isSoft, side, Math.round(x - side / 2), Math.round(y - LIFT * unit - side / 2));
    doodle(context, walker, x, y, unit);
    this.box.classList.add("is-drawn");
  }
}

/** The character that follows the visitor around, and the ball it chases. */
class Companion {
  /** CSS pixels per desk unit. */
  static get unit() { return innerWidth < 640 ? 0.85 : 1.2; }
  /** Seconds before the ball is put away. */
  static playTime = 120;
  toy = "mochi";
  yarn = null;
  behavior = new Behavior(9);
  hand = { isDown: false, clicked: false, rightClicked: false, scrolled: false, typed: false };
  greetsUntil = 0;

  unit = Companion.unit;
  lastPointer = null;

  constructor() {
    // Waits outside the window, and walks in when the pointer first moves.
    const { width, height } = this.room;
    this.walker = new Walker(width + 80, height * 0.6);
  }

  get room() {
    const width = page.clientWidth / Companion.unit, height = innerHeight / Companion.unit;
    return { left: 0, top: 0, right: width, bottom: height, width, height };
  }

  /** Follows a change of the window's size. */
  fit() {
    const { unit } = Companion, { room, walker } = this;
    if (unit !== this.unit) {
      walker.rescale(this.unit / unit);
      [this.unit, this.yarn, this.lastPointer] = [unit, null, null];
    }
    if (this.lastPointer) walker.keepInside(room);
  }

  throwYarn() {
    this.fit();
    const { walker, room } = this, fromLeft = walker.x > room.width / 2;
    pointer ??= { x: innerWidth / 2, y: innerHeight / 2 };
    this.yarn = this.yarn ? null : new Yarn(walker.x + (fromLeft ? -240 : 240), walker.y + 30, { x: fromLeft ? -260 : 260, y: 60 });
  }

  step(now, dt) {
    if (!pointer) return;
    const { unit } = Companion, { hand, behavior, room, walker } = this;
    this.fit();
    const at = { x: pointer.x / unit, y: pointer.y / unit };
    // The first thing a hand does may be a press. It needs a moment before it to count from.
    if (!this.lastPointer) behavior.update({ time: now - dt, x: pointer.x, y: pointer.y });
    behavior.update({ time: now, x: pointer.x, y: pointer.y, ...hand });
    if (hand.clicked) walker.startPat();
    hand.clicked = hand.rightClicked = hand.scrolled = hand.typed = false;

    if (this.yarn) {
      const { yarn, lastPointer: from } = this, { center } = yarn;
      if (from && Math.hypot(at.x - center.x, at.y - center.y) < Yarn.radius + 14) yarn.bump((at.x - from.x) / dt, (at.y - from.y) / dt);
      yarn.step(room, dt);
      if (yarn.age > Companion.playTime) this.yarn = null;
    }
    const { yarn } = this;
    this.lastPointer = at;

    let { gesture } = behavior;
    if (now < this.greetsUntil) gesture = "wave";
    const isPlaying = yarn && [null, "press", "sleep"].includes(gesture);
    if (isPlaying) play(walker, yarn, dt);
    // Yarn and every held mood come before the text cursor.
    const gaze = caret && !isPlaying && [null, "press"].includes(gesture) ? { x: caret.x / unit, y: caret.y / unit } : null;
    const avoiding = [at, ...(yarn ? [{ x: yarn.x, y: yarn.y - Yarn.radius }] : [])];
    walker.step(isPlaying ? { x: yarn.x, y: yarn.y - 30 } : at, { avoiding, gaze, gesture: isPlaying ? null : gesture, bounds: room }, dt);
  }

  draw() {
    find(".companion").classList.toggle("is-waiting", !pointer);
    if (!pointer) return;
    const { unit } = Companion, { walker, yarn } = this;
    this.place(find("#friend"), BOX, walker.x, walker.y - LIFT, (context, side) => {
      renderer.toy(context, this.toy, poseOf(walker, this.toy), isSoft, side);
      doodle(context, walker, side / 2, side / 2 + LIFT * unit * sharpness(), unit * sharpness());
    });
    find("#yarn").hidden = !yarn;
    find("#thread").style.visibility = yarn ? "visible" : "hidden";
    if (!yarn) return;
    this.place(find("#yarn"), YARN_BOX, yarn.center.x, yarn.center.y, (context, side) => renderer.yarn(context, yarn.orientation, isSoft, side));
    find("#friend").style.zIndex = walker.y > yarn.y ? 2 : 0; // Whoever stands lower on the screen is closer.
    const points = [...yarn.thread, yarn].map(({ x, y }) => ({ x: x * unit, y: y * unit })), end = points.at(-1);
    let path = `M${points[0].x} ${points[0].y}`;
    for (let i = 1; i < points.length - 1; i++) {
      const [a, b] = [points[i], points[i + 1]];
      path += `Q${a.x} ${a.y} ${(a.x + b.x) / 2} ${(a.y + b.y) / 2}`;
    }
    find("#thread path").setAttribute("d", `${path}L${end.x} ${end.y}`);
  }

  /** Draws a square of `size` desk units around a point. */
  place(canvas, size, x, y, paint) {
    const { unit } = Companion, side = Math.round(size * unit * sharpness()), css = side / sharpness();
    paint(prepare(canvas, side, side), side);
    canvas.style.width = canvas.style.height = `${css}px`;
    canvas.style.transform = `translate(${x * unit - css / 2}px, ${y * unit - css / 2}px)`;
  }
}

const note = find("#note"), mirror = find("#mirror"), mark = document.createElement("i");

/** Finds the text cursor in the note. The mirror behind it holds the same text in the same place, with a mark to measure. */
function findCaret() {
  const { value, selectionStart, selectionEnd, selectionDirection } = note;
  const at = selectionDirection === "backward" ? selectionStart : selectionEnd;
  // The last space gives an empty last line its height.
  mirror.replaceChildren(value.slice(0, at), mark, value.slice(at) + " ");
  const { left, top, bottom } = mark.getBoundingClientRect();
  return { x: left, y: (top + bottom) / 2 };
}

const figures = [...document.querySelectorAll(".toy")].map((box) => new Figure(box));
const byBox = new Map(figures.map((figure) => [figure.box, figure]));
const companion = new Companion();
let request = 0, last = 0, frames = 0, slowness = 0, isPaused = false;

const watcher = new IntersectionObserver((entries) => {
  for (const { target, isIntersecting } of entries) byBox.get(target).isVisible = isIntersecting;
});

function tick() {
  const now = seconds(), gap = now - last, dt = Math.min(Math.max(gap, 0.001), 0.05);
  last = now;
  caret = now - typedAt < 2 ? findCaret() : null;
  companion.step(now, dt);
  companion.draw();
  // Half of the figures in each frame. They move less than the companion, so 30 a second is enough.
  frames += 1;
  figures.filter((figure) => figure.isVisible).forEach((figure, i) => { if ((i + frames) % 2 === 0) figure.draw(now); });

  if (gap < 0.25) slowness += (gap - slowness) * 0.03; // Longer gaps mean a hidden tab, not a slow computer.
  if (slowness > 0.026 && frames > 90 && quality > 0.5) [quality, slowness, frames] = [quality * 0.75, 0, 0];
  for (const button of document.querySelectorAll("[data-yarn]")) {
    const label = companion.yarn ? "Put yarn away" : button.dataset.yarn;
    if (button.textContent !== label) button.textContent = label;
  }
  request = requestAnimationFrame(tick);
}

/** Whether this browser can and should show the live characters. */
function canPlay() {
  if (calm.matches) return false;
  try {
    renderer ??= new Renderer(refresh);
  } catch (error) {
    console.info("Showing still pictures.", error);
    return false;
  }
  return !renderer.isLost;
}

/** Makes the page match the visitor's motion setting, the pause button and the graphics card. */
function refresh() {
  cancelAnimationFrame(request);
  const isLive = canPlay();
  page.classList.toggle("is-live", isLive);
  page.classList.toggle("is-paused", isPaused);
  find("#pause").textContent = isPaused ? "Play" : "Pause";
  for (const button of find("#shelf").querySelectorAll("button")) button.disabled = !isLive;
  if (!isLive) for (const { box } of figures) box.classList.remove("is-drawn");
  if (!isLive || isPaused) return;
  [last, frames, slowness] = [seconds(), 0, 0];
  request = requestAnimationFrame(tick);
}

function setPaused(value) {
  isPaused = value;
  refresh();
}

for (const button of document.querySelectorAll("[data-yarn]")) {
  button.dataset.yarn = button.textContent;
  button.addEventListener("click", () => {
    companion.throwYarn();
    setPaused(false);
  });
}
find("#pause").addEventListener("click", () => setPaused(!isPaused));

find("#shelf").addEventListener("click", ({ target }) => {
  const picked = target.closest("button");
  if (!picked) return;
  for (const button of find("#shelf").querySelectorAll("button")) button.setAttribute("aria-pressed", String(button === picked));
  companion.toy = picked.dataset.pick;
  pointer ??= { x: innerWidth / 2, y: innerHeight / 2 };
  companion.greetsUntil = seconds() + 1.6;
  setPaused(false);
});

for (const type of ["keydown", "input"]) note.addEventListener(type, () => {
  typedAt = seconds();
  companion.hand.typed = true;
  if (isPaused) setPaused(false);
});

find("#looks").addEventListener("click", ({ target }) => {
  if (!target.dataset.look) return;
  for (const button of find("#looks").children) button.setAttribute("aria-pressed", String(button === target));
  isSoft = target.dataset.look === "soft";
  for (const picture of document.querySelectorAll('[data-act="watch"] img')) picture.src = picture.src.replace(/(soft|cartoon)(?=\.webp)/, target.dataset.look);
  // While paused, nothing else draws the new look.
  if (isPaused && page.classList.contains("is-live")) for (const { box } of figures) box.classList.remove("is-drawn");
});

const toast = find(".toast");
find("#moves").addEventListener("click", ({ target }) => {
  if (!target.dataset.move) return;
  toast.setAttribute("class", "toast");
  toast.getBoundingClientRect(); // Restarts the animation when the same move is picked again.
  toast.classList.add(target.dataset.move);
});

const { hand } = companion;
const notice = ({ clientX: x, clientY: y, buttons, isPrimary }) => {
  if (!isPrimary) return;
  pointer = { x, y };
  hand.isDown = (buttons & 1) === 1;
};
const letGo = () => { hand.isDown = false; };
addEventListener("pointermove", notice);
addEventListener("pointerup", notice);
addEventListener("pointercancel", ({ isPrimary }) => { if (isPrimary) letGo(); });
addEventListener("blur", letGo);
addEventListener("pointerdown", (event) => {
  notice(event);
  if (event.isPrimary && event.button === 0) hand.clicked = true;
  if (event.isPrimary && event.button === 2) hand.rightClicked = true;
});
for (const type of ["wheel", "scroll"]) addEventListener(type, () => { hand.scrolled = true; }, { passive: true });

for (const figure of figures) watcher.observe(figure.box);
calm.addEventListener("change", refresh);
page.classList.add("is-ready");
refresh();
