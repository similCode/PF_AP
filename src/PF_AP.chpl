/*
  Proyecto final de Algoritmia y Programación — Programación Genética (GP).
  Equipo 3, Estudiante A: implementación convencional de alto nivel en Chapel.

  Programa principal.  El modo de ejecución se elige con ``--mode``:

    demo            Ejemplos del manual paso a paso (Partes 1 a 3).
    gp              Ejecuta el algoritmo GP sobre un dataset (Parte 4-A).
    bench-crossover Benchmark de cruza (Parte 4-B).
    bench-gp        Benchmark del algoritmo completo (Parte 4-C).
    eval            Evalúa una expresión dada con --expr sobre el dataset
                    (verificación cruzada con las otras implementaciones).
    dump            Genera --count árboles aleatorios y guarda su expresión,
                    profundidad, tamaño y MSE en un CSV (verificación cruzada).

  Ejemplos:
    ./target/release/PF_AP --mode=gp --data=docs/dataset3a.csv --maxDepth=9
    ./target/release/PF_AP --mode=bench-crossover
    ./target/release/PF_AP --mode=eval --expr="(x1 + (x2 * 0.5))"
*/
module PF_AP {
  private use IO, List, Time;
  private use Nodes, Data, Fitness, TreeGen, GeneticOps, RandomGen, GP,
              Benchmark, ExprParser, Runner;

  // ----------------------------- opciones -----------------------------
  /* Modo de ejecución (ver arriba). */
  config const mode = "demo";
  /* Ruta del dataset CSV. */
  config const data = "docs/dataset3a.csv";
  /* Semilla del generador aleatorio. */
  config const seed = 42;

  // GP
  config const popSize = 5000;
  config const maxDepth = 7;
  config const initDepth = -1;
  config const initMethod = "full";
  config const generations = 50;
  config const crossoverProb = 0.5;
  config const targetFitness = 0.0;
  config const logEvery = 1;

  // Benchmarks
  /* Lista de profundidades separadas por comas ("" = las del manual). */
  config const depths = "";
  config const numTrees = 10000;
  config const reps = 3;
  config const nvars = 2;
  /* Archivo CSV de salida ("" = ruta por defecto en results/). */
  config const outFile = "";

  // eval / dump
  config const expr = "";
  config const count = 200;
  config const dumpDepth = 6;

  /* Convierte "7,9,12" en un arreglo de enteros. */
  proc parseDepths(s: string, defaults: [] int): [] int throws {
    if s.strip().isEmpty() then return defaults;
    var l: list(int);
    for p in s.split(",") do
      if !p.strip().isEmpty() then l.pushBack(p.strip(): int);
    return l.toArray();
  }

  proc main(args: [] string) throws {
    // Uso principal:  ./PF_AP parametros.json datos.csv
    if args.size == 3 {
      runFromFiles(args[1], args[2]);
      return;
    }
    if args.size != 1 {
      writeln("Uso: ", args[0], " parametros.json datos.csv");
      exit(1);
    }
    select mode {
      when "demo"            do runDemo();
      when "gp"              do runGP();
      when "bench-crossover" do runBenchCrossover();
      when "bench-gp"        do runBenchGP();
      when "eval"            do runEval();
      when "dump"            do runDump();
      otherwise {
        writeln("Modo desconocido: ", mode);
        writeln("Modos: demo | gp | bench-crossover | bench-gp | eval | dump");
        exit(1);
      }
    }
  }

  // --------------------------------------------------------------------

