/*
  Parte 2-A: creación de árboles aleatorios.

  Requisitos del manual:
    * Cualquier número de variables x1 ... xn.
    * Las variables pueden repetirse y no todas tienen que aparecer.
    * Las constantes son valores aleatorios en [-1, 1].
    * Operadores internos: +, -, *, /, sqrt.

  Conjunto de terminales:  {x1, ..., xn, c}  donde c es una constante
  aleatoria nueva cada vez (ERC: "ephemeral random constant").  Al elegir una
  hoja, cada terminal tiene la misma probabilidad, por lo que una hoja es
  variable con probabilidad n/(n+1) y constante con probabilidad 1/(n+1).

  grow_full(d):   todas las hojas quedan exactamente a profundidad d.
                  Cada nodo con profundidad < d es un operador.
  grow_random(d): método "grow" de Koza.  En cada nodo con profundidad < d
                  se elige uniformemente entre TODAS las primitivas
                  (funciones ∪ terminales), así que la rama puede terminar
                  antes; la profundidad final es ≤ d.

  Complejidad: O(N) en el número de nodos generados.  Para grow_full con
  b̄ = hijos promedio por operador (1.8 con este conjunto, pues sqrt es
  unaria) se generan ≈ (b̄^(d+1) − 1)/(b̄ − 1) nodos.
*/
module TreeGen {
  private use Nodes, RandomGen;

  /* Operador uniforme del conjunto de funciones. */
  inline proc randomOp(ref rng: Rng): Op {
    return functionSet[rng.nextInt(functionSet.size)];
  }

  /* Terminal uniforme: una de las n variables o una constante en [-1, 1]. */
  proc randomTerminal(noVariables: int, ref rng: Rng): owned Node {
    const k = rng.nextInt(noVariables + 1);
    if k < noVariables then return new NodeVariable(k);
    return new NodeConstant(rng.uniform(-1.0, 1.0));
  }

  /* Crea un nodo interno con operador ``op`` y genera sus hijos con
     grow_full (si ``full``) o grow_random, con un nivel menos de profundidad. */
  private proc makeInternal(op: Op, depth: int, noVariables: int,
                            ref rng: Rng, param full: bool): owned Node {
    var l: owned Node? = if full then grow_full(depth - 1, noVariables, rng)
                                 else grow_random(depth - 1, noVariables, rng);
    var r: owned Node? = nil;
    if arity(op) == 2 then
      r = if full then grow_full(depth - 1, noVariables, rng)
                  else grow_random(depth - 1, noVariables, rng);
    return new NodeInternal(op, l, r);
  }

  /* Árbol "completo": todas sus hojas están exactamente a profundidad ``depth``. */
  proc grow_full(depth: int, noVariables: int, ref rng: Rng): owned Node {
    if depth <= 0 then return randomTerminal(noVariables, rng);
    return makeInternal(randomOp(rng), depth, noVariables, rng, full=true);
  }

  /* Árbol de profundidad a lo más ``depth`` (método grow). */
  proc grow_random(depth: int, noVariables: int, ref rng: Rng): owned Node {
    if depth <= 0 then return randomTerminal(noVariables, rng);
    const nFunc = functionSet.size;
    const nTerm = noVariables + 1;
    const k = rng.nextInt(nFunc + nTerm);
    if k >= nFunc then return randomTerminal(noVariables, rng);
    return makeInternal(functionSet[k], depth, noVariables, rng, full=false);
  }

  /* Método "ramped half-and-half" (extra, no lo exige el manual): la mitad
     de los árboles con grow_full y la otra mitad con grow_random, con
     profundidades repartidas entre ``minDepth`` y ``maxDepth``. */
  proc grow_ramped(i: int, minDepth: int, maxDepth: int, noVariables: int,
                   ref rng: Rng): owned Node {
    const span = maxDepth - minDepth + 1;
    const d = minDepth + (i / 2) % span;
    return if i % 2 == 0 then grow_full(d, noVariables, rng)
                         else grow_random(d, noVariables, rng);
  }
}
