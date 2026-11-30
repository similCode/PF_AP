/*
  Parser de expresiones: convierte el texto que produce ``expression()`` de
  vuelta en un árbol.  Sirve para:
    * Verificación cruzada: un árbol generado por otra implementación del
      equipo (B en C/C++/Rust, C en Chapel) se puede cargar aquí y comparar
      su evaluación y su MSE.
    * Pruebas: parse(t.expression()).expression() == t.expression().

  Gramática (expresiones totalmente parentizadas, como las imprime el
  sistema), implementada como descenso recursivo en O(longitud):

      expr     := "(" expr binop expr ")"
                | "sqrt" "(" expr ")"
                | "x" entero              (x1, x2, ...)
                | número                  (p. ej. -0.7, 0.25, 1e-3)
      binop    := "+" | "-" | "*" | "/"
*/
module ExprParser {
  private use Nodes;

  /* Estado del parser: el texto y la posición actual. */
  record Parser {
    var s: string;
    var pos: int = 0;

    proc atEnd(): bool { return pos >= s.size; }

    proc peek(): string { return if atEnd() then "" else s[pos]; }

    proc ref skipWs() {
      while !atEnd() && (s[pos] == " " || s[pos] == "\t") do pos += 1;
    }

    proc ref expect(c: string) throws {
      skipWs();
      if peek() != c then
        throw new IllegalArgumentError("se esperaba '" + c + "' en la posición " +
                                       pos:string + " de: " + s);
      pos += 1;
    }

    proc isDigit(c: string): bool {
      return c.size == 1 && c >= "0" && c <= "9";
    }

    proc ref parseNode(): owned Node throws {
      skipWs();
      const c = peek();
      if c == "(" {
        pos += 1;
        var l = parseNode();
        skipWs();
        const sym = peek();
        var op: Op;
        if !opFromSymbol(sym, op) || arity(op) != 2 then
          throw new IllegalArgumentError("operador inválido '" + sym +
                                         "' en la posición " + pos:string);
        pos += 1;
        var r = parseNode();
        expect(")");
        return new NodeInternal(op, l, r);
      }
      if c == "s" {
        if pos + 4 > s.size || s[pos..#4] != "sqrt" then
          throw new IllegalArgumentError("símbolo desconocido en la posición " +
                                         pos:string);
        pos += 4;
        expect("(");
        var child = parseNode();
        expect(")");
        return new NodeInternal(Op.Sqrt, child);
      }
      if c == "x" {
        pos += 1;
        const start = pos;
        while !atEnd() && isDigit(s[pos]) do pos += 1;
        if pos == start then
          throw new IllegalArgumentError("falta el índice de la variable");
        const k = s[start..<pos]: int;
        if k < 1 then throw new IllegalArgumentError("variable x" + k:string);
        return new NodeVariable(k - 1);
      }
      // número real: [+-]? dígitos [.dígitos] [(e|E)[+-]?dígitos]
      const start = pos;
      if c == "-" || c == "+" then pos += 1;
      while !atEnd() {
        const d = s[pos];
        if isDigit(d) || d == "." then pos += 1;
        else if (d == "e" || d == "E") {
          pos += 1;
          if !atEnd() && (s[pos] == "-" || s[pos] == "+") then pos += 1;
        } else break;
      }
      if pos == start then
        throw new IllegalArgumentError("carácter inesperado '" + c +
                                       "' en la posición " + pos:string);
      const v = s[start..<pos]: real;
      return new NodeConstant(v);
    }
  }

  /* Convierte una expresión en texto a un árbol.  Lanza un error si el texto
     no respeta la gramática. */
  proc parseExpression(text: string): owned Node throws {
    var p = new Parser(text);
    var t = p.parseNode();
    p.skipWs();
    if !p.atEnd() then
      throw new IllegalArgumentError("texto sobrante en la posición " +
                                     p.pos:string + ": " + text);
    return t;
  }
}
