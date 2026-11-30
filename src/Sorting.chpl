/*
  Algoritmos de ordenamiento usados para clasificar la población por fitness.

  Se ordena un arreglo de ÍNDICES (no los árboles): mover un entero es O(1),
  mientras que mover árboles completos sería caro.  Es la técnica "argsort".

  Algoritmo: merge sort híbrido, ascendente (bottom-up) y ESTABLE.
    1. Se ordenan bloques de RUN = 16 elementos con insertion sort
       (muy rápido para arreglos pequeños, casi sin sobrecosto).
    2. Se mezclan bloques adyacentes de tamaño 16, 32, 64, ... hasta cubrir
       todo el arreglo (sin recursión).
  Tiempo O(n log n) en el peor caso; memoria extra O(n).

  La estabilidad importa: ante empates de fitness se conserva el orden
  original, lo que hace al algoritmo GP reproducible.

  NaN se trata como +∞ (el peor fitness posible).
*/
module Sorting {
  private use Math;

  /* Tamaño de los bloques que se ordenan con insertion sort. */
  param RUN = 16;

  /* a < b  para fitness, considerando NaN como +∞. */
  inline proc fitLess(a: real, b: real): bool {
    if isNan(b) then return !isNan(a);
    if isNan(a) then return false;
    return a < b;
  }

  /* Insertion sort de idx[lo..<hi] según key.  O(k²) para k = hi − lo. */
  proc insertionSortIndices(ref idx: [] int, const ref key: [] real,
                            lo: int, hi: int) {
    for i in lo+1..<hi {
      const v = idx[i];
      var j = i - 1;
      while j >= lo && fitLess(key[v], key[idx[j]]) {
        idx[j + 1] = idx[j];
        j -= 1;
      }
      idx[j + 1] = v;
    }
  }

  /* Mezcla src[lo..<mid] y src[mid..<hi] (ya ordenados) en dst[lo..<hi]. */
  private proc mergeRuns(const ref src: [] int, ref dst: [] int,
                         const ref key: [] real, lo: int, mid: int, hi: int) {
    var i = lo, j = mid, k = lo;
    while i < mid && j < hi {
      // Se toma de la izquierda si key[der] NO es menor: así es estable.
      if fitLess(key[src[j]], key[src[i]]) {
        dst[k] = src[j]; j += 1;
      } else {
        dst[k] = src[i]; i += 1;
      }
      k += 1;
    }
    while i < mid { dst[k] = src[i]; i += 1; k += 1; }
    while j < hi  { dst[k] = src[j]; j += 1; k += 1; }
  }

  /* Ordena ``idx`` (índices 0-based de ``key``) de menor a mayor key. */
  proc mergeSortIndices(ref idx: [] int, const ref key: [] real) {
    const n = idx.size;
    if n < 2 then return;
    var a: [0..<n] int;
    for i in 0..<n do a[i] = idx[idx.domain.low + i];

    // 1) bloques pequeños con insertion sort
    for lo in 0..<n by RUN do insertionSortIndices(a, key, lo, min(lo + RUN, n));

    // 2) mezclas sucesivas de bloques de tamaño width
    var b: [0..<n] int;
    var width = RUN;
    while width < n {
      for lo in 0..<n by 2 * width {
        const mid = min(lo + width, n);
        const hi = min(lo + 2 * width, n);
        mergeRuns(a, b, key, lo, mid, hi);
      }
      a <=> b;
      width *= 2;
    }
    for i in 0..<n do idx[idx.domain.low + i] = a[i];
  }

  /* Devuelve la permutación de índices que ordena ``key`` ascendentemente. */
  proc argsort(const ref key: [] real): [0..<key.size] int {
    var idx: [0..<key.size] int;
    for i in 0..<key.size do idx[i] = key.domain.low + i;
    mergeSortIndices(idx, key);
    return idx;
  }

  /* ``true`` si key[idx[0]] <= key[idx[1]] <= ... (para pruebas). */
  proc isSortedBy(const ref idx: [] int, const ref key: [] real): bool {
    for i in idx.domain.low+1..idx.domain.high do
      if fitLess(key[idx[i]], key[idx[i-1]]) then return false;
    return true;
  }
}
