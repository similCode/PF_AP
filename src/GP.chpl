/*
  Parte 4-A: algoritmo GP completo.

      full_gp(N, ...):
        1. inicializar la población P (tamaño N)
        2. evaluar el fitness de todos los árboles de P
        3. repetir
        4.    llenar el "parent pool" con torneos binarios repetidos
        5.    sacar padres al azar del parent pool (de dos en dos)
        6.    aplicar cruza o mutación (50/50) para crear la descendencia Q
        7.    evaluar el fitness de todos los árboles de Q
        8.    actualizar la población: mejor 50% de P + mejor 50% de Q
        9.  hasta la condición de paro
       10.  devolver el mejor individuo de P

  Detalles de implementación:

    * INVARIANTE: P se mantiene SIEMPRE ordenada por fitness ascendente
      (P[0] es el mejor).  Gracias a esto:
        - El torneo binario entre los índices i y j lo gana min(i, j): O(1).
        - El reemplazo "50/50 steady-state" es la etapa de MEZCLA de merge
          sort: la mitad superior de P (ya ordenada) se mezcla con la mitad
          superior de Q (ordenada con merge sort) en O(N), y el resultado
          vuelve a estar ordenado.
        - El mejor fitness nunca empeora (elitismo implícito).
    * Los árboles nunca se copian al reordenar la población: solo se mueven
      punteros ``owned`` (transferencia de propiedad, O(1)).  Los árboles
      descartados se liberan automáticamente.
    * Los operadores son los de profundidad protegida (Parte 3), así que
      ningún árbol supera ``maxDepth``.
    * Todo es secuencial (un solo hilo), como piden las reglas de la
      competencia.

  Costo por generación: O(N·S·m) para evaluar (S = tamaño medio de los
  árboles, m = ejemplos), O(N·S) para la variación y O(N log N) para ordenar Q.
*/
module GP {
  private use List, Time;
  private use Nodes, TreeGen, GeneticOps, Fitness, Data, Sorting, RandomGen;

  /* Parámetros del algoritmo. */
  record GPParams {
    /* Tamaño de la población N. */
    var populationSize: int = 5000;
    /* Profundidad máxima permitida para cualquier árbol. */
    var maxDepth: int = 7;
    /* Profundidad de la población inicial (-1 = usar maxDepth). */
    var initDepth: int = -1;
    /* Método de inicialización: "full", "grow" o "ramped". */
    var initMethod: string = "full";
    /* Número máximo de generaciones (condición de paro). */
    var generations: int = 50;
    /* Probabilidad de cruza (el resto es mutación). */
    var crossoverProb: real = 0.5;
    /* También se detiene si el mejor fitness llega a este valor. */
    var targetFitness: real = 0.0;
    /* Semilla del generador aleatorio. */
    var seed: int = 42;
    /* Cada cuántas generaciones se imprime el progreso (0 = nunca). */
    var logEvery: int = 1;
    /* Si es true, imprime una barra de progreso con el mejor MSE en cada
       generación (en lugar del log detallado). */
    var progressBar: bool = false;
  }

  /* Estadísticas de una generación. */
  record GenerationStats {
    var generation: int;
    var best: real;
    var median: real;
    var meanSize: real;
    var bestSize: int;
    var seconds: real;     // tiempo acumulado desde el inicio
  }

  /* Resultado de una ejecución. */
  record GPResult {
    var bestExpression: string;
    var bestFitness: real;
    var bestSize: int;
    var bestDepth: int;
    var generations: int;
    var evaluations: int;
    var seconds: real;
    var history: list(GenerationStats);
  }

  /* Motor de programación genética. */
  class GPEngine {
    var data: borrowed Dataset;
    var params: GPParams;
    var rng: Rng;
    var evaluator: owned Evaluator;
    var N: int;
    var popDom: domain(1);
    /* Población P, ordenada por fitness ascendente. */
    var trees: [popDom] owned Node?;
    /* fit[i] = MSE de trees[i]. */
    var fit: [popDom] real;
    var generation: int = 0;

    proc init(data: borrowed Dataset, params: GPParams) {
      this.data = data;
      this.params = params;
      this.rng = new Rng(params.seed);
      this.evaluator = new Evaluator(data, params.maxDepth + 1);
      this.N = params.populationSize;
      this.popDom = {0..<params.populationSize};
    }

    /* Profundidad de los árboles iniciales. */
    proc initialDepth(): int {
      return if params.initDepth < 0 then params.maxDepth
             else min(params.initDepth, params.maxDepth);
    }

    /* Pasos 1 y 2: crear y evaluar la población inicial. */
    proc initialize() {
      const d = initialDepth();
      const nv = data.nvars;
      for i in popDom {
        select params.initMethod {
          when "grow"   do trees[i] = grow_random(d, nv, rng);
          when "ramped" do trees[i] = grow_ramped(i, min(2, d), d, nv, rng);
          otherwise     do trees[i] = grow_full(d, nv, rng);
        }
        fit[i] = evaluator.mse(trees[i]!);
      }
      reorder(argsort(fit));
      generation = 0;
    }

    /* Reordena la población según la permutación ``order`` (solo mueve punteros). */
    proc reorder(const ref order: [] int) {
      var newTrees: [popDom] owned Node?;
      var newFit: [popDom] real;
      for k in popDom {
        newTrees[k] = trees[order[k]];
        newFit[k] = fit[order[k]];
      }
      trees <=> newTrees;
      fit = newFit;
    }

