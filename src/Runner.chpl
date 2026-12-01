/*
  Ejecución "oficial" del proyecto:

      ./PF_AP parametros.json datos.csv

  1. Lee los parámetros del archivo JSON.
  2. Lee el dataset CSV.
  3. Corre el GP mostrando una barra de progreso con el mejor MSE
     en cada generación.
  4. Imprime el MSE final y el tiempo total.
  5. Guarda ``outputs.csv``: el dataset original + una columna con la
     predicción del mejor individuo.
*/
module Runner {
  private use IO, Time;
  private use Nodes, Data, Fitness, GP;

  /* Quita espacios y comillas de un texto del JSON. */
  private proc clean(s: string): string {
    return s.strip().strip("\"").strip();
  }

  /* Lee un JSON plano ({"clave": valor, ...}) y llena los parámetros. */
  proc readParams(path: string): GPParams throws {
    var f = open(path, ioMode.r);
    var r = f.reader(locking=false);
    var text = r.readAll(string);
    r.close();
    f.close();

    var p: GPParams;
    p.logEvery = 0;
    p.progressBar = true;

    text = text.strip().strip("{").strip("}");
    for entry in text.split(",") {
      if entry.strip().isEmpty() then continue;
      const parts = entry.split(":", maxsplit=1);
      if parts.size != 2 then
        throw new IllegalArgumentError(path + ": entrada inválida: " + entry.strip());
      const key = clean(parts[0]), value = clean(parts[1]);
      select key {
        when "popSize", "populationSize", "poblacion"
          do p.populationSize = value: int;
        when "maxDepth", "profundidad"
          do p.maxDepth = value: int;
        when "generations", "generaciones"
          do p.generations = value: int;
        when "seed", "semilla"
          do p.seed = value: int;
        when "crossoverProb", "probCruza"
          do p.crossoverProb = value: real;
        when "initMethod"
          do p.initMethod = value;
        when "initDepth"
          do p.initDepth = value: int;
        when "targetFitness"
          do p.targetFitness = value: real;
        otherwise
          writeln("Aviso: parámetro desconocido '", key, "' (se ignora)");
      }
    }
    return p;
  }

  /* Escribe el dataset con una columna extra de predicciones. */
  proc writeOutputs(path: string, ds: borrowed Dataset, best: borrowed Node) throws {
    var f = open(path, ioMode.cw);
    var w = f.writer(locking=false);
    for v in 1..ds.nvars do w.write("x", v, ",");
    w.writeln("y,prediccion");
    for i in 0..<ds.n {
      for v in 0..<ds.nvars do w.write(fmtReal(ds.rows[i][v]), ",");
      w.writeln(fmtReal(ds.y[i]), ",", fmtReal(best.eval(ds.rows[i])));
    }
    w.close();
    f.close();
  }

  proc runFromFiles(jsonPath: string, csvPath: string) throws {
    var sw: stopwatch;
    sw.start();

    const p = readParams(jsonPath);
    var ds = readCSV(csvPath);
    writeln("Dataset    : ", csvPath, " (", ds.n, " filas, ", ds.nvars, " variable(s))");
    writeln("Parámetros : población=", p.populationSize, " profundidad=", p.maxDepth,
            " generaciones=", p.generations, " semilla=", p.seed);
    writeln();

    var engine = new GPEngine(ds.borrow(), p);
    const res = engine.run();

    writeOutputs("outputs.csv", ds.borrow(), engine.best());
    sw.stop();

    writeln();
    writeln("Mejor expresión : ", res.bestExpression);
    writef("MSE final       : %.10er\n", res.bestFitness);
    writef("Tiempo          : %.3dr s\n", sw.elapsed());
    writeln("Predicciones guardadas en outputs.csv");
  }
}
