/*
  Partes 4-B y 4-C: benchmarks.

  4-B  Benchmark de cruza
       Para cada profundidad d se generan ``numTrees`` (10,000) árboles
       completos con grow_full(d).  En cada repetición se baraja la lista y
       se cruzan los pares disjuntos (0,1), (2,3), ...: cada uno de los
       10,000 árboles participa exactamente una vez (5,000 cruzas).
       Se mide SOLO la llamada a ``crossover`` (clonación + selección de los
       puntos de corte + intercambio); la liberación de los hijos ocurre
       fuera del cronómetro.  Se reportan: tiempo total, media y desviación
       estándar entre repeticiones y tiempo por cruza.

  4-C  Benchmark del algoritmo completo
       Población 5,000, inicialización 100% full, cruza/mutación 50/50 y
       profundidad máxima 7, 9 y 12 (parámetros fijos, solo cambia la
       profundidad).  Se reportan tiempo total y mejor fitness.

  Todo se ejecuta en un solo hilo.
*/
module Benchmark {
  private use Time, IO, List, FileSystem, Path, Math;
  private use Nodes, TreeGen, GeneticOps, RandomGen, GP, Data;

  /* Crea el directorio del archivo si no existe. */
  proc ensureParentDir(path: string) throws {
    const dir = dirname(path);
    if dir != "" && !exists(dir) then mkdir(dir, parents=true);
  }

  /* Media y desviación estándar muestral. */
  proc meanStd(const ref xs: [] real): (real, real) {
    const n = xs.size;
    var m = 0.0;
    for x in xs do m += x;
    m /= n;
    if n < 2 then return (m, 0.0);
    var s = 0.0;
    for x in xs do s += (x - m) ** 2;
    return (m, sqrt(s / (n - 1)));
  }

  /* Parte 4-B. */
  proc benchCrossover(const ref depths: [] int, numTrees: int, reps: int,
                      nvars: int, seed: int, csvPath: string) throws {
    ensureParentDir(csvPath);
    var f = open(csvPath, ioMode.cw);
    var w = f.writer(locking=false);
    w.writeln("depth,num_trees,crossovers_per_rep,reps,mean_nodes_per_tree,",
              "generation_s,crossover_total_s_mean,crossover_total_s_std,",
              "time_per_crossover_us,wall_per_rep_s");

    writeln("Benchmark de cruza: ", numTrees, " árboles completos por profundidad, ",
            reps, " repeticiones, ", nvars, " variables");
    writef("%6s %12s %10s %14s %12s %16s\n", "depth", "nodos/árbol",
           "gen (s)", "cruzas (s)", "± std (s)", "µs por cruza");

    for d in depths {
      var rng = new Rng(seed + d);
      var pool: [0..<numTrees] owned Node?;
      var sw: stopwatch;
      sw.start();
      for i in 0..<numTrees do pool[i] = grow_full(d, nvars, rng);
      sw.stop();
      const genSeconds = sw.elapsed();
      var totalNodes = 0;
      for i in 0..<numTrees do totalNodes += pool[i]!.size();
      const meanNodes = totalNodes: real / numTrees;

      const pairs = numTrees / 2;
      var times: [1..reps] real;
      var walls: [1..reps] real;
      var order: [0..<numTrees] int;
      for i in 0..<numTrees do order[i] = i;
      for r in 1..reps {
        // barajar (Fisher-Yates) para formar pares distintos en cada repetición
        for i in 1..<numTrees by -1 {
          const j = rng.nextInt(i + 1);
          order[i] <=> order[j];
        }
        var t: stopwatch, wall: stopwatch;
        wall.start();
        for p in 0..<pairs {
          const a = pool[order[2*p]]!, b = pool[order[2*p + 1]]!;
          t.start();
          var (c1, c2) = crossover(a, b, rng);
          t.stop();
          // c1 y c2 se liberan aquí, fuera del tiempo medido
        }
        wall.stop();
        times[r] = t.elapsed();
        walls[r] = wall.elapsed();
      }
      const (m, s) = meanStd(times);
      const (mw, _) = meanStd(walls);
      const perCross = m / pairs * 1e6;
      writef("%6i %12.1dr %10.3dr %14.4dr %12.4dr %16.3dr\n",
             d, meanNodes, genSeconds, m, s, perCross);
      w.writef("%i,%i,%i,%i,%.2dr,%.6dr,%.6dr,%.6dr,%.4dr,%.6dr\n",
               d, numTrees, pairs, reps, meanNodes, genSeconds, m, s,
               perCross, mw);
    }
    w.close();
    f.close();
    writeln("Resultados guardados en ", csvPath);
  }

  /* Parte 4-C. */
  proc benchGP(data: borrowed Dataset, const ref depths: [] int,
               popSize: int, generations: int, reps: int, seed: int,
               logEvery: int, csvPath: string) throws {
    ensureParentDir(csvPath);
    var f = open(csvPath, ioMode.cw);
    var w = f.writer(locking=false);
    w.writeln("max_depth,rep,seed,population,generations,runtime_s,",
              "best_fitness,best_size,best_depth,evaluations,best_expression");

    var summary: list((int, real, real, real, real));
    for d in depths {
      var times: [1..reps] real;
      var fits: [1..reps] real;
      for r in 1..reps {
        var p: GPParams;
        p.populationSize = popSize;
        p.maxDepth = d;
        p.initDepth = d;
        p.initMethod = "full";
        p.generations = generations;
        p.crossoverProb = 0.5;
        p.targetFitness = -1.0;      // no parar antes: carga de trabajo fija
        p.seed = seed + r - 1;
        p.logEvery = logEvery;
        writeln("\n=== GP: profundidad máxima ", d, ", repetición ", r,
                " (semilla ", p.seed, ") ===");
        const res = full_gp(data, p);
        times[r] = res.seconds;
        fits[r] = res.bestFitness;
        writeln("tiempo ", res.seconds, " s   mejor MSE ", res.bestFitness);
        w.writef("%i,%i,%i,%i,%i,%.6dr,%.17er,%i,%i,%i,\"%s\"\n",
                 d, r, p.seed, popSize, res.generations, res.seconds,
                 res.bestFitness, res.bestSize, res.bestDepth,
                 res.evaluations, res.bestExpression);
        w.flush();

        // curva de convergencia
        const histPath = csvPath.replace(".csv", "") + "_history_d" + d:string +
                         "_r" + r:string + ".csv";
        var hf = open(histPath, ioMode.cw);
        var hw = hf.writer(locking=false);
        hw.writeln("generation,best,median,mean_size,best_size,seconds");
        for st in res.history do
          hw.writef("%i,%.17er,%.17er,%.3dr,%i,%.6dr\n", st.generation,
                    st.best, st.median, st.meanSize, st.bestSize, st.seconds);
        hw.close();
        hf.close();
      }
      const (mt, st) = meanStd(times);
      const (mf, sf) = meanStd(fits);
      summary.pushBack((d, mt, st, mf, sf));
    }
    w.close();
    f.close();

    writeln("\nResumen (", reps, " repetición(es), población ", popSize, ", ",
            generations, " generaciones):");
    writef("%10s %14s %12s %16s %14s\n", "max_depth", "tiempo (s)", "± std",
           "mejor MSE", "± std");
    for (d, mt, st, mf, sf) in summary do
      writef("%10i %14.3dr %12.3dr %16.6er %14.3er\n", d, mt, st, mf, sf);
    writeln("Resultados guardados en ", csvPath);
  }
}