    /* Torneo binario: dos individuos al azar, gana el de menor MSE.
       Como P está ordenada, el ganador es simplemente el índice menor. */
    inline proc tournament(): int {
      const i = rng.nextInt(N), j = rng.nextInt(N);
      return min(i, j);
    }

    /* Paso 4: parent pool con N torneos binarios. */
    proc parentPool(): [0..<N] int {
      var pool: [0..<N] int;
      for k in 0..<N do pool[k] = tournament();
      return pool;
    }

    /* Mezcla aleatoria de Fisher–Yates, O(n). */
    proc shuffle(ref a: [] int) {
      for i in a.domain.low+1..a.domain.high by -1 {
        const j = a.domain.low + rng.nextInt(i - a.domain.low + 1);
        a[i] <=> a[j];
      }
    }

    /* Pasos 5-7: genera y evalúa la descendencia Q (N árboles). */
    proc makeOffspring(ref Q: [] owned Node?, ref fQ: [] real) {
      var pool = parentPool();
      shuffle(pool);
      const md = params.maxDepth, nv = data.nvars;
      var k = 0;
      while k + 1 < N {
        const a = trees[pool[k]]!, b = trees[pool[k + 1]]!;
        if rng.coin(params.crossoverProb) {
          var (c1, c2) = depth_protected_crossover(a, b, md, rng);
          Q[k] = c1;
          Q[k + 1] = c2;
        } else {
          Q[k] = depth_protected_mutation(a, md, nv, rng);
          Q[k + 1] = depth_protected_mutation(b, md, nv, rng);
        }
        k += 2;
      }
      if k < N then   // N impar: el último padre solo se muta
        Q[k] = depth_protected_mutation(trees[pool[k]]!, md, nv, rng);
      for i in 0..<N do fQ[i] = evaluator.mse(Q[i]!);
    }

    /* Paso 8: reemplazo 50/50 "steady-state".  Se conservan los mejores
       ceil(N/2) de P y los mejores floor(N/2) de Q, mezclándolos en orden. */
    proc updatePopulation(ref Q: [] owned Node?, const ref fQ: [] real) {
      const qOrder = argsort(fQ);
      const keepP = N - N / 2, keepQ = N / 2;
      var newTrees: [popDom] owned Node?;
      var newFit: [popDom] real;
      var i = 0, j = 0;
      for k in 0..<N {
        // En empate se prefiere al padre (estable y elitista).
        const takeP = j >= keepQ ||
                      (i < keepP && !fitLess(fQ[qOrder[j]], fit[i]));
        if takeP {
          newTrees[k] = trees[i];
          newFit[k] = fit[i];
          i += 1;
        } else {
          newTrees[k] = Q[qOrder[j]];
          newFit[k] = fQ[qOrder[j]];
          j += 1;
        }
      }
      trees <=> newTrees;     // los árboles que no pasaron se liberan
      fit = newFit;           // al salir de esta función
    }

    /* Una generación completa (pasos 4 a 8). */
    proc step() {
      var Q: [popDom] owned Node?;
      var fQ: [popDom] real;
      makeOffspring(Q, fQ);
      updatePopulation(Q, fQ);
      generation += 1;
    }

    /* Mejor individuo actual. */
    proc best(): borrowed Node { return trees[0]!; }

    /* Tamaño medio de los árboles de la población. */
    proc meanSize(): real {
      var s = 0;
      for i in popDom do s += trees[i]!.size();
      return s: real / N;
    }

    proc stats(seconds: real): GenerationStats {
      return new GenerationStats(generation, fit[0], fit[N / 2], meanSize(),
                                 trees[0]!.size(), seconds);
    }

    proc logStats(const ref st: GenerationStats) {
      writef("gen %4i  best %.10er  median %.6er  avgSize %8.1dr  bestSize %5i  t %8.2drs\n",
             st.generation, st.best, st.median, st.meanSize, st.bestSize,
             st.seconds);
    }

    /* Barra de progreso: una línea por generación con el mejor MSE. */
    proc logProgress(seconds: real) {
      const total = max(params.generations, 1);
      const width = 30;
      const filled = (generation * width) / total;
      const bar = "#" * filled + "-" * (width - filled);
      writef("[%s] %3i%%  gen %4i/%i  mejor MSE = %.10er  (%.2drs)\n",
             bar, (generation * 100) / total, generation, params.generations,
             fit[0], seconds);
    }

    /* Ejecuta el algoritmo completo (pasos 1 a 10). */
    proc run(): GPResult {
      var sw: stopwatch;
      sw.start();
      initialize();
      var res: GPResult;
      var st = stats(sw.elapsed());
      res.history.pushBack(st);
      if params.progressBar then logProgress(sw.elapsed());
      else if params.logEvery > 0 then logStats(st);
      while generation < params.generations &&
            fit[0] > params.targetFitness {
        step();
        st = stats(sw.elapsed());
        res.history.pushBack(st);
        if params.progressBar then logProgress(sw.elapsed());
        else if params.logEvery > 0 &&
           (generation % params.logEvery == 0 ||
            generation == params.generations) then logStats(st);
      }
      sw.stop();
      res.bestExpression = best().expression();
      res.bestFitness = fit[0];
      res.bestSize = best().size();
      res.bestDepth = best().depth();
      res.generations = generation;
      res.evaluations = evaluator.evaluations;
      res.seconds = sw.elapsed();
      return res;
    }
  }

  /* Interfaz del manual: ejecuta GP sobre el dataset y devuelve el resultado. */
  proc full_gp(data: borrowed Dataset, params: GPParams): GPResult {
    var engine = new GPEngine(data, params);
    return engine.run();
  }
}
