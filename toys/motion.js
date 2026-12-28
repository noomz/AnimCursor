// The app's movement. See Walker.swift, Pose.swift, Behavior.swift and Yarn.swift in Sources/AnimCursorCore.
//
// One thing differs. In the app, a character that stands still soon looks up at the viewer. Here it keeps
// watching the pointer, and always from the front: nobody on the page shows the visitor the back of the head.
// For the same reason, cats do not stop to wash their faces.
//
// Distances are in desk units: a character is about 110 tall, y points down,
// and (x, y) is where the feet stand. Yaw 0 faces right, a quarter turn faces the viewer.

const { PI, abs, atan2, cos, exp, hypot, max, min, sin, sqrt } = Math;
const mix = (a, b, t) => a + (b - a) * t;
/** How far in front of the characters the thing they look at seems to be, and how high their eyes are. */
const GAZE_DEPTH = 90, EYE_LEVEL = 78;
const clamp = (x, low, high) => min(max(x, low), high);
const wrapped = (angle) => angle - 2 * PI * Math.round(angle / (2 * PI));
const between = (low, high) => low + Math.random() * (high - low);
const shapeOf = (toy) => ({ biscuit: "dog", puff: "cloud", twinkle: "star" })[toy] ?? "cat";

export class Walker {
  yaw = 0.8; turnRate = 0; headYaw = 0; headPitch = 0;
  phase = 0; stride = 0; speed = 0; beat = 0; blink = 0;
  blend = { drag: 0, knead: 0, wave: 0, sleep: 0, dizzy: 0 };
  /** Where the gaze is: yaw like the body's, then pitch. Only means something while `attention` is above 0. */
  aim = [0, 0]; attention = 0;
  time = between(0, 9);
  batCooldown = 0; swatIn = null;
  #pat = null; #stillFor = 0; #hadGaze = false; #nextBlink = this.time + 2;

  constructor(x, y, rope = 92) { Object.assign(this, { x, y, rope }); }

  get isPatting() { return this.#pat !== null; }
  get reach() { return this.#pat === null ? 0 : sin(PI * this.#pat); }
  startPat() { this.#pat = 0; }

  /** After the window shrinks. */
  keepInside(bounds) {
    const room = roomIn(bounds);
    this.x = clamp(this.x, room.left, room.right);
    this.y = clamp(this.y, room.top, room.bottom);
  }

  /** Stays in place on the screen when the size of a desk unit changes. */
  rescale(factor) { [this.x, this.y] = [this.x * factor, this.y * factor]; }

  /** `stays` keeps the feet where they are and the eyes on the target. `gaze` is something else to look at. */
  step(target, { avoiding = [], gesture = null, gaze = null, bounds, stays = false }, dt) {
    this.time += dt;
    this.beat += dt * 9;
    const { blend } = this;
    for (const [key, mood, rate] of [["drag", "drag", 11], ["knead", "scroll", 11], ["wave", "wave", 11], ["dizzy", "dizzy", 11], ["sleep", "sleep", 4]]) {
      blend[key] += ((gesture === mood ? 1 : 0) - blend[key]) * min(1, dt * rate);
    }
    const lift = mix(34, 14, blend.drag), dx = target.x - this.x, dy = target.y - (this.y - lift);
    if (stays) this.#move(this, dt);
    else {
      const isRooted = ["sleep", "dizzy", "wave"].includes(gesture);
      this.#move(spot(this, { target: isRooted ? null : target, rope: mix(this.rope, 66, blend.drag), lift,
        avoiding: gesture === "drag" ? [] : avoiding, bounds, prefersLeft: cos(this.yaw) > 0 }), dt);
    }
    this.#turn(dx, dy, gaze, gesture, dt);
    this.#attend(gaze, dt);
    if (this.#pat !== null) this.#pat = this.#pat + dt / 0.42 > 1 ? null : this.#pat + dt / 0.42;
    const sinceBlink = this.time - this.#nextBlink;
    this.blink = sinceBlink >= 0 && sinceBlink < 0.16 ? sin((sinceBlink / 0.16) * PI) : 0;
    if (sinceBlink > 0.16) this.#nextBlink = this.time + between(2, 5);
  }

  #move(goal, dt) {
    const { x, y } = this;
    if (hypot(goal.x - x, goal.y - y) < 0.5) [this.x, this.y] = [goal.x, goal.y];
    else {
      const ease = min(1, dt * mix(9, 22, this.blend.drag));
      this.x += (goal.x - x) * ease;
      this.y += (goal.y - y) * ease;
    }
    const moved = hypot(this.x - x, this.y - y);
    this.speed = moved / dt;
    this.stride += (min(this.speed / 130, 1) * (1 - this.blend.drag) - this.stride) * min(1, dt * 10);
    this.phase += moved / 74;
    this.#stillFor = this.speed > 12 ? 0 : this.#stillFor + dt;
  }

