/*
  Parte 1-A y 1-B: jerarquía de clases del árbol y métodos recursivos.

                 Node (abstracta)
                  ├── NodeInternal   (op, left, right)
                  ├── NodeVariable   (variableIndex)
                  └── NodeConstant   (value)

  Decisiones de diseño:
    * Polimorfismo por métodos virtuales (``override``): cada tipo de nodo
      sabe evaluarse, imprimirse, clonarse y medirse.  Una sola llamada sobre
      la raíz recorre recursivamente todo el árbol.
    * Los hijos se guardan como ``owned Node?``: cada nodo es DUEÑO exclusivo
      de sus hijos.  Así no puede haber subárboles compartidos entre dos
      árboles, y al destruir (o reemplazar) un subárbol su memoria se libera
      automáticamente, sin fugas ni ``delete`` manual.
    * ``sqrt`` es unaria: en ese caso ``right`` es ``nil``.
    * La profundidad sigue la convención del manual: la raíz está a
      profundidad 0 y un árbol con un solo nodo tiene profundidad 0.

  Complejidad (n = número de nodos del árbol, h = profundidad):
    expression()  O(n) nodos visitados (más el costo de concatenar texto)
    eval(x)       O(n) tiempo, O(h) pila de recursión
    evalBatch     O(n·m) tiempo para m ejemplos, O(h·m) memoria de trabajo
    clone()       O(n) tiempo y memoria
    depth/size    O(n)
*/
module Nodes {
  private use List, IO;
  public use Operators;
  private use Data;

  /* Información de un nodo, recolectada para los operadores genéticos. */
  record NodeInfo {
    /* Padre del nodo (``nil`` si el nodo es la raíz).  Es un puntero NO
       dueño (``unmanaged``): el dueño real es el árbol, y este puntero solo
       es válido mientras el árbol no se modifique. */
    var parent: unmanaged NodeInternal?;
    /* ``true`` si el nodo es el hijo izquierdo de su padre. */
    var isLeft: bool;
    /* Profundidad del nodo dentro del árbol (raíz = 0). */
    var level: int;
    /* Altura del subárbol que cuelga del nodo (hoja = 0). */
    var height: int;
  }

  /* Memoria de trabajo para ``evalBatch``: un búfer de m valores por nivel. */
  class Workspace {
    var n: int;
    var levels: int;
    var bufs: [0..<levels] [0..<n] real;
  }

  /* Convierte un real a texto con la MENOR cantidad de decimales que permite
     recuperarlo exactamente al volver a leerlo (``s: real == x``).  Así las
     expresiones son legibles y, a la vez, exactas para la verificación
     cruzada entre implementaciones. */
  proc fmtReal(x: real): string {
    if x != 0.0 && (abs(x) < 1e-4 || abs(x) >= 1e15) then
      return try! "%.17er".format(x);
    for p in 1..20 {
      const s = try! ("%." + p:string + "dr").format(x);
      if (try! s: real) == x then return s;
    }
    return try! "%.17er".format(x);
  }

  // ---------------------------------------------------------------------
  //  Clase base abstracta
  // ---------------------------------------------------------------------

  /* Nodo abstracto de un árbol de expresión. */
  class Node {
    /* Expresión matemática (texto) del subárbol. */
    proc expression(): string {
      halt("Node.expression() es abstracto");
    }

    /* Evalúa el subárbol para un vector de entrada x (x[0] = x1, ...). */
    proc eval(const ref x: [] real): real {
      halt("Node.eval() es abstracto");
    }

    /* Evalúa el subárbol para TODOS los ejemplos del dataset a la vez y deja
       el resultado en ``res``.  ``level`` indica qué búfer de ``ws`` puede
       usar este nodo como memoria temporal. */
    proc evalBatch(data: borrowed Dataset, ref res: [] real,
                   ws: borrowed Workspace, level: int) {
      halt("Node.evalBatch() es abstracto");
    }

    /* Copia profunda: crea una estructura de datos completamente nueva. */
    proc clone(): owned Node {
      halt("Node.clone() es abstracto");
    }

    /* Profundidad (altura) del subárbol: una hoja tiene profundidad 0. */
    proc depth(): int { return 0; }

    /* Número de nodos del subárbol. */
    proc size(): int { return 1; }

    /* ``true`` para los nodos internos (operadores). */
    proc isInternal(): bool { return false; }

    /* Recorrido en preorden que agrega un ``NodeInfo`` por cada nodo del
       subárbol a ``infos``.  Devuelve la altura del subárbol. */
    proc collect(parent: unmanaged NodeInternal?, isLeft: bool, level: int,
                 ref infos: list(NodeInfo)): int {
      infos.pushBack(new NodeInfo(parent, isLeft, level, 0));
      return 0;
    }
  }

  // ---------------------------------------------------------------------
  //  Nodo interno: operador con uno o dos hijos
  // ---------------------------------------------------------------------

