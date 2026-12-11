#!/usr/bin/env python3
"""Independent SL10 synthetic CPU capability test; no credentials, app data or mission access."""
import re
import subprocess
import sys
from pathlib import Path

# Grammar permits ALL counts from 0 to 100, not the answer to any fixture.
GRAMMAR = 'root ::= "100" | [1-9] [0-9] | [0-9]'
CASES = (
    ("arithmetic", "Responde solamente con el número resultado de 2+3.", 5),
    ("tasks", "Contexto sintético: 3 tareas pendientes y 1 objetivo activo. ¿Cuántas tareas pendientes hay? Responde solo con un número.", 3),
    ("goals", "Datos de prueba: tareas pendientes: 7; objetivos activos: 2. ¿Cuántos objetivos activos hay? Responde solo con un número.", 2),
    ("empty", "Datos de prueba: tareas pendientes: 0; objetivos activos: 4. ¿Cuántas tareas pendientes hay? Responde solo con un número.", 0),
    ("two_digits", "Datos de prueba: tareas pendientes: 12; objetivos activos: 3. ¿Cuántas tareas pendientes hay? Responde solo con un número.", 12),
)

def validate(raw, expected):
    value = raw.strip().removesuffix("[end of text]").strip()
    if not re.fullmatch(r"100|[1-9][0-9]|[0-9]", value):
        raise ValueError("invalid numeric output")
    if int(value) != expected:
        raise ValueError("context mismatch")
    return int(value)

def main():
    # Executable and weights supplied only by the hash-verified CI setup.
    binary, weights = map(lambda p: str(Path(p).resolve(strict=True)), sys.argv[1:])
    for bad in ("1", "3 extra", "103", "-3", "03", "3\n4"):
        try:
            validate(bad, 3)
        except ValueError:
            continue
        raise AssertionError("validator accepted invalid or incorrect result")
    failures = 0
    for label, question, expected in CASES:
        prompt = "<|im_start|>user\n" + question + " /no_think<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"
        cmd = [binary, "-m", weights, "-p", prompt, "-n", "8", "-c", "1024", "-t", "2", "--temp", "0", "--no-conversation", "--no-display-prompt", "--grammar", GRAMMAR]
        # CI launches this script in an isolated network namespace.
        proc = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=90, check=False)
        try:
            if proc.returncode:
                raise ValueError("runtime error")
            value = validate(proc.stdout, expected)
            print(f"{label}: PASS (model generated {value})", flush=True)
        except ValueError as err:
            failures += 1
            print(f"{label}: FAIL ({err}); synthetic output={proc.stdout[:120]!r}; runtime exit={proc.returncode}", flush=True)
    print(f"Validated {len(CASES)-failures}/{len(CASES)} real model outputs; no network or provider credentials.", flush=True)
    return int(failures != 0)

if __name__ == "__main__":
    raise SystemExit(main())