  #turn(dx, dy, gaze, gesture, dt) {
    const isStanding = this.#stillFor > 0.5 && gesture !== "drag";
    // Straight above or below is on neither side, so the body keeps the side it has.
    const sideways = gaze ? gaze.x - this.x : dx, side = abs(sideways) > 40 ? sideways : cos(this.yaw);
    let goal = atan2(dy * 1.25, dx);
    let look = goal, pitch = -dy / 420;
    if (isStanding) {
      goal = side >= 0 ? 0.75 : PI - 0.75;
      look = atan2(GAZE_DEPTH, dx);
      pitch = atan2(-dy + 34 - EYE_LEVEL, hypot(dx, GAZE_DEPTH));
    }
    if (gesture === "wave") goal = 1.25;
    let error = wrapped(goal - this.yaw);
    // Left to right and back again swings past the viewer, so the face stays in sight.
    if (abs(error) > 2 && sin(this.yaw) > -0.6 && sin(this.yaw + error / 2) < 0) error -= (error > 0 ? 1 : -1) * 2 * PI;
    this.turnRate += (error * 60 - this.turnRate * 13) * dt;
    this.yaw += this.turnRate * dt;
    if (gaze) return;
    const headYaw = clamp(wrapped(look - this.yaw), -0.85, 0.85) * (1 - this.blend.wave);
    this.headYaw += (headYaw - this.headYaw) * min(1, dt * 12);
    this.headPitch += (clamp(pitch, -0.25, 0.3) - this.headPitch) * min(1, dt * 8);
  }

  /** The head turns half of the way to the gaze and the eyes do the rest, so the face stays in sight. */
  #attend(gaze, dt) {
    const isNew = !this.#hadGaze;
    this.#hadGaze = gaze !== null;
    this.attention += ((gaze ? 1 : 0) - this.attention) * min(1, dt * 14);
    if (!gaze) return;
    const dx = gaze.x - this.x, up = this.y - EYE_LEVEL - gaze.y;
    const goal = [atan2(GAZE_DEPTH, dx), atan2(up, hypot(dx, GAZE_DEPTH))], ease = isNew ? 1 : min(1, dt * 20);
    this.aim = this.aim.map((angle, i) => mix(angle, goal[i], ease));
    this.headYaw += (clamp(0.55 * wrapped(this.aim[0] - this.yaw), -0.85, 0.85) - this.headYaw) * min(1, dt * 12);
    this.headPitch += (clamp(this.aim[1], -0.25, 0.3) - this.headPitch) * min(1, dt * 8);
  }
}

/** Where the feet can be with the whole body in sight. */
const roomIn = ({ left, right, top, bottom }) => ({ left: left + 50, right: right - 50, top: top + 100, bottom: bottom - 4 });

/** Where a character may stand. Moves the point as little as each rule needs, until nothing changes. */
function spot(start, { target, rope, lift, avoiding, bounds, prefersLeft }) {
  const wide = 78, tall = 84;
  const room = roomIn(bounds);
  const offset = (point, at) => [(point.x - at.x) / wide, (point.y - (at.y - 58)) / tall];
  const covers = (point, at) => hypot(...offset(point, at)) < 0.995;
  const at = { x: start.x, y: start.y };
  for (let i = 0; i < 40; i++) {
    const { x, y } = at;
    if (target) {
      const dx = target.x - at.x, dy = target.y - (at.y - lift), distance = hypot(dx, dy);
      if (distance > rope) {
        at.x += (dx / distance) * (distance - rope);
        at.y += (dy / distance) * (distance - rope);
      }
    }
    for (const point of avoiding) {
      if (!covers(point, at)) continue;
      const [ex, ey] = offset(point, at), step = sqrt(1 - ey * ey) * wide, left = point.x - step, right = point.x + step;
      at.x = ((ex === 0 ? prefersLeft : ex > 0) && left >= room.left) || right > room.right ? left : right;
    }
    at.x = clamp(at.x, room.left, room.right);
    at.y = clamp(at.y, room.top, room.bottom);
    if (hypot(at.x - x, at.y - y) < 0.01) return at;
  }
  return avoiding.some((point) => covers(point, start)) ? at : { x: start.x, y: start.y };
}