  class NodeInternal : Node {
    /* Operador aplicado a los hijos. */
    var op: Op;
    /* Hijo izquierdo (siempre presente). */
    var left: owned Node?;
    /* Hijo derecho (``nil`` en operadores unarios como sqrt). */
    var right: owned Node? = nil;

    override proc expression(): string {
      if arity(op) == 1 then
        return symbol(op) + "(" + left!.expression() + ")";
      return "(" + left!.expression() + " " + symbol(op) + " " +
             right!.expression() + ")";
    }

    override proc eval(const ref x: [] real): real {
      const a = left!.eval(x);
      if arity(op) == 1 then return apply(op, a, 0.0);
      const b = right!.eval(x);
      return apply(op, a, b);
    }

    override proc evalBatch(data: borrowed Dataset, ref res: [] real,
                            ws: borrowed Workspace, level: int) {
      const m = data.n;
      left!.evalBatch(data, res, ws, level + 1);
      if arity(op) == 1 {
        for i in 0..<m do res[i] = psqrt(res[i]);
        return;
      }
      ref tmp = ws.bufs[level];
      right!.evalBatch(data, tmp, ws, level + 1);
      // El 'select' está FUERA del ciclo: cada ciclo es simple y vectorizable.
      select op {
        when Op.Add do for i in 0..<m do res[i] = res[i] + tmp[i];
        when Op.Sub do for i in 0..<m do res[i] = res[i] - tmp[i];
        when Op.Mul do for i in 0..<m do res[i] = res[i] * tmp[i];
        when Op.Div do for i in 0..<m do res[i] = pdiv(res[i], tmp[i]);
        otherwise do   for i in 0..<m do res[i] = apply(op, res[i], tmp[i]);
      }
    }

    override proc clone(): owned Node {
      var r: owned Node? = nil;
      if right != nil then r = right!.clone();
      return new NodeInternal(op, left!.clone(), r);
    }

    override proc depth(): int {
      var h = left!.depth();
      if right != nil then h = max(h, right!.depth());
      return h + 1;
    }

    override proc size(): int {
      var s = 1 + left!.size();
      if right != nil then s += right!.size();
      return s;
    }

    override proc isInternal(): bool { return true; }

    override proc collect(parent: unmanaged NodeInternal?, isLeft: bool,
                          level: int, ref infos: list(NodeInfo)): int {
      const myIdx = infos.size;
      infos.pushBack(new NodeInfo(parent, isLeft, level, 0));
      const me = this.borrow(): unmanaged NodeInternal?;
      var h = left!.collect(me, true, level + 1, infos);
      if right != nil then
        h = max(h, right!.collect(me, false, level + 1, infos));
      h += 1;
      infos[myIdx].height = h;
      return h;
    }
  }

  // ---------------------------------------------------------------------
  //  Hojas: variable y constante
  // ---------------------------------------------------------------------

  class NodeVariable : Node {
    /* Índice de la variable (0 para x1, 1 para x2, ...). */
    var variableIndex: int;

    override proc expression(): string {
      return "x" + (variableIndex + 1): string;
    }

    override proc eval(const ref x: [] real): real {
      return x[x.domain.low + variableIndex];
    }

    override proc evalBatch(data: borrowed Dataset, ref res: [] real,
                            ws: borrowed Workspace, level: int) {
      ref c = data.cols[variableIndex];
      for i in 0..<data.n do res[i] = c[i];
    }

    override proc clone(): owned Node {
      return new NodeVariable(variableIndex);
    }
  }

  class NodeConstant : Node {
    /* Valor de la constante. */
    var value: real;

    override proc expression(): string {
      return fmtReal(value);
    }

    override proc eval(const ref x: [] real): real {
      return value;
    }

    override proc evalBatch(data: borrowed Dataset, ref res: [] real,
                            ws: borrowed Workspace, level: int) {
      for i in 0..<data.n do res[i] = value;
    }

    override proc clone(): owned Node {
      return new NodeConstant(value);
    }
  }

  /* Recolecta la información (padre, nivel, altura) de todos los nodos del
     árbol en preorden dentro de ``infos`` (se vacía antes).  El índice 0
     siempre es la raíz.  O(n). */
  proc collectNodes(root: borrowed Node, ref infos: list(NodeInfo)) {
    infos.clear();
    root.collect(nil, true, 0, infos);
  }

  /* Referencia a la "ranura" (campo ``owned``) que contiene al nodo descrito
     por ``info``: el campo left/right de su padre, o la raíz del árbol.
     Asignar o intercambiar (``<=>``) esta ranura reemplaza el subárbol
     completo en O(1), sin copiar nodos. */
  proc slotOf(ref root: owned Node?, const ref info: NodeInfo) ref : owned Node? {
    if info.parent == nil then return root;
    else if info.isLeft then return info.parent!.left;
    else return info.parent!.right;
  }
}
