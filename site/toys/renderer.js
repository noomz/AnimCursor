// Draws the app's characters with WebGL. The counterpart of ToyRenderer.swift.
import { toyShader, yarnShader } from "./shader.js";

export const TOYS = ["mochi", "snow", "anya", "biscuit", "puff", "twinkle"];
/** Side of the square a character is drawn in, in desk units. */
export const BOX = 237.5;
/** Height of the middle of that square above the feet. */
export const LIFT = 38;
export const YARN_BOX = 72;
const HALF_WIDTH = 1.525;

const corners = `#version 300 es
out vec2 uv;
void main() {
  uv = vec2(gl_VertexID & 1, gl_VertexID >> 1) * 2.0 - 1.0;
  gl_Position = vec4(uv, 0, 1);
}`;

/** Throws when the browser has no WebGL 2. Calls `changed` when the browser takes the graphics card away or gives it back. */
export class Renderer {
  #canvas = document.createElement("canvas");
  #gl;
  #toy;
  #yarn;

  isLost = false;

  constructor(changed) {
    this.#canvas.width = this.#canvas.height = 1;
    this.#gl = this.#canvas.getContext("webgl2", { alpha: true, premultipliedAlpha: true, antialias: false });
    if (!this.#gl) throw new Error("WebGL 2 is not available");
    this.#load();
    this.#canvas.addEventListener("webglcontextlost", (event) => {
      event.preventDefault(); // Without this, the browser never gives it back.
      this.isLost = true;
      changed();
    });
    this.#canvas.addEventListener("webglcontextrestored", () => {
      this.#load();
      this.isLost = false;
      changed();
    });
  }

  #load() {
    this.#toy = this.#program(toyShader);
    this.#yarn = this.#program(yarnShader);
  }

  /** Draws into the middle of a 2D context, `side` pixels across. */
  toy(context, name, pose, isSoft, side, x = 0, y = 0) {
    const data = new Float32Array(76), put = (row, ...values) => data.set(values, row * 4);
    pose.feet.forEach((foot, i) => put(i, ...foot));
    pose.tail.forEach((joint, i) => put(4 + i, ...joint));
    put(14, ...pose.look);
    put(15, pose.yaw, pose.bank, pose.squash, pose.low);
    put(16, pose.pitch, pose.blink, pose.spin, pose.eyes);
    put(17, ...pose.nod, TOYS.indexOf(name), isSoft ? 1 : 0);
    put(18, HALF_WIDTH, (2 * HALF_WIDTH) / side);
    this.#draw(context, this.#toy, side, x, y, (gl, at) => {
      gl.uniform4fv(at("feet"), data.subarray(0, 16));
      gl.uniform4fv(at("tail"), data.subarray(16, 56));
      ["look", "body", "face", "misc", "view"].forEach((field, i) => gl.uniform4fv(at(field), data.subarray(56 + i * 4, 60 + i * 4)));
    });
  }

  /** `orientation` holds the nine numbers of a rotation, column by column. */
  yarn(context, orientation, isSoft, side) {
    this.#draw(context, this.#yarn, side, 0, 0, (gl, at) => {
      gl.uniformMatrix3fv(at("orientation"), false, orientation);
      gl.uniform1f(at("softness"), isSoft ? 1 : 0);
      gl.uniform1f(at("pixel"), 3 / side);
    });
  }

  #draw(context, program, side, x, y, bind) {
    const gl = this.#gl, canvas = this.#canvas;
    if (canvas.height < side) canvas.width = canvas.height = side;
    gl.viewport(0, 0, side, side);
    gl.useProgram(program.program);
    bind(gl, (field) => (program.places[field] ??= gl.getUniformLocation(program.program, `u.${field}`)));
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    context.drawImage(canvas, 0, canvas.height - side, side, side, x, y, side, side);
  }

  #program(fragment) {
    const gl = this.#gl, program = gl.createProgram();
    for (const [type, source] of [[gl.VERTEX_SHADER, corners], [gl.FRAGMENT_SHADER, fragment]]) {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      gl.attachShader(program, shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(shader));
    }
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
    return { program, places: {} };
  }
}