/** Everything the renderer needs for one frame. Body units: x forward, y up, z to the character's left. */
export function poseOf(w, toy) {
  const shape = shapeOf(toy), b = w.blend, t = w.time;
  const pose = {
    yaw: w.yaw, bank: 0, squash: 1, low: 0, pitch: 0, blink: w.blink, spin: t * 1.6, look: [0, 0, 0], nod: [0, 0], feet: [], tail: [],
    eyes: b.sleep > 0.5 ? 2 : b.dizzy > 0.4 ? 4 : b.drag > 0.5 ? 3 : b.knead > 0.5 || b.wave > 0.5 ? 1 : 0,
  };
  const hasLegs = shape === "cat" || shape === "dog";
  if (hasLegs) poseLegs(pose, w, shape === "dog");
  else poseFloating(pose, w, shape === "cloud");
  // Whatever the face does not cover is left to the eyes. Flat bodies cannot nod.
  const [turn, nod] = hasLegs ? pose.look : [0, 0];
  pose.glance = [wrapped(w.aim[0] - pose.yaw - turn), w.aim[1] - nod].map((left) => w.attention * clamp(left / 0.5, -1, 1));
  return pose;
}

const easing = (point) => (goal, amount) => goal.forEach((g, i) => { point[i] = mix(point[i], g, amount); });

function poseLegs(pose, w, isDog) {
  const b = w.blend, t = w.time, step = w.phase * 2 * PI, awake = 1 - b.sleep;
  pose.low = 0.10 * b.drag + 0.03 * b.knead + 0.25 * b.sleep;
  pose.pitch = 0.62 * b.wave + 0.16 * b.knead - 0.05 * b.drag;
  pose.nod = [0.09 * b.sleep + 0.03 * b.drag, -0.15 * b.sleep - 0.05 * b.drag];
  pose.bank = clamp(-w.turnRate * 0.03, -0.12, 0.12) + 0.07 * b.dizzy * sin(t * 5);
  const breath = mix(0.008 * sin(t * 2.4) * (1 - w.stride), 0.022 * sin(t * 1.6), b.sleep);
  pose.squash = 1 + 0.03 * w.reach + 0.02 * w.stride * cos(step * 2) + breath + 0.018 * b.knead * cos(w.beat * 2);
  pose.look = [
    mix(w.headYaw, 0.25 * sin(t * 5), b.dizzy) * awake,
    w.headPitch * awake + 0.03 * w.stride * sin(step * 2) - 0.5 * b.wave - 0.10 * b.knead - 0.10 * b.sleep + 0.14 * b.dizzy * cos(t * 5),
    0.05 * sin(t * 0.9) * awake + 0.16 * b.sleep + 0.10 * b.wave * sin(t * 6.5),
  ];
  for (let i = 0; i < 4; i++) {
    const isFront = i < 2, side = i % 2 === 0 ? 1 : -1, a = step + (i === 0 || i === 3 ? 0 : PI);
    const foot = [(isFront ? 0.17 : -0.38) + 0.17 * w.stride * cos(a), 0.10 + 0.13 * w.stride * max(0, -sin(a)), side * 0.155], ease = easing(foot);
    if (i === 0) ease([0.64, 0.46, 0.17], w.reach);
    if (isFront) {
      ease([0.80, 0.20, side * 0.10], b.drag);
      ease([0.34, 0.10 + 0.17 * max(0, side * sin(w.beat)), side * 0.13], b.knead);
      ease([0.30, 0.09, side * 0.12], b.sleep);
    } else {
      ease([-0.62 + 0.05 * sin(t * 9 + side), 0.10, side * 0.19], b.drag);
      ease([-0.20, 0.10, side * 0.21], b.knead * 0.8);
      ease([-0.26, 0.09, side * 0.20], b.sleep);
    }
    foot[2] *= 1 + 0.45 * b.dizzy;
    // The body rears and sinks, but planted feet stay on the ground.
    const dx = foot[0] + 0.38, dy = foot[1] - 0.10, c = cos(pose.pitch), s = sin(pose.pitch);
    foot[0] = dx * c + dy * s - 0.38;
    foot[1] = -dx * s + dy * c + 0.10 + pose.low;
    if (i === 0) ease([0.55, 0.70 + 0.04 * cos(t * 13), 0.49 + 0.06 * sin(t * 13)], b.wave);
    if (i === 1) ease([0.24, 0.24, -0.12], b.wave);
    pose.feet.push(foot);
  }
  const wag = isDog ? 9.5 : 2.1, segment = isDog ? 0.052 : 0.074;
  const sway = ((isDog ? 0.8 : 0.55) * sin(t * wag) * (1 - 0.4 * w.stride) - w.turnRate * 0.5) * awake;
  let joint = [-0.50, 0.50, 0], up = mix(mix(0.55, -0.75, b.sleep), 0.60, b.wave), side = 0;
  for (let i = 0; i < 10; i++) {
    pose.tail.push(joint);
    side += (sway * 0.14 + 0.045 * awake * sin(t * wag - i * 0.32)) * (1 - b.wave) + 0.34 * b.sleep;
    up += mix(0.135, 0.085, b.sleep) * (1 - b.wave);
    joint = [joint[0] - segment * cos(up) * cos(side), joint[1] + segment * sin(up), joint[2] + segment * sin(side) * 0.95 * mix(1, cos(up), b.sleep)];
  }
}

