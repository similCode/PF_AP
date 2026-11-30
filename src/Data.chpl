/*
  Conjuntos de datos (X, y) para la regresión simbólica.

  Cada fila del CSV es un ejemplo; las primeras ``d`` columnas son las
  variables de entrada (x1 ... xd) y la última columna es el valor objetivo y.

  El dataset se guarda en DOS disposiciones de memoria:
    * ``rows[i]``  -> vector de entrada del ejemplo i  (lo usa ``eval(vector)``)
    * ``cols[v]``  -> todos los valores de la variable v (lo usa la evaluación
                      vectorizada ``evalBatch``, que recorre la memoria de forma
                      contigua y es mucho más rápida).
  Duplicar X cuesta O(n·d) de memoria extra, despreciable frente a la
  población de árboles.
*/
module Data {
  private use IO, List;

  class Dataset {
    /* Número de ejemplos (filas). */
    var n: int;
    /* Número de variables de entrada. */
    var nvars: int;
    /* Entradas por filas: rows[i][v]. */
    var rows: [0..<n] [0..<nvars] real;
    /* Entradas por columnas: cols[v][i]. */
    var cols: [0..<nvars] [0..<n] real;
    /* Valores objetivo. */
    var y: [0..<n] real;
    /* Nombre (normalmente la ruta del archivo). */
    var name: string;

    /* Fija el valor x_v del ejemplo i en ambas disposiciones. */
    proc ref setX(i: int, v: int, value: real) {
      rows[i][v] = value;
      cols[v][i] = value;
    }

    /* Varianza de y (MSE del mejor modelo constante): referencia útil. */
    proc varianceY(): real {
      var mean = 0.0;
      for i in 0..<n do mean += y[i];
      mean /= n;
      var s = 0.0;
      for i in 0..<n do s += (y[i] - mean) ** 2;
      return s / n;
    }
  }

  /* Construye un dataset a partir de una lista plana de valores (fila por fila). */
  proc datasetFromValues(const ref values: list(real), ncols: int,
                         name: string = ""): owned Dataset {
    const n = values.size / ncols;
    var ds = new Dataset(n, ncols - 1);
    ds.name = name;
    for i in 0..<n {
      for v in 0..<ncols-1 do ds.setX(i, v, values[i*ncols + v]);
      ds.y[i] = values[i*ncols + ncols - 1];
    }
    return ds;
  }

  /* Lee un CSV numérico.  Ignora líneas vacías y una cabecera no numérica. */
  proc readCSV(path: string): owned Dataset throws {
    var f = open(path, ioMode.r);
    var r = f.reader(locking=false);
    var values: list(real);
    var ncols = -1;
    var line: string;
    var lineNo = 0;
    while r.readLine(line) {
      lineNo += 1;
      const t = line.strip();
      if t.isEmpty() then continue;
      var row: list(real);
      var numeric = true;
      for p in t.split(",") {
        try {
          row.pushBack(p.strip(): real);
        } catch {
          numeric = false;
          break;
        }
      }
      if !numeric {
        if values.isEmpty() && ncols == -1 then continue;   // cabecera
        throw new IllegalArgumentError(
          path + ":" + lineNo:string + ": valor no numérico");
      }
      if ncols == -1 then ncols = row.size;
      else if row.size != ncols then
        throw new IllegalArgumentError(
          path + ":" + lineNo:string + ": se esperaban " + ncols:string +
          " columnas y hay " + row.size:string);
      for v in row do values.pushBack(v);
    }
    r.close();
    f.close();
    if ncols < 2 then
      throw new IllegalArgumentError(path + ": se necesitan al menos 2 columnas");
    return datasetFromValues(values, ncols, path);
  }
}
