/*
  Pruebas de la Parte 1: clases del árbol, expression(), eval(), operadores
  protegidos, fitness (MSE) y el parser de expresiones.
*/
use UnitTest, List, Math;
use Nodes, Data, Fitness, TreeGen, RandomGen, ExprParser;

/* (x1 + (x2 * 0.5)): el ejemplo de la página 2 del manual. */
proc manualTree(): owned Node {
  return new NodeInternal(Op.Add, new NodeVariable(0),
           new NodeInternal(Op.Mul, new NodeVariable(1), new NodeConstant(0.5)));
}

/* Dataset de la tabla de la página 2 del manual (n = 3, d = 3). */
proc manualDataset(): owned Dataset {
  var values: list(real);
  for v in [1.0, 2.0, 0.0, 2.5,
            0.0, 1.0, 1.0, 1.0,
            2.0, 0.5, 1.0, 3.5] do values.pushBack(v);
  return datasetFromValues(values, 4);
}

proc testExpressionManual(test: borrowed Test) throws {
  var t = manualTree();
  test.assertEqual(t.expression(), "(x1 + (x2 * 0.5))");
}

proc testEvalManual(test: borrowed Test) throws {
  var t = manualTree();
  test.assertEqual(t.eval([2.0, 3.0, 0.0]), 3.5);
}

proc testDepthAndSize(test: borrowed Test) throws {
  var t = manualTree();
  test.assertEqual(t.depth(), 2);
  test.assertEqual(t.size(), 5);
  var leaf = new NodeConstant(1.0);
  test.assertEqual(leaf.depth(), 0);
  test.assertEqual(leaf.size(), 1);
  var s = new NodeInternal(Op.Sqrt, new NodeVariable(0));
  test.assertEqual(s.depth(), 1);
  test.assertEqual(s.size(), 2);
  test.assertEqual(s.expression(), "sqrt(x1)");
}

proc testProtectedOperators(test: borrowed Test) throws {
  // división entre 0 -> a / ε
  test.assertEqual(pdiv(1.0, 0.0), 1.0 / 1e-12);
  // |b| < ε -> se reemplaza por ε (incluso si b es negativo)
  test.assertEqual(pdiv(2.0, -1e-13), 2.0 / 1e-12);
  // |b| >= ε -> división normal
  test.assertEqual(pdiv(1.0, 4.0), 0.25);
  test.assertEqual(pdiv(1.0, -1e-12), -1e12);
  // raíz de negativo -> 0
  test.assertEqual(psqrt(-4.0), 0.0);
  test.assertEqual(psqrt(9.0), 3.0);
}

proc testFitnessManualTable(test: borrowed Test) throws {
  var t = manualTree();
  var ds = manualDataset();
  // predicciones 2.0, 0.5, 2.25 -> errores 0.25, 0.25, 1.5625 -> MSE 0.6875
  test.assertEqual(fitness(t, ds), 0.6875);
  var ev = new Evaluator(ds);
  test.assertEqual(ev.mse(t), 0.6875);
}

proc testNaNFitnessIsInfinite(test: borrowed Test) throws {
  // (1/0) - (1/0) da un número finito (1e12 - 1e12 = 0), pero
  // ((1/0)*(1/0))*((1/0)*(1/0)) ... desborda a +inf; inf - inf = NaN
  var big = new NodeInternal(Op.Div, new NodeConstant(1.0), new NodeConstant(0.0));
  var t: owned Node = big.clone();
  for 1..5 do t = new NodeInternal(Op.Mul, t.clone(), t.clone());  // (1e12)^32 = inf
  var nan = new NodeInternal(Op.Sub, t.clone(), t.clone());        // inf - inf
  var ds = manualDataset();
  test.assertTrue(isNan(nan.eval([0.0, 0.0, 0.0])));
  test.assertEqual(fitness(nan, ds), inf);
  var ev = new Evaluator(ds);
  test.assertEqual(ev.mse(nan), inf);
}

/* La evaluación vectorizada debe dar EXACTAMENTE lo mismo que eval(vector). */
proc testBatchEqualsPointwise(test: borrowed Test) throws {
  var ds = readCSV("docs/dataset3a.csv");
  var ev = new Evaluator(ds);
  var rng = new Rng(7);
  for k in 0..<300 {
    var t = if k % 2 == 0 then grow_full(1 + k % 8, ds.nvars, rng)
                          else grow_random(1 + k % 10, ds.nvars, rng);
    ev.predict(t);
    for i in 0..<ds.n {
      const a = t.eval(ds.rows[i]);
      const b = ev.pred[i];
      test.assertTrue(a == b || (isNan(a) && isNan(b)));
    }
    const f1 = fitness(t, ds), f2 = ev.mse(t);
    test.assertTrue(f1 == f2);
  }
}

proc testEvaluatorGrowsWorkspace(test: borrowed Test) throws {
  var ds = manualDataset();
  var ev = new Evaluator(ds, levels=1);
  var rng = new Rng(3);
  var t = grow_full(12, 3, rng);           // más profundo que el workspace
  test.assertEqual(ev.mse(t), fitness(t, ds));
}

proc testFmtRealRoundTrip(test: borrowed Test) throws {
  var rng = new Rng(11);
  for 1..2000 {
    const x = rng.uniform(-1.0, 1.0);
    test.assertTrue(fmtReal(x): real == x);
  }
  for x in [0.0, 1.0, -0.5, 1e-20, -3.25e-7, 123456.0, 1e300] do
    test.assertTrue(fmtReal(x): real == x);
  test.assertEqual(fmtReal(0.5), "0.5");
  test.assertEqual(fmtReal(-0.7), "-0.7");
}

/* parse(t.expression()) reconstruye el mismo árbol (misma expresión y
   misma evaluación), para árboles aleatorios. */
proc testParserRoundTrip(test: borrowed Test) throws {
  var rng = new Rng(5);
  var ds = readCSV("docs/dataset2.csv");
  var ev = new Evaluator(ds);
  for k in 0..<200 {
    var t = grow_random(1 + k % 7, 3, rng);
    var p = parseExpression(t.expression());
    test.assertEqual(p.expression(), t.expression());
    test.assertEqual(p.size(), t.size());
    test.assertEqual(p.depth(), t.depth());
    if k < 100 then {
      var t2 = grow_full(1 + k % 6, ds.nvars, rng);
      var p2 = parseExpression(t2.expression());
      test.assertTrue(ev.mse(p2) == ev.mse(t2));
    }
  }
}

proc testParserManual(test: borrowed Test) throws {
  var t = parseExpression("  ( x1 +(x2 * 0.5) )");
  test.assertEqual(t.expression(), "(x1 + (x2 * 0.5))");
  test.assertEqual(t.eval([2.0, 3.0]), 3.5);
  var u = parseExpression("(x2 - -0.7)");
  test.assertEqual(u.eval([0.0, 1.0]), 1.7);
  var v = parseExpression("sqrt((x1 / 1e-3))");
  test.assertEqual(v.eval([4.0]), sqrt(4000.0));
}

proc testParserRejectsGarbage(test: borrowed Test) throws {
  var errors = 0;
  for bad in ["(x1 + )", "(x1 ^ x2)", "x0", "sqrt x1", "(x1 + x2", "(x1 + x2))", "y1"] {
    try { var t = parseExpression(bad); } catch { errors += 1; }
  }
  test.assertEqual(errors, 7);
}

UnitTest.main();
