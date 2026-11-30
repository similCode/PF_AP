/*
  Pruebas del ordenamiento (merge sort de índices) y del algoritmo GP
  completo (Parte 4-A).
*/
use UnitTest, List, Math;
use Nodes, Sorting, RandomGen, GP, Data, Fitness, TreeGen;

proc testMergeSortRandom(test: borrowed Test) throws {
  var rng = new Rng(1);
  for n in [0, 1, 2, 3, 15, 16, 17, 31, 32, 33, 100, 1000, 5000] {
    var key: [0..<n] real;
    for i in 0..<n do key[i] = rng.uniform(-10.0, 10.0);
    const idx = argsort(key);
    test.assertTrue(isSortedBy(idx, key));
    // es una permutación de 0..n-1
    var seen: [0..<n] bool;
    for i in idx do seen[i] = true;
    for s in seen do test.assertTrue(s);
  }
}

proc testMergeSortIsStable(test: borrowed Test) throws {
  var rng = new Rng(2);
  const n = 3000;
  var key: [0..<n] real;
  for i in 0..<n do key[i] = rng.nextInt(10): real;   // muchos empates
  const idx = argsort(key);
  for i in 1..<n do
    if key[idx[i]] == key[idx[i-1]] then test.assertTrue(idx[i] > idx[i-1]);
}

proc testNaNAndInfGoLast(test: borrowed Test) throws {
  var key = [3.0, nan, 1.0, inf, -2.0, nan, 0.5];
  const idx = argsort(key);
  test.assertEqual(key[idx[0]], -2.0);
  test.assertEqual(key[idx[3]], 3.0);
  test.assertEqual(key[idx[4]], inf);
  test.assertTrue(isNan(key[idx[5]]) && isNan(key[idx[6]]));
}

/* Dataset sintético con solución exacta conocida: y = x1*x1 + x2. */
proc syntheticDataset(): owned Dataset {
  var values: list(real);
  var rng = new Rng(3);
  for 1..60 {
    const x1 = rng.uniform(-1.0, 1.0), x2 = rng.uniform(-1.0, 1.0);
    values.pushBack(x1); values.pushBack(x2); values.pushBack(x1 * x1 + x2);
  }
  return datasetFromValues(values, 3);
}

proc testGPInvariants(test: borrowed Test) throws {
  var ds = readCSV("docs/dataset2.csv");
  var p: GPParams;
  p.populationSize = 200;
  p.maxDepth = 5;
  p.generations = 0;
  p.logEvery = 0;
  p.seed = 4;
  var gp = new GPEngine(ds, p);
  gp.initialize();
  var ev = new Evaluator(ds);
  var prevBest = gp.fit[0];
  for g in 1..15 {
    gp.step();
    // P ordenada por fitness y los fitness guardados son correctos
    for i in 1..<p.populationSize do test.assertFalse(fitLess(gp.fit[i], gp.fit[i-1]));
    for i in 0..<p.populationSize by 17 do
      test.assertTrue(ev.mse(gp.trees[i]!) == gp.fit[i]);
    // ningún árbol excede la profundidad máxima
    for i in 0..<p.populationSize do test.assertTrue(gp.trees[i]!.depth() <= p.maxDepth);
    // elitismo: el mejor fitness nunca empeora
    test.assertTrue(gp.fit[0] <= prevBest);
    prevBest = gp.fit[0];
  }
}

proc testGPLearnsSyntheticTarget(test: borrowed Test) throws {
  var ds = syntheticDataset();
  var p: GPParams;
  p.populationSize = 500;
  p.maxDepth = 4;
  p.initMethod = "ramped";
  p.generations = 30;
  p.targetFitness = 1e-12;
  p.logEvery = 0;
  p.seed = 5;
  const res = full_gp(ds, p);
  // la varianza de y es ~0.4; el GP debe bajar el error de forma notable
  test.assertTrue(res.bestFitness < 0.01 * ds.varianceY());
  // el historial es monótono no creciente
  var prev = inf;
  for st in res.history { test.assertTrue(st.best <= prev); prev = st.best; }
}

proc testGPDeterministic(test: borrowed Test) throws {
  var ds = readCSV("docs/dataset1a.csv");
  var p: GPParams;
  p.populationSize = 100;
  p.maxDepth = 5;
  p.generations = 5;
  p.logEvery = 0;
  p.seed = 6;
  const r1 = full_gp(ds, p), r2 = full_gp(ds, p);
  test.assertEqual(r1.bestExpression, r2.bestExpression);
  test.assertTrue(r1.bestFitness == r2.bestFitness);
}

UnitTest.main();
