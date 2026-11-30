#!/usr/bin/env python3
"""
Verificador independiente ("oráculo") para la verificación cruzada del
equipo (manual, Parte 5-B).

Lee un CSV con expresiones de árboles y el MSE que reportó una
implementación, vuelve a evaluar cada expresión desde cero en Python sobre el
dataset (con la MISMA semántica de operadores protegidos) y compara:

    * profundidad (raíz = 0) y número de nodos
    * MSE  (tolerancia relativa configurable)

Así cualquier implementación del equipo (A en Chapel, B en C/C++/Rust,
C en Chapel) puede validarse contra la misma referencia, siempre que exporte
sus árboles con el formato de expresión común:

    expr  := "(" expr " " op " " expr ")" | "sqrt(" expr ")" | "x<k>" | número
    op    := + | - | * | /

Convenciones (manual, pág. 7):
    a / b   = a / (|b| < 1e-12 ? 1e-12 : b)
    sqrt(x) = sqrt(max(x, 0))        con max(NaN, 0) = 0 (como fmax de C)
    MSE NaN se considera +inf

Uso:
    python3 scripts/verify_dump.py results/dump_trees.csv docs/dataset3a.csv
    python3 scripts/verify_dump.py results/bench_gp.csv docs/dataset3a.csv \
        --expr-col best_expression --mse-col best_fitness \
        --depth-col best_depth --size-col best_size
"""
import argparse
import csv
import math
import sys

EPS = 1e-12


def pdiv(a, b):
    return a / (EPS if abs(b) < EPS else b)


def psqrt(x):
    return math.sqrt(x if x > 0.0 else 0.0)


class Parser:
    """Descenso recursivo sobre el texto; construye código Python equivalente."""

    def __init__(self, s):
        self.s = s
        self.i = 0

    def ws(self):
        while self.i < len(self.s) and self.s[self.i] in " \t":
            self.i += 1

    def expect(self, c):
        self.ws()
        if self.s[self.i:self.i + 1] != c:
            raise ValueError(f"se esperaba '{c}' en {self.i}: {self.s}")
        self.i += 1

    def node(self):
        """Devuelve (código_python, profundidad, nodos)."""
        self.ws()
        c = self.s[self.i:self.i + 1]
        if c == "(":
            self.i += 1
            a, da, na = self.node()
            self.ws()
            op = self.s[self.i]
            self.i += 1
            b, db, nb = self.node()
            self.expect(")")
            if op == "+":
                code = f"({a} + {b})"
            elif op == "-":
                code = f"({a} - {b})"
            elif op == "*":
                code = f"({a} * {b})"
            elif op == "/":
                code = f"pdiv({a}, {b})"
            else:
                raise ValueError(f"operador inválido '{op}'")
            return code, 1 + max(da, db), 1 + na + nb
        if self.s.startswith("sqrt", self.i):
            self.i += 4
            self.expect("(")
            a, da, na = self.node()
            self.expect(")")
            return f"psqrt({a})", 1 + da, 1 + na
        if c == "x":
            self.i += 1
            j = self.i
            while self.i < len(self.s) and self.s[self.i].isdigit():
                self.i += 1
            k = int(self.s[j:self.i])
            return f"x[{k - 1}]", 0, 1
        j = self.i
        if c in "+-":
            self.i += 1
        while self.i < len(self.s):
            d = self.s[self.i]
            if d.isdigit() or d == ".":
                self.i += 1
            elif d in "eE":
                self.i += 1
                if self.i < len(self.s) and self.s[self.i] in "+-":
                    self.i += 1
            else:
                break
        v = float(self.s[j:self.i])
        return f"({v!r})", 0, 1


def compile_expr(text):
    p = Parser(text)
    code, depth, size = p.node()
    p.ws()
    if p.i != len(p.s):
        raise ValueError(f"texto sobrante: {text}")
    fn = eval(f"lambda x: {code}", {"pdiv": pdiv, "psqrt": psqrt})
    return fn, depth, size


def mse(fn, X, y):
    err = 0.0
    for xi, yi in zip(X, y):
        d = yi - fn(xi)
        err += d * d
    r = err / len(y)
    return math.inf if math.isnan(r) else r


def rel_err(a, b):
    if a == b:
        return 0.0
    if math.isinf(a) or math.isinf(b) or math.isnan(a) or math.isnan(b):
        return math.inf
    return abs(a - b) / max(abs(a), abs(b))


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dump")
    ap.add_argument("dataset")
    ap.add_argument("--expr-col", default="expression")
    ap.add_argument("--mse-col", default="mse")
    ap.add_argument("--depth-col", default="depth")
    ap.add_argument("--size-col", default="size")
    ap.add_argument("--rtol", type=float, default=1e-9)
    args = ap.parse_args()

    X, y = [], []
    with open(args.dataset) as f:
        for row in csv.reader(f):
            if not row:
                continue
            vals = [float(v) for v in row]
            X.append(vals[:-1])
            y.append(vals[-1])

    n = exact = close = bad = 0
    worst = 0.0
    with open(args.dump) as f:
        for row in csv.DictReader(f):
            n += 1
            fn, depth, size = compile_expr(row[args.expr_col])
            ok = True
            if args.depth_col in row and int(row[args.depth_col]) != depth:
                print(f"[fila {n}] profundidad {row[args.depth_col]} != {depth}")
                ok = False
            if args.size_col in row and int(row[args.size_col]) != size:
                print(f"[fila {n}] nodos {row[args.size_col]} != {size}")
                ok = False
            reported = float(row[args.mse_col])
            ref = mse(fn, X, y)
            e = rel_err(reported, ref)
            worst = max(worst, e if e != math.inf else worst)
            if e == 0.0:
                exact += 1
            elif e <= args.rtol:
                close += 1
            else:
                print(f"[fila {n}] MSE reportado {reported!r} vs referencia {ref!r} "
                      f"(error relativo {e:.3e})")
                ok = False
            if not ok:
                bad += 1

    print(f"{n} árboles verificados: {exact} MSE idénticos, {close} dentro de "
          f"rtol={args.rtol:g} (máx. error relativo {worst:.2e}), {bad} con diferencias")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
