/*
  Conjunto de funciones (operadores internos) del sistema GP.

  Operadores soportados: +, -, *, / (protegida) y sqrt (protegida, unaria).

  Convenciones técnicas del manual (página 7), necesarias para que las tres
  implementaciones del equipo sean comparables:

    * División protegida:  a ÷ b = a / ( |b| < ε ? ε : b )
    * Raíz protegida:      √x    = √( max(x, 0) )
    * ε = 1e-12

  Para añadir un operador nuevo basta con: (1) agregarlo al ``enum Op``,
  (2) darle aridad, símbolo y semántica en ``arity``, ``symbol`` y ``apply``,
  y (3) incluirlo en ``functionSet``.  El resto del sistema (generación,
  cruza, mutación, evaluación) no necesita cambios.
*/
module Operators {
  private use Math;

  /* Épsilon de las operaciones protegidas. */
  param EPS = 1e-12;

  /* Operadores disponibles para los nodos internos. */
  enum Op { Add, Sub, Mul, Div, Sqrt }

  /* Conjunto de funciones usado al generar árboles aleatorios. */
  const functionSet: [0..<5] Op = [Op.Add, Op.Sub, Op.Mul, Op.Div, Op.Sqrt];

  /* Número de hijos que necesita cada operador. */
  inline proc arity(op: Op): int {
    return if op == Op.Sqrt then 1 else 2;
  }

  /* Representación textual del operador. */
  proc symbol(op: Op): string {
    select op {
      when Op.Add  do return "+";
      when Op.Sub  do return "-";
      when Op.Mul  do return "*";
      when Op.Div  do return "/";
      when Op.Sqrt do return "sqrt";
    }
    return "?";
  }

  /* Operador a partir de su símbolo (usado por el parser de expresiones).
     Devuelve ``false`` si el símbolo no es un operador conocido. */
  proc opFromSymbol(s: string, out op: Op): bool {
    select s {
      when "+"    { op = Op.Add;  return true; }
      when "-"    { op = Op.Sub;  return true; }
      when "*"    { op = Op.Mul;  return true; }
      when "/"    { op = Op.Div;  return true; }
      when "sqrt" { op = Op.Sqrt; return true; }
    }
    op = Op.Add;
    return false;
  }

  /* División protegida:  a / (|b| < ε ? ε : b). */
  inline proc pdiv(a: real, b: real): real {
    return a / (if abs(b) < EPS then EPS else b);
  }

  /* Raíz cuadrada protegida:  sqrt(max(x, 0)). */
  inline proc psqrt(x: real): real {
    return sqrt(max(x, 0.0));
  }

  /* Aplica el operador a sus argumentos (``b`` se ignora en operadores unarios). */
  inline proc apply(op: Op, a: real, b: real): real {
    select op {
      when Op.Add  do return a + b;
      when Op.Sub  do return a - b;
      when Op.Mul  do return a * b;
      when Op.Div  do return pdiv(a, b);
      when Op.Sqrt do return psqrt(a);
    }
    return 0.0;
  }
}