function poseFloating(pose, w, isCloud) {
  const b = w.blend, t = w.time;
  pose.yaw = PI / 2 + 0.75 * sin(w.yaw - PI / 2 + w.headYaw * 0.5 * (1 - b.wave));
  pose.low = -mix(0.17 + 0.045 * sin(t * 2.2), -0.02, b.sleep) - 0.12 * b.knead * abs(sin(w.beat * 0.5));
  pose.pitch = -0.16 * w.stride - 0.28 * b.drag + 0.12 * b.wave - 0.10 * b.sleep;
  pose.bank = clamp(-w.turnRate * 0.05, -0.2, 0.2) + 0.16 * b.dizzy * sin(t * 5) + 0.10 * b.wave * sin(t * 6.5);
  pose.squash = 1 + 0.02 * sin(t * 2.2 + 1) + 0.05 * w.reach + 0.07 * b.knead * cos(w.beat) + mix(0, -0.07 + 0.02 * sin(t * 1.6), b.sleep) - 0.04 * w.stride;
  for (const side of [1, -1]) {
    const hand = isCloud ? [0.16, 0.42, side * 0.60] : [0, 0.70, side * 0.30], ease = easing(hand);
    if (side > 0) ease([0.80, 0.55, 0.22], w.reach);
    ease([0.74, 0.46, side * 0.20], b.drag);
    ease([0.46, 0.34 + 0.20 * max(0, side * sin(w.beat)), side * 0.24], b.knead);
    if (side > 0) ease([0.18, 1.02 + 0.05 * cos(t * 13), 0.84 + 0.10 * sin(t * 13)], b.wave);
    pose.feet.push(hand);
  }
  pose.feet.push([0, 0, 0], [0, 0, 0]);
  pose.tail = Array.from({ length: 10 }, () => [0, 0, 0]);
}

/** Reads what the hand is doing. */
export class Behavior {
  gesture = null;
  #previous = null; #lastActivity = 0; #clickedAt = -Infinity; #clickPosition = null;
  #wavedAt = -Infinity; #scrolledAt = -Infinity; #dizzyUntil = -Infinity; #stroke = 0; #turns = [];

  constructor(sleepAfter) { this.sleepAfter = sleepAfter; }