  proc runGP() throws {
    var ds = readCSV(data);
    writeln("Dataset ", data, ": ", ds.n, " ejemplos, ", ds.nvars,
            " variable(s); varianza de y = ", ds.varianceY());
    var p: GPParams;
    p.populationSize = popSize;
    p.maxDepth = maxDepth;
    p.initDepth = initDepth;
    p.initMethod = initMethod;
    p.generations = generations;
    p.crossoverProb = crossoverProb;
    p.targetFitness = targetFitness;
    p.seed = seed;
    p.logEvery = logEvery;
    writeln("Parámetros: N=", p.populationSize, " maxDepth=", p.maxDepth,
            " init=", p.initMethod, " generaciones=", p.generations,
            " cruza=", p.crossoverProb, " semilla=", p.seed);
    const res = full_gp(ds, p);
    writeln();
    writeln("Mejor individuo  : ", res.bestExpression);
    writeln("MSE              : ", res.bestFitness);
    writeln("Tamaño/profundidad: ", res.bestSize, " nodos / ", res.bestDepth);
    writeln("Generaciones     : ", res.generations);
    writeln("Evaluaciones     : ", res.evaluations);
    writeln("Tiempo           : ", res.seconds, " s");
  }

  proc runBenchCrossover() throws {
    const ds = parseDepths(depths, [7, 9, 10, 12, 15]);
    const path = if outFile.isEmpty() then "results/bench_crossover.csv" else outFile;
    benchCrossover(ds, numTrees, reps, nvars, seed, path);
  }

  proc runBenchGP() throws {
    var dset = readCSV(data);
    const ds = parseDepths(depths, [7, 9, 12]);
    const path = if outFile.isEmpty() then "results/bench_gp.csv" else outFile;
    writeln("Dataset ", data, ": ", dset.n, " ejemplos, ", dset.nvars, " variable(s)");
    benchGP(dset, ds, popSize, generations, reps, seed, logEvery, path);
  }

  proc runEval() throws {
    if expr.isEmpty() then
      halt("Use --expr=\"...\" para indicar la expresión a evaluar");
    var ds = readCSV(data);
    var t = parseExpression(expr);
    var ev = new Evaluator(ds);
    writeln("Expresión   : ", t.expression());
    writeln("Profundidad : ", t.depth());
    writeln("Nodos       : ", t.size());
    writeln("MSE (eval)  : ", fitness(t, ds));
    writeln("MSE (batch) : ", ev.mse(t));
    const k = min(5, ds.n);
    writeln("Primeras ", k, " predicciones:");
    for i in 0..<k do writeln("  x = ", ds.rows[i], "  ->  ", t.eval(ds.rows[i]),
                              "   (y = ", ds.y[i], ")");
  }

  proc runDump() throws {
    var ds = readCSV(data);
    var rng = new Rng(seed);
    var ev = new Evaluator(ds);
    const path = if outFile.isEmpty() then "results/dump_trees.csv" else outFile;
    ensureParentDir(path);
    var f = open(path, ioMode.cw);
    var w = f.writer(locking=false);
    w.writeln("id,depth,size,mse,expression");
    for i in 0..<count {
      var t = if i % 2 == 0 then grow_full(1 + i % dumpDepth, ds.nvars, rng)
                            else grow_random(1 + i % dumpDepth, ds.nvars, rng);
      w.writef("%i,%i,%i,%.17er,\"%s\"\n", i, t.depth(), t.size(), ev.mse(t),
               t.expression());
    }
    w.close();
    f.close();
    writeln(count, " árboles guardados en ", path);
  }

  // --------------------------------------------------------------------
  //  Demostración de las Partes 1 a 3 con los ejemplos del manual
  // --------------------------------------------------------------------

  proc title(s: string) {
    writeln();
    writeln("=" * 72);
    writeln(s);
    writeln("=" * 72);
  }

