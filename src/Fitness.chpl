/*
  Parte 1-C: fitness con error cuadrático medio (MSE).

      MSE = (1/n) · Σ (y_i − ŷ_i)²      (menor es mejor)

  Se ofrecen dos versiones que producen EXACTAMENTE el mismo resultado:

    * ``fitness(tree, data)``: la versión literal del manual; recorre los
      ejemplos y llama a ``tree.eval(x_i)`` para cada uno.  Hace n·N llamadas
      virtuales (N = nodos del árbol, n = ejemplos).

    * ``Evaluator.mse(tree)``: evaluación vectorizada.  Cada nodo procesa
      todos los ejemplos en un ciclo contiguo, así que solo hay N llamadas
      virtuales por árbol y los ciclos internos son simples (el compilador
      los vectoriza con SIMD).  Mismo orden O(N·n), constante mucho menor.
      Es la que usa el algoritmo GP.

  Si una expresión produce NaN (p. ej. ∞ − ∞) su fitness se considera +∞,
  es decir, el peor posible.
*/
module Fitness {
  private use Math;
  private use Nodes, Data;

  /* Convierte NaN en +∞ para que los individuos inválidos queden al final. */
  inline proc sanitize(f: real): real {
    return if isNan(f) then inf else f;
  }

  /* MSE del árbol sobre el dataset (versión literal del manual). */
  proc fitness(tree: borrowed Node, data: borrowed Dataset): real {
    var error = 0.0;
    for i in 0..<data.n {
      const yhat = tree.eval(data.rows[i]);
      const d = data.y[i] - yhat;
      error += d * d;
    }
    return sanitize(error / data.n);
  }

  /* Evaluador vectorizado con memoria de trabajo reutilizable. */
  class Evaluator {
    /* Dataset sobre el que se evalúa (no es dueño de él). */
    var data: borrowed Dataset;
    /* Búferes temporales por nivel; crecen si llega un árbol más profundo. */
    var ws: owned Workspace;
    var predDom: domain(1);
    /* Predicciones del último árbol evaluado. */
    var pred: [predDom] real;
    /* Número de árboles evaluados (estadística). */
    var evaluations: int = 0;

    proc init(data: borrowed Dataset, levels: int = 16) {
      this.data = data;
      this.ws = new Workspace(data.n, max(levels, 1));
      this.predDom = {0..<data.n};
    }

    /* Calcula las predicciones del árbol para todo el dataset (en ``pred``). */
    proc ref predict(tree: borrowed Node) {
      const h = tree.depth();
      if h > ws.levels then ws = new Workspace(data.n, h + 4);
      tree.evalBatch(data, pred, ws.borrow(), 0);
    }

    /* MSE del árbol (vectorizado). */
    proc ref mse(tree: borrowed Node): real {
      predict(tree);
      evaluations += 1;
      var error = 0.0;
      for i in 0..<data.n {
        const d = data.y[i] - pred[i];
        error += d * d;
      }
      return sanitize(error / data.n);
    }
  }
}
