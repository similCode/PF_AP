/*
  Pruebas de la Parte 2-A: generación de árboles aleatorios.
*/
use UnitTest, List;
use Nodes, TreeGen, RandomGen;

/* Recorre el árbol y devuelve (nivel de cada hoja, índices de variable,
   valores de constantes, operadores usados). */
proc inspect(n: borrowed Node, level: int, ref leafLevels: list(int),
             ref vars: list(int), ref consts: list(real), ref ops: list(Op)) {
  if const ni = n: borrowed NodeInternal? {
    ops.pushBack(ni.op);
    // los operadores unarios no tienen hijo derecho y los binarios sí
    if arity(ni.op) == 1 then assert(ni.right == nil);
    else assert(ni.right != nil);
    inspect(ni.left!, level + 1, leafLevels, vars, consts, ops);
    if ni.right != nil then inspect(ni.right!, level + 1, leafLevels, vars, consts, ops);
  } else {
    leafLevels.pushBack(level);
    if const nv = n: borrowed NodeVariable? then vars.pushBack(nv.variableIndex);
    if const nc = n: borrowed NodeConstant? then consts.pushBack(nc.value);
  }
}

proc testGrowFullLeavesAtExactDepth(test: borrowed Test) throws {
  var rng = new Rng(1);
  for d in 0..8 {
    for 1..50 {
      var t = grow_full(d, 3, rng);
      var lv: list(int), vs: list(int), cs: list(real), ops: list(Op);
      inspect(t, 0, lv, vs, cs, ops);
      for l in lv do test.assertEqual(l, d);     // TODAS las hojas a profundidad d
      test.assertEqual(t.depth(), d);
    }
  }
}

proc testGrowRandomDepthBound(test: borrowed Test) throws {
  var rng = new Rng(2);
  var reachedMax = 0, shorter = 0;
  for d in 0..10 {
    for 1..100 {
      var t = grow_random(d, 2, rng);
      test.assertTrue(t.depth() <= d);
      if t.depth() == d then reachedMax += 1; else shorter += 1;
    }
  }
  // grow_random debe producir tanto árboles de profundidad máxima como más cortos
  test.assertTrue(reachedMax > 0 && shorter > 0);
}

proc testTerminalsAndOperators(test: borrowed Test) throws {
  var rng = new Rng(3);
  const nv = 5;
  var seenVar: [0..<nv] bool;
  var seenOp: [0..<functionSet.size] bool;
  var nConst = 0;
  for 1..300 {
    var t = grow_full(4, nv, rng);
    var lv: list(int), vs: list(int), cs: list(real), ops: list(Op);
    inspect(t, 0, lv, vs, cs, ops);
    for v in vs {
      test.assertTrue(v >= 0 && v < nv);         // índice válido
      seenVar[v] = true;
    }
    for c in cs {
      test.assertTrue(c >= -1.0 && c <= 1.0);    // constantes en [-1, 1]
      nConst += 1;
    }
    for o in ops do for k in functionSet.domain do
      if functionSet[k] == o then seenOp[k] = true;
  }
  for v in 0..<nv do test.assertTrue(seenVar[v]);   // soporta n variables
  for k in functionSet.domain do test.assertTrue(seenOp[k]);  // +,-,*,/,sqrt
  test.assertTrue(nConst > 0);
}

/* Las variables pueden repetirse y no todas tienen que aparecer. */
proc testVariablesMayRepeatOrBeAbsent(test: borrowed Test) throws {
  var rng = new Rng(4);
  var someRepeat = false, someAbsent = false;
  for 1..200 {
    var t = grow_full(3, 4, rng);
    var lv: list(int), vs: list(int), cs: list(real), ops: list(Op);
    inspect(t, 0, lv, vs, cs, ops);
    var cnt: [0..<4] int;
    for v in vs do cnt[v] += 1;
    for c in cnt { if c > 1 then someRepeat = true; if c == 0 then someAbsent = true; }
  }
  test.assertTrue(someRepeat && someAbsent);
}

proc testDeterministicWithSeed(test: borrowed Test) throws {
  var r1 = new Rng(99), r2 = new Rng(99), r3 = new Rng(100);
  var a = grow_random(6, 2, r1), b = grow_random(6, 2, r2), c = grow_random(6, 2, r3);
  test.assertEqual(a.expression(), b.expression());
  test.assertNotEqual(a.expression(), c.expression());
}

proc testRngRanges(test: borrowed Test) throws {
  var rng = new Rng(5);
  var hist: [0..<7] int;
  for 1..70000 {
    const u = rng.uniform();
    test.assertTrue(u >= 0.0 && u < 1.0);
    hist[rng.nextInt(7)] += 1;
  }
  // cada valor debe salir ~10000 veces (tolerancia amplia)
  for h in hist do test.assertTrue(h > 9000 && h < 11000);
}

UnitTest.main();
