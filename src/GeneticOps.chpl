/*
  Partes 2-B, 2-C y 3: clonación, cruza, mutación y sus versiones con
  protección de profundidad.

  Todas las operaciones siguen el mismo esquema:
     1. Clonar los padres (copia profunda), así los originales NO cambian.
     2. Recolectar la información de los nodos del clon (``collectNodes``):
        padre, lado, nivel y altura de cada nodo, en un solo recorrido O(n).
     3. Elegir punto(s) de corte uniformemente entre todos los nodos.
     4. Intercambiar o reemplazar el subárbol "moviendo punteros": las
        ranuras ``owned`` se intercambian con ``<=>`` en O(1).

  Complejidad: O(n_a + n_b) por la clonación y la recolección, donde n_a y
  n_b son los tamaños de los padres.  El intercambio en sí es O(1).
*/
module GeneticOps {
  private use List;
  private use Nodes, TreeGen, RandomGen;

  /* Parte 2-B: copia profunda de un árbol. */
  proc clone(tree: borrowed Node): owned Node {
    return tree.clone();
  }

  // ---------------------------------------------------------------------
  //  Parte 2-C: cruza
  // ---------------------------------------------------------------------

  /* Cruza de subárboles: clona ambos padres, elige un nodo en cada clon e
     intercambia los subárboles.  Devuelve los dos hijos. */
  proc crossover(a: borrowed Node, b: borrowed Node,
                 ref rng: Rng): (owned Node?, owned Node?) {
    var p1: owned Node? = a.clone();
    var p2: owned Node? = b.clone();
    var i1, i2: list(NodeInfo);
    collectNodes(p1!, i1);
    collectNodes(p2!, i2);
    const k1 = rng.nextInt(i1.size);
    const k2 = rng.nextInt(i2.size);
    slotOf(p1, i1[k1]) <=> slotOf(p2, i2[k2]);
    return (p1, p2);
  }

  // ---------------------------------------------------------------------
  //  Parte 3-A: mutación
  // ---------------------------------------------------------------------

  /* Mutación de subárbol: clona el árbol, elige un nodo y lo reemplaza por un
     subárbol nuevo generado con grow_random(subtreeDepth). */
  proc mutation(tree: borrowed Node, noVariables: int, ref rng: Rng,
                subtreeDepth: int = 3): owned Node? {
    var p: owned Node? = tree.clone();
    var infos: list(NodeInfo);
    collectNodes(p!, infos);
    const k = rng.nextInt(infos.size);
    // La asignación libera el subárbol viejo y coloca el nuevo.
    slotOf(p, infos[k]) = grow_random(subtreeDepth, noVariables, rng);
    return p;
  }

  // ---------------------------------------------------------------------
  //  Parte 3-B: cruza con protección de profundidad
  // ---------------------------------------------------------------------

  /* ¿Se puede intercambiar el nodo u (de un árbol) con el nodo v (del otro)
     sin que ningún hijo supere ``maxDepth``?

     Si el subárbol de v (altura h_v) se coloca donde estaba u (nivel l_u),
     sus hojas más profundas quedan a profundidad l_u + h_v.  El resto del
     árbol no cambia y ya cumplía el límite, así que la condición es exacta:
         l_u + h_v <= maxDepth   y   l_v + h_u <= maxDepth            */
  inline proc compatible(const ref u: NodeInfo, const ref v: NodeInfo,
                         maxDepth: int): bool {
    return u.level + v.height <= maxDepth && v.level + u.height <= maxDepth;
  }

  /* Cruza que garantiza hijos con profundidad <= maxDepth (si los padres ya
     la cumplen).

     En vez de probar pares (u, v) al azar hasta acertar, se elige u al azar
     y luego v uniformemente entre los nodos COMPATIBLES con u (un recorrido
     O(n_b)).  Si u no tiene ningún compatible se prueba otro u.  El par
     raíz–raíz siempre es compatible, así que el proceso termina; tras
     ``maxAttempts`` intentos fallidos se devuelven copias de los padres. */
  proc depth_protected_crossover(a: borrowed Node, b: borrowed Node,
                                 maxDepth: int, ref rng: Rng,
                                 maxAttempts: int = 64)
                                 : (owned Node?, owned Node?) {
    var p1: owned Node? = a.clone();
    var p2: owned Node? = b.clone();
    var i1, i2: list(NodeInfo);
    collectNodes(p1!, i1);
    collectNodes(p2!, i2);
    for 1..maxAttempts {
      const k1 = rng.nextInt(i1.size);
      // 1) contar los compatibles
      var count = 0;
      for j in 0..<i2.size do
        if compatible(i1[k1], i2[j], maxDepth) then count += 1;
      if count == 0 then continue;
      // 2) elegir el r-ésimo compatible (uniforme, sin memoria extra)
      var r = rng.nextInt(count);
      var k2 = -1;
      for j in 0..<i2.size {
        if compatible(i1[k1], i2[j], maxDepth) {
          if r == 0 { k2 = j; break; }
          r -= 1;
        }
      }
      slotOf(p1, i1[k1]) <=> slotOf(p2, i2[k2]);
      return (p1, p2);
    }
    return (p1, p2);
  }

  // ---------------------------------------------------------------------
  //  Parte 3-C: mutación con protección de profundidad
  // ---------------------------------------------------------------------

  /* Mutación que garantiza profundidad <= maxDepth: el subárbol nuevo se
     genera con un presupuesto de profundidad igual a lo que "queda" debajo
     del punto de mutación:  budget = maxDepth − nivel(punto). */
  proc depth_protected_mutation(tree: borrowed Node, maxDepth: int,
                                noVariables: int, ref rng: Rng): owned Node? {
    var p: owned Node? = tree.clone();
    var infos: list(NodeInfo);
    collectNodes(p!, infos);
    const k = rng.nextInt(infos.size);
    const budget = max(maxDepth - infos[k].level, 0);
    slotOf(p, infos[k]) = grow_random(budget, noVariables, rng);
    return p;
  }
}