  proc runDemo() throws {
    var rng = new Rng(seed);

    title("Parte 1-A/B: clases del árbol y métodos recursivos");
    // (x1 + (x2 * 0.5))  -- ejemplo de la página 2 del manual
    var t = new NodeInternal(Op.Add, new NodeVariable(0),
              new NodeInternal(Op.Mul, new NodeVariable(1), new NodeConstant(0.5)));
    writeln("root.expression()           = ", t.expression());
    const x = [2.0, 3.0, 0.0];
    writeln("root.eval([2.0, 3.0, 0.0])  = ", t.eval(x), "   (manual: 3.5)");
    writeln("profundidad = ", t.depth(), ", nodos = ", t.size());

    title("Parte 1-C: fitness con MSE (tabla del manual)");
    var values: list(real);
    for v in [1.0, 2.0, 0.0, 2.5,
              0.0, 1.0, 1.0, 1.0,
              2.0, 0.5, 1.0, 3.5] do values.pushBack(v);
    var tiny = datasetFromValues(values, 4, "manual");
    for i in 0..<tiny.n do
      writeln("  x = ", tiny.rows[i], "  ŷ = ", t.eval(tiny.rows[i]),
              "  y = ", tiny.y[i]);
    writeln("MSE = ", fitness(t, tiny), "   (esperado 0.6875)");

    title("Parte 1: operadores protegidos");
    var dz = new NodeInternal(Op.Div, new NodeConstant(1.0), new NodeConstant(0.0));
    var sn = new NodeInternal(Op.Sqrt, new NodeConstant(-4.0));
    writeln(dz.expression(), " = ", dz.eval(x), "   (1/ε con ε = 1e-12)");
    writeln(sn.expression(), " = ", sn.eval(x), "   (sqrt(max(-4, 0)))");

    title("Parte 2-A: árboles aleatorios");
    for d in 1..3 {
      var a = grow_random(d, 3, rng);
      writeln("grow_random(", d, ", 3): depth=", a.depth(), "  ", a.expression());
    }
    for d in 1..3 {
      var a = grow_full(d, 3, rng);
      writeln("grow_full(", d, ", 3):   depth=", a.depth(), "  ", a.expression());
    }

    title("Parte 2-B: clonación (copia profunda)");
    var orig = grow_full(2, 2, rng);
    var cl: owned Node? = clone(orig);
    writeln("original: ", orig.expression());
    writeln("clon    : ", cl!.expression());
    var mutated = depth_protected_mutation(cl!, 2, 2, rng);
    cl = mutated;
    writeln("tras modificar el clon:");
    writeln("original: ", orig.expression(), "   <- sin cambios");
    writeln("clon    : ", cl!.expression());

    title("Parte 2-C: cruza");
    var p1 = grow_full(2, 4, rng), p2 = grow_full(2, 4, rng);
    writeln("padre 1: ", p1.expression());
    writeln("padre 2: ", p2.expression());
    var (h1, h2) = crossover(p1, p2, rng);
    writeln("hijo 1 : ", h1!.expression());
    writeln("hijo 2 : ", h2!.expression());
    writeln("padres intactos: ", p1.expression(), " | ", p2.expression());
    writeln("nodos padres = ", p1.size() + p2.size(),
            ", nodos hijos = ", h1!.size() + h2!.size(), " (se conservan)");

    title("Parte 3-A: mutación");
    var m = mutation(p1, 4, rng, subtreeDepth=2);
    writeln("original: ", p1.expression());
    writeln("mutado  : ", m!.expression());

    title("Parte 3-B/C: operadores con protección de profundidad (maxDepth = 4)");
    var q1 = grow_full(4, 2, rng), q2 = grow_full(4, 2, rng);
    var worst = 0;
    for 1..1000 {
      var (c1, c2) = depth_protected_crossover(q1, q2, 4, rng);
      var mm = depth_protected_mutation(q1, 4, 2, rng);
      worst = max(worst, c1!.depth(), c2!.depth(), mm!.depth());
    }
    writeln("1000 cruzas + 1000 mutaciones protegidas: profundidad máxima observada = ",
            worst, " (límite 4)");

    title("Parte 4: GP corto sobre dataset1a (1 variable)");
    var ds = readCSV("docs/dataset1a.csv");
    var p: GPParams;
    p.populationSize = 500;
    p.maxDepth = 6;
    p.generations = 20;
    p.seed = seed;
    p.logEvery = 5;
    const res = full_gp(ds, p);
    writeln("mejor: ", res.bestExpression);
    writeln("MSE = ", res.bestFitness, " (varianza de y = ", ds.varianceY(), ")");
  }
}
