/*
  Pruebas de las Partes 2-B, 2-C y 3: clonación, cruza, mutación y
  operadores con protección de profundidad.
*/
use UnitTest, List;
use Nodes, TreeGen, GeneticOps, RandomGen, Data, Fitness;

/* Lista de punteros a todos los nodos del árbol (para verificar identidad). */
proc nodePtrs(n: borrowed Node, ref l: list(unmanaged Node)) {
  l.pushBack(n: unmanaged Node);
  if const ni = n: borrowed NodeInternal? {
    nodePtrs(ni.left!, l);
    if ni.right != nil then nodePtrs(ni.right!, l);
  }
}

proc sharesNodes(a: borrowed Node, b: borrowed Node): bool {
  var la, lb: list(unmanaged Node);
  nodePtrs(a, la);
  nodePtrs(b, lb);
  for x in la do for y in lb do if x == y then return true;
  return false;
}

proc testCloneIsDeep(test: borrowed Test) throws {
  var rng = new Rng(1);
  for d in 0..6 {
    var t = grow_full(d, 3, rng);
    var c = clone(t);
    test.assertEqual(c.expression(), t.expression());
    test.assertEqual(c.size(), t.size());
    test.assertFalse(sharesNodes(t, c));       // NINGÚN nodo compartido
  }
}

proc testModifyingCloneKeepsOriginal(test: borrowed Test) throws {
  var t = new NodeInternal(Op.Add, new NodeVariable(1),
            new NodeInternal(Op.Sqrt, new NodeVariable(0)));
  const before = t.expression();
  var c = clone(t);
  // modificar el clon directamente
  const ci = c: borrowed NodeInternal?;
  ci!.op = Op.Mul;
  ci!.left = new NodeConstant(0.25);
  test.assertEqual(t.expression(), before);
  test.assertEqual(c.expression(), "(0.25 * sqrt(x1))");
}

proc testCrossoverKeepsParentsAndConservesNodes(test: borrowed Test) throws {
  var rng = new Rng(2);
  var changed = 0;
  for k in 0..<500 {
    var a = grow_random(1 + k % 6, 3, rng), b = grow_random(1 + k % 5, 3, rng);
    const ea = a.expression(), eb = b.expression();
    var (c1, c2) = crossover(a, b, rng);
    // los padres no cambian
    test.assertEqual(a.expression(), ea);
    test.assertEqual(b.expression(), eb);
    // intercambiar subárboles conserva el total de nodos
    test.assertEqual(c1!.size() + c2!.size(), a.size() + b.size());
    // los hijos son estructuras nuevas
    test.assertFalse(sharesNodes(c1!, a) || sharesNodes(c1!, b) ||
                     sharesNodes(c2!, a) || sharesNodes(c2!, b) ||
                     sharesNodes(c1!, c2!));
    if c1!.expression() != ea then changed += 1;
  }
  test.assertTrue(changed > 250);
}

/* Cruza "a mano" con puntos de corte conocidos, como en la figura del manual. */
proc testCrossoverSwapsSelectedSubtrees(test: borrowed Test) throws {
  // padre 1: (x1 + (x2 * 0.4))     padre 2: (sqrt(x3) - x4)
  var a = new NodeInternal(Op.Add, new NodeVariable(0),
            new NodeInternal(Op.Mul, new NodeVariable(1), new NodeConstant(0.4)));
  var b = new NodeInternal(Op.Sub, new NodeInternal(Op.Sqrt, new NodeVariable(2)),
            new NodeVariable(3));
  var p1: owned Node? = clone(a), p2: owned Node? = clone(b);
  var i1, i2: list(NodeInfo);
  collectNodes(p1!, i1);
  collectNodes(p2!, i2);
  // preorden: p1 = [+, x1, *, x2, 0.4]   p2 = [-, sqrt, x3, x4]
  test.assertEqual(i1.size, 5);
  test.assertEqual(i2.size, 4);
  test.assertEqual(i1[2].level, 1);  test.assertEqual(i1[2].height, 1);
  test.assertEqual(i2[1].level, 1);  test.assertEqual(i2[1].height, 1);
  slotOf(p1, i1[2]) <=> slotOf(p2, i2[1]);
  test.assertEqual(p1!.expression(), "(x1 + sqrt(x3))");
  test.assertEqual(p2!.expression(), "((x2 * 0.4) - x4)");
  test.assertEqual(a.expression(), "(x1 + (x2 * 0.4))");
}

proc testCollectNodesInfo(test: borrowed Test) throws {
  var rng = new Rng(3);
  for d in 0..7 {
    var t: owned Node? = grow_full(d, 2, rng);
    var infos: list(NodeInfo);
    collectNodes(t!, infos);
    test.assertEqual(infos.size, t!.size());
    test.assertTrue(infos[0].parent == nil);       // la raíz va primero
    test.assertEqual(infos[0].height, d);
    for inf in infos {
      test.assertTrue(inf.level + inf.height <= d);
      // en un árbol completo, nivel + altura = d para cada nodo
      test.assertEqual(inf.level + inf.height, d);
    }
  }
}

proc testMutationKeepsParent(test: borrowed Test) throws {
  var rng = new Rng(4);
  var changed = 0;
  for k in 0..<300 {
    var t = grow_full(1 + k % 5, 2, rng);
    const e = t.expression();
    var m = mutation(t, 2, rng, subtreeDepth=3);
    test.assertEqual(t.expression(), e);
    test.assertFalse(sharesNodes(t, m!));
    if m!.expression() != e then changed += 1;
  }
  test.assertTrue(changed > 200);
}

proc testDepthProtectedCrossover(test: borrowed Test) throws {
  var rng = new Rng(5);
  for maxD in [2, 4, 7, 9] {
    for k in 0..<400 {
      var a = grow_random(maxD, 2, rng), b = grow_full(1 + k % maxD, 2, rng);
      const ea = a.expression(), eb = b.expression();
      var (c1, c2) = depth_protected_crossover(a, b, maxD, rng);
      test.assertTrue(c1!.depth() <= maxD);
      test.assertTrue(c2!.depth() <= maxD);
      test.assertEqual(c1!.size() + c2!.size(), a.size() + b.size());
      test.assertEqual(a.expression(), ea);
      test.assertEqual(b.expression(), eb);
    }
  }
}

/* Con dos árboles completos de profundidad máxima, la cruza simple casi
   siempre excede el límite; la protegida nunca. */
proc testProtectionIsNeeded(test: borrowed Test) throws {
  var rng = new Rng(6);
  const maxD = 6;
  var unprotectedViolations = 0;
  for 1..300 {
    var a = grow_full(maxD, 2, rng), b = grow_full(maxD, 2, rng);
    var (u1, u2) = crossover(a, b, rng);
    if u1!.depth() > maxD || u2!.depth() > maxD then unprotectedViolations += 1;
    var (p1, p2) = depth_protected_crossover(a, b, maxD, rng);
    test.assertTrue(p1!.depth() <= maxD && p2!.depth() <= maxD);
  }
  test.assertTrue(unprotectedViolations > 0);
}

proc testDepthProtectedMutation(test: borrowed Test) throws {
  var rng = new Rng(7);
  for maxD in [0, 1, 3, 6, 10] {
    for k in 0..<300 {
      var t = grow_full(maxD, 3, rng);
      const e = t.expression();
      var m = depth_protected_mutation(t, maxD, 3, rng);
      test.assertTrue(m!.depth() <= maxD);
      test.assertEqual(t.expression(), e);
    }
  }
}

UnitTest.main();
