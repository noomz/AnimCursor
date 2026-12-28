#!/usr/bin/env python3
"""Translates the app's Metal shader into the WebGL one that the website uses.

    scripts/site-shader.py        writes site/toys/shader.js

Run it after you change Sources/AnimCursorToys/ToyShader.swift. It covers the Metal
that the shader uses today. If a new construct slips through, the browser console says so.
"""
import json
import re
from pathlib import Path

root = Path(__file__).resolve().parent.parent
metal = (root / "Sources/AnimCursorToys/ToyShader.swift").read_text().split('#"""')[1].split('"""#')[0]


def constants(kind: str) -> dict[str, int]:
    values, following = {}, 0
    for entry in re.search(rf"enum {kind} {{(.*?)}}", metal)[1].strip(" ,\n").split(","):
        name, _, value = (part.strip() for part in entry.partition("="))
        values[name] = int(value or following)
        following = values[name] + 1
    return values


def between(start: str, end: str) -> str:
    return metal.split(start)[1].split(end)[0]


def floats(code: str) -> str:
    """GLSL does not turn 1 into 1.0 by itself. Indices, loop counters and part numbers stay whole."""
    code = re.sub(r"(?<![\w.])(\d+)(?![\w.])", r"\1.0", code)
    whole = lambda m: re.sub(r"(\d+)\.0\b", r"\1", m[0])
    for keep in (r"\[[^\]]*\]", r"int i = \S+", r"\bi (?:<|>|%|==) [\d.]+(?: == [\d.]+)?", r"index > \S+", r"int k = \S+", r"\? 5\.0 : 1\.0", r"float\(k[^)]*\)"):
        code = re.sub(keep, whole, code)
    code = re.sub(r"/ n\b", "/ float(n)", code)
    return re.sub(r"\b(i|k|l\.index) (\* [\d.]+|\+ h\b)", r"float(\1) \2", code)


def translate(code: str) -> str:
    code = re.sub(r"///?.*", "", code)
    code = re.sub(r"^struct Toy \{\s*constant ToyUniforms &u;", "", code, flags=re.M)
    code = re.sub(r"\) const \{", ") {", code)
    code = floats(code)
    code = re.sub(r"\bfloat([234])\b", r"vec\1", code)
    code = re.sub(r"\b(?:thread|constant) (\w+) &", r"inout \1 ", code)
    # Names that GLSL keeps for itself.
    for name, other in (("distance", "nearestSurface"), ("flat", "outline"), ("patch", "patches"), ("atan2", "atan"), ("M_PI_F", "3.14159265")):
        code = re.sub(rf"\b{name}\b", other, code)
    # A reference to the color of the paint: write the color itself in the rest of that function.
    parts = re.split(r"(?m)^(    Paint \w+\(vec3 p, int part\) \{)", code)
    code = "".join(re.sub(r"(?<![\w.])c(?!\w)", "paint.color", p.replace("inout vec3 c = paint.color;", "")) if "inout vec3 c = paint.color;" in p else p for p in parts)
    code = re.sub(r"mix\((c|paint\.color), 1\.0,", r"mix(\1, vec3(1.0),", code)
    code = code.replace("vec4 passed = 1e3", "vec4 passed = vec4(1e3)").replace("== mochi) return 1e3", "== mochi) return vec2(1e3)")
    code = code.replace("0.012), 0.011)", "0.012), vec2(0.011))")
    code = code.replace("Leg found = { 0.0, 0.0, 0.0, p };", "Leg found = Leg(0.0, 0.0, 0, p);")
    code = re.sub(r"found = \{ (.*?) \};", r"found = Leg(\1);", code)
    code = re.sub(r"Paint paint = \{ (.*?), 0\.0 \};", r"Paint paint = Paint(\1, 0.0);", code, flags=re.S)
    code = re.sub(r"return \{ (.*?), (0\.\d) \};", r"return Paint(\1, \2);", code)
    code = code.replace("smoothstep(", "ramp(")
    if left := re.search(r"= \{|return \{|\bfloat\d|\bthread\b", code):
        raise SystemExit(f"cannot translate: {code[left.start():].splitlines()[0]}")
    return re.sub(r"\n\s*\n+", "\n", code)


HEADER = """#version 300 es
precision highp float;
in vec2 uv;
out vec4 result;
float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec3 saturate(vec3 x) { return clamp(x, 0.0, 1.0); }
// smoothstep, but also defined when it goes down from a to b, as the app's shader often does.
float ramp(float a, float b, float x) { float t = saturate((x - a) / (b - a)); return t * t * (3.0 - 2.0 * t); }
"""
toy = HEADER + "struct ToyUniforms { vec4 feet[4]; vec4 tail[10]; vec4 look, body, face, misc, view; };\nuniform ToyUniforms u;\n" 
toy += "".join(f"const int {name} = {value};\n" for kind in ("Character", "Part") for name, value in constants(kind).items())
toy += translate(between("// MARK: Shapes", "\n};\n\nfragment float4 toyFragment")) + "\nvoid main() { result = draw(uv); }\n"
yarn = HEADER + "struct YarnUniforms { mat3 orientation; float softness, pixel; };\nuniform YarnUniforms u;\nvoid main() {"
yarn += translate(between("constant YarnUniforms &u [[buffer(0)]]) {", "\n}\n")).replace("in.uv", "uv").replace("return ", "result = ") + "\n}\n"

out = root / "site/toys/shader.js"
out.parent.mkdir(parents=True, exist_ok=True)
out.write_text(f"// Generated from Sources/AnimCursorToys/ToyShader.swift by scripts/site-shader.py. Do not edit.\n/** The number that the shader knows each character by. */\nexport const characters = {json.dumps(constants("Character"))};\nexport const toyShader = `{toy}`;\nexport const yarnShader = `{yarn}`;\n")
print(f"wrote {out.relative_to(root)}")