  update(now) {
    const { time, x, y, isDown, clicked, rightClicked, scrolled, typed } = now, previous = this.#previous;
    this.#previous = now;
    if (!previous) { this.#lastActivity = time; return; }
    const dx = x - previous.x;
    if (dx || y !== previous.y || isDown || clicked || rightClicked || scrolled || typed) this.#lastActivity = time;
    if (scrolled) this.#scrolledAt = time;
    if (rightClicked) this.#wavedAt = time;
    if (clicked) [this.#clickedAt, this.#clickPosition] = [time, { x, y }];
    if (this.#shakes(dx, time) && !isDown) this.#dizzyUntil = time + 2.6;
    const sinceClick = time - this.#clickedAt, from = this.#clickPosition;
    this.gesture = isDown && (sinceClick > 0.42 || (from && hypot(x - from.x, y - from.y) > 6)) ? "drag"
      : time < this.#dizzyUntil ? "dizzy"
      : time - this.#wavedAt < 1.9 ? "wave"
      : sinceClick < 0.42 ? "press"
      : time - this.#scrolledAt < 0.6 ? "scroll"
      : time - this.#lastActivity > this.sleepAfter ? "sleep"
      : null;
  }

  /** Six long strokes from side to side within a second. */
  #shakes(dx, time) {
    if (!dx) return false;
    if (dx > 0 === this.#stroke > 0 || !this.#stroke) { this.#stroke += dx; return false; }
    if (abs(this.#stroke) > 50) this.#turns.push(time);
    this.#stroke = dx;
    this.#turns = this.#turns.filter((turn) => time - turn <= 1);
    if (this.#turns.length < 6) return false;
    this.#turns = [];
    return true;
  }
}

export class Yarn {
  static radius = 24;
  z = 120; age = 0; thread = [];
  /** Column by column. */
  orientation = [1, 0, 0, 0, 1, 0, 0, 0, 1];
  #rise = 0;

  constructor(x, y, velocity) { Object.assign(this, { x, y, velocity }); this.thread.push({ x, y }); }

  get center() { return { x: this.x, y: this.y - Yarn.radius - this.z }; }

  hit(angle, power) {
    this.velocity.x += cos(angle) * power;
    this.velocity.y += sin(angle) * power * 0.7;
    this.#rise = max(this.#rise, power * 0.35);
  }

  bump(x, y) {
    const speed = hypot(x, y), scale = min(1, 900 / speed);
    if (speed <= 90) return;
    this.velocity = { x: x * scale, y: y * scale };
    this.#rise = max(this.#rise, 120);
  }

  step(bounds, dt) {
    this.age += dt;
    this.#rise -= 1500 * dt;
    this.z += this.#rise * dt;
    if (this.z < 0) [this.z, this.#rise] = [0, this.#rise < -90 ? -this.#rise * 0.45 : 0];
    const friction = exp(-dt * (this.z > 0 ? 0.3 : 1.15)), v = this.velocity, { x, y } = this, r = Yarn.radius;
    v.x *= friction;
    v.y *= friction;
    if (hypot(v.x, v.y) < 6) v.x = v.y = 0;
    this.x += v.x * dt;
    this.y += v.y * dt;
    if (this.x < bounds.left + r || this.x > bounds.right - r) v.x *= -0.8;
    if (this.y < bounds.top + 60 || this.y > bounds.bottom - 6) v.y *= -0.8;
    this.x = clamp(this.x, bounds.left + r, bounds.right - r);
    this.y = clamp(this.y, bounds.top + 60, bounds.bottom - 6);
    const dx = this.x - x, dy = this.y - y, distance = hypot(dx, dy);
    if (distance > 0) this.orientation = rolled(this.orientation, dy / distance, dx / distance, distance / r);
    const last = this.thread.at(-1);
    if (hypot(this.x - last.x, this.y - last.y) > 9) {
      this.thread.push({ x: this.x, y: this.y });
      if (this.thread.length > 90) this.thread.shift();
    }
  }
}

/** Turns a rotation by an angle around the axis (ax, ay, 0). */
function rolled(m, ax, ay, angle) {
  const c = cos(angle), s = sin(angle), k = 1 - c;
  const r = [c + ax * ax * k, ax * ay * k, -ay * s, ax * ay * k, c + ay * ay * k, ax * s, ay * s, -ax * s, c];
  return m.map((_, i) => { const row = i % 3, col = i - row; return r[row] * m[col] + r[3 + row] * m[col + 1] + r[6 + row] * m[col + 2]; });
}

/** Reaches for a nearby ball, and sends it off when the paw lands. */
export function play(walker, ball, dt) {
  const dx = ball.x - walker.x, dy = ball.y - walker.y;
  walker.batCooldown -= dt;
  if (hypot(dx, dy * 1.4) < 112 && walker.batCooldown < 0 && ball.z < 40) {
    walker.startPat();
    walker.batCooldown = between(0.9, 2.2);
    walker.swatIn = 0.16;
  }
  if (walker.swatIn === null) return;
  walker.swatIn -= dt;
  if (walker.swatIn <= 0) {
    walker.swatIn = null;
    ball.hit(atan2(dy, dx) + between(-0.75, 0.75), between(260, 520));
  }
}
